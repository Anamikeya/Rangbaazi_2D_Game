using System.Net.WebSockets;
using System.Reflection;
using System.Text.Json;
using Microsoft.Extensions.Logging.Abstractions;
using Rangbaazi.Relay.Arena;
using Rangbaazi.Sim;
using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Relay.Tests;

/// <summary>
/// Battle royale in arena rooms (docs/design/battle-royale-v1.md, section 2): the mode, the lives, the
/// order of knock-outs and the older games, on <see cref="ArenaRoom"/> directly and end to end.
/// </summary>
public sealed class ArenaRoyaleTests : IDisposable
{
    private const int OldGame = 7; // 0.2.4: timed rooms only

    private readonly ArenaServer _server = new(RelayHost.TestOptions, NullLogger<ArenaServer>.Instance);

    public void Dispose() => _server.Dispose();

    // ---- helpers: a room driven directly ----

    private ArenaPlayer Person(ArenaRoom room, string name, int version = ArenaLimits.ProtocolVersion) =>
        room.AddPerson(name, "shahn", version, new ArenaConnection(new FakeWebSocket(), _server));

    private ArenaRoom Royale(int people, int bots = 0, int lives = 3, int teams = 0)
    {
        var room = new ArenaRoom("ROYAL", 10) { Lives = lives };
        for (int i = 0; i < people; i++) Person(room, "P" + i);
        if (teams > 0) room.SetTeams(teams);
        if (bots > 0) room.SetBots(bots);
        Assert.True(room.SetMode(ArenaMode.Royale));
        return room;
    }

    /// <summary>Puts fighters at no health on their last life, so the next frame knocks them out for good.</summary>
    private static void Spend(ArenaRoom room, params int[] fighters)
    {
        foreach (int i in fighters)
        {
            ref Fighter f = ref room.State!.Fighters[i];
            f.Stocks = 1;
            f.Josh = room.Rules!.Health;
        }
    }

    private static JsonElement Json(byte[] message) => JsonDocument.Parse(message).RootElement.Clone();

    private static int[] Ints(JsonElement array) => array.EnumerateArray().Select(e => e.GetInt32()).ToArray();

    private static int[] RingTimes(JsonElement start) =>
        new[] { "ring_hold_frames", "ring_close_frames", "ring_end_hold_frames", "ring_end_close_frames" }.Select(k => start.GetProperty(k).GetInt32()).ToArray();

    private static int[] Eliminated(byte[] state) =>
        Enumerable.Range(0, state[11]).Where(i => state[ArenaBinary.HeaderBytes + i * ArenaBinary.FighterBytes + 9] == (byte)FighterAction.Eliminated).ToArray();

    // ---- helpers: end to end ----

    private static async Task<RelayClient> Connect(RelayHost host, string code, bool asHost, string name, int version = ArenaLimits.ProtocolVersion)
    {
        var client = new RelayClient();
        using var timeout = new CancellationTokenSource(RelayClient.DefaultTimeout);
        var uri = new Uri(host.WsBase, $"relay/arena/{code}?host={(asHost ? 1 : 0)}&minutes=10&name={name}&v={version}");
        await client.Socket.ConnectAsync(uri, timeout.Token);
        return client;
    }

    private static async Task<JsonElement> NextJson(RelayClient client, string type)
    {
        for (int i = 0; i < 4000; i++)
        {
            Received r = await client.ReceiveAsync();
            Assert.NotEqual(WebSocketMessageType.Close, r.Type);
            if (r.Type != WebSocketMessageType.Text) continue;
            JsonElement json = Json(r.Data);
            if (json.GetProperty("type").GetString() == type) return json;
        }
        throw new InvalidOperationException("no " + type);
    }

    private static async Task<JsonElement> LobbyWhere(RelayClient client, Func<JsonElement, bool> condition)
    {
        for (int i = 0; i < 50; i++)
        {
            JsonElement lobby = await NextJson(client, "lobby");
            if (condition(lobby)) return lobby;
        }
        throw new InvalidOperationException("no such lobby");
    }

    private static string? Mode(JsonElement message) => message.GetProperty("mode").GetString();

    private static int Lives(JsonElement message) => message.GetProperty("lives").GetInt32();

    private static async Task ExpectError(RelayClient client, string code, string? message = null)
    {
        JsonElement error = await NextJson(client, "error");
        Assert.Equal(code, error.GetProperty("code").GetString());
        if (message is not null) Assert.Equal(message, error.GetProperty("message").GetString());
    }

    /// <summary>The refusal's text, its close code, and the close's reason (a client may get only the close).</summary>
    private static async Task ExpectOldClient(RelayClient client)
    {
        JsonElement error = await client.ReceiveJsonAsync("error");
        Assert.Equal("old_client", error.GetProperty("code").GetString());
        Assert.Contains("out of date", error.GetProperty("message").GetString());
        Assert.Equal(RelayCloseCodes.BadCode, await client.ReceiveCloseAsync());
        Assert.Equal("old_client", client.Socket.CloseStatusDescription);
    }

    // ---- the rules of a room's battle royale ----

    [Fact]
    public void A_room_is_timed_with_3_lives_until_the_host_says_otherwise()
    {
        var room = new ArenaRoom("ROYAL", 10);
        ArenaPlayer me = Person(room, "Me");
        JsonElement lobby = Json(ArenaMessages.Lobby(room, me));
        Assert.Equal("timed", Mode(lobby));
        Assert.Equal(3, Lives(lobby));
        Assert.Equal((7, 8, 8), (ArenaLimits.MinProtocolVersion, ArenaLimits.ProtocolVersion, ArenaLimits.RoyaleProtocolVersion));
    }

    [Fact]
    public void A_royale_plays_the_big_level_with_its_lives_and_no_clock_whatever_the_head_count()
    {
        ArenaRoom room = Royale(1, bots: 1, lives: 2);
        room.Start(1);
        MatchRules rules = room.Rules!;
        Assert.Equal(StageSize.Big, rules.Stage.Size);
        Assert.Equal((2, 0), (rules.Stocks, rules.TimeLimitFrames));
        Assert.Equal((45 * 60, 135 * 60, 20 * 60, 20 * 60), (rules.RingHoldFrames, rules.RingCloseFrames, rules.RingEndHoldFrames, rules.RingEndCloseFrames));
        Assert.All(room.State!.Fighters, f => Assert.Equal(2, f.Stocks));
        Assert.Equal(Weapons.SignatureFor("shahn"), rules.SignatureOf(0));

        JsonElement start = Json(ArenaMessages.Start(room, room.Members[0]));
        Assert.Equal("royale", Mode(start));
        Assert.Equal(2, Lives(start));
        Assert.Equal(0, start.GetProperty("time_limit_frames").GetInt32());
        Assert.Equal("big", start.GetProperty("size").GetString());
        Assert.Empty(Ints(start.GetProperty("out")));
        Assert.Equal(new[] { 45 * 60, 135 * 60, 20 * 60, 20 * 60 }, RingTimes(start));
    }

    [Fact]
    public void A_short_test_match_tells_the_clients_its_own_ring()
    {
        ArenaRoom room = Royale(1, bots: 1);
        room.MatchFrames = 2400;
        room.Start(1);
        Assert.Equal(new[] { 490, 1474, 218, 218 }, RingTimes(Json(ArenaMessages.Start(room, room.Members[0]))));

        // A timed match has no ring to speak of.
        var timed = new ArenaRoom("TIMED", 10);
        Person(timed, "Me");
        timed.Start(1);
        Assert.False(Json(ArenaMessages.Start(timed, timed.Members[0])).TryGetProperty("ring_close_frames", out _));
    }

    [Fact]
    public void A_team_royale_carries_the_teams_and_ends_with_one_team_left()
    {
        ArenaRoom room = Royale(1, bots: 3, teams: 2);
        room.Start(1);
        Assert.True(room.Rules!.HasTeams());
        int[] losers = Enumerable.Range(0, 4).Where(i => room.Rules.TeamOf(i) == 2).ToArray();
        Assert.Equal(2, losers.Length);
        Spend(room, losers);
        byte[] state = room.Tick(out _)!;
        Assert.Equal(1, state[9]); // over, with both of team 1 still in
        Assert.Equal(1, room.Rules.TeamOf((sbyte)state[10]));
        Assert.Equal(losers, room.Out);
    }

    [Fact]
    public void A_royale_needs_two_members_then_two_teams()
    {
        ArenaRoom room = Royale(1, teams: 2);
        Assert.False(room.CanStart(out string code, out string reason));
        Assert.Equal(("players_needed", "Add a CPU or a friend to start a battle royale."), (code, reason));
        ArenaPlayer friend = Person(room, "Friend");
        Assert.True(room.CanStart(out _, out _));
        Assert.True(room.PickTeam(friend, 1));
        Assert.False(room.CanStart(out code, out _));
        Assert.Equal("teams_needed", code);
        Assert.True(room.SetMode(ArenaMode.Timed));
        room.SetTeams(0);
        room.RemovePerson(friend);
        Assert.True(room.CanStart(out _, out _)); // alone in a timed room, as before
    }

    // ---- the order of knock-outs ----

    [Fact]
    public void Knock_outs_are_listed_first_out_first_and_one_frames_in_index_order()
    {
        ArenaRoom room = Royale(0, bots: 6);
        room.Start(1);
        room.Tick(out _);
        Assert.False(room.OutGrew);
        Spend(room, 4);
        room.Tick(out _);
        Assert.True(room.OutGrew);
        Assert.Equal(new[] { 4 }, room.Out);
        room.Tick(out _);
        Assert.False(room.OutGrew); // told once, not on every frame after
        Spend(room, 5, 0);
        room.Tick(out _);
        Assert.Equal(new[] { 4, 0, 5 }, room.Out);
        JsonElement message = Json(ArenaMessages.Out(room));
        Assert.Equal("out", message.GetProperty("type").GetString());
        Assert.Equal(new[] { 4, 0, 5 }, Ints(message.GetProperty("order")));

        // A life lost with lives left is not a knock-out.
        ref Fighter f = ref room.State!.Fighters[1];
        f.Stocks = 2;
        f.Josh = room.Rules!.Health;
        room.Tick(out _);
        Assert.Equal(1, room.State.Fighters[1].Falls);
        Assert.False(room.OutGrew);

        // Someone who joins to watch gets the order so far.
        ArenaPlayer late = Person(room, "Late");
        JsonElement start = Json(ArenaMessages.Start(room, late));
        Assert.Equal(-1, start.GetProperty("you").GetInt32());
        Assert.Equal(new[] { 4, 0, 5 }, Ints(start.GetProperty("out")));
    }

    [Fact]
    public void A_match_that_ends_on_a_knock_out_still_lists_it()
    {
        // The last two on the same frame: nobody wins, and both are in the list.
        ArenaRoom room = Royale(0, bots: 3);
        room.Start(1);
        Spend(room, 1);
        room.Tick(out _);
        Spend(room, 2, 0);
        byte[] state = room.Tick(out _)!;
        Assert.Equal((1, -1), (state[9], (sbyte)state[10]));
        Assert.True(room.OutGrew);
        Assert.Equal(new[] { 1, 0, 2 }, room.Out);
        Assert.Equal(ArenaPhase.Over, room.Phase);
        Assert.Null(room.Tick(out _));
        Assert.False(room.OutGrew);
        Assert.Equal(3, room.Out.Count); // kept through the result
    }

    [Fact]
    public void Someone_knocked_out_who_leaves_keeps_their_place_in_the_order()
    {
        ArenaRoom room = Royale(2, bots: 2);
        room.Start(1);
        ArenaPlayer leaver = room.Members[1];
        Spend(room, 1);
        room.Tick(out _);
        room.RemovePerson(leaver);
        Assert.True(leaver.Left);
        for (int i = 0; i < 120; i++) room.Tick(out _); // the CPU has nothing to play
        Assert.Equal(FighterAction.Eliminated, room.State!.Fighters[1].Action);
        Assert.Equal(new[] { 1 }, room.Out);
        Assert.Equal(4, Json(ArenaMessages.Start(room, room.Members[0])).GetProperty("fighters").GetArrayLength());
        room.ReturnToLobby();
        Assert.DoesNotContain(leaver, room.Members);
        Assert.Empty(room.Out);
    }

    [Fact]
    public void A_timed_match_after_a_royale_ended_early_starts_clean()
    {
        ArenaRoom room = Royale(1, bots: 3, lives: 1);
        room.Start(1);
        Spend(room, 2);
        room.Tick(out _);
        Assert.Single(room.Out);
        room.ReturnToLobby();
        Assert.Equal((ArenaMode.Royale, 1), (room.Mode, room.Lives)); // both stay
        Assert.True(room.SetMode(ArenaMode.Timed));
        room.Start(2);
        Assert.Equal(StageSize.Normal, room.Rules!.Stage.Size);
        Assert.Equal((10 * 60 * 60, 0), (room.Rules.TimeLimitFrames, room.Rules.RingCloseFrames));
        JsonElement start = Json(ArenaMessages.Start(room, room.Members[0]));
        Assert.Equal("timed", Mode(start));
        Assert.Equal("normal", start.GetProperty("size").GetString());
        Assert.Empty(Ints(start.GetProperty("out")));

        // A ring-out respawns in a timed match, so nobody is ever listed.
        Spend(room, 0);
        room.Tick(out _);
        Assert.Equal(FighterAction.Respawning, room.State!.Fighters[0].Action);
        Assert.Empty(room.Out);
    }

    // ---- a test relay's short ring ----

    [Fact]
    public void A_short_test_match_shrinks_the_ring_to_exactly_the_frames_asked()
    {
        MatchRules full = MatchRules.BattleRoyale(Stages.ById("rooftops", StageSize.Big)!, 2);
        foreach (int frames in new[] { 1, 2, 7, 59, 60, 61, 2400, 2437, 13200, 3600 * 60 })
        {
            MatchRules rules = ArenaRoom.Shortened(full, frames);
            Assert.Equal(frames, rules.RingHoldFrames + rules.RingCloseFrames + rules.RingEndHoldFrames + rules.RingEndCloseFrames);
            Assert.True(rules.RingCloseFrames > 0, $"{frames} frames: no ring");
            Assert.True(rules.RingHoldFrames >= 0 && rules.RingEndHoldFrames >= 0 && rules.RingEndCloseFrames >= 0);
            Assert.Equal(0, rules.TimeLimitFrames);
            if (frames < 60) continue; // ARENA_MATCH_SECONDS is whole seconds
            Assert.True(Simulation.RingHalf(rules, frames - 1) > Fix.Zero);
            Assert.Equal(Fix.Zero, Simulation.RingHalf(rules, frames));
        }
        MatchRules forty = ArenaRoom.Shortened(full, 2400);
        Assert.Equal((490, 1474, 218, 218), (forty.RingHoldFrames, forty.RingCloseFrames, forty.RingEndHoldFrames, forty.RingEndCloseFrames));
    }

    [Fact]
    public void A_short_test_match_changes_nothing_but_its_times()
    {
        // The rules are copied field by field, so a new one could be forgotten: compare them all.
        StageDefinition stage = Stages.ById("rooftops", StageSize.Big)!;
        (MatchRules Full, string[] Times)[] cases =
        {
            (MatchRules.BattleRoyale(stage, 2, new[] { WeaponId.Bow }, new[] { 1, 2 }),
                new[] { nameof(MatchRules.RingHoldFrames), nameof(MatchRules.RingCloseFrames), nameof(MatchRules.RingEndHoldFrames), nameof(MatchRules.RingEndCloseFrames) }),
            (MatchRules.Room(stage, 10, new[] { WeaponId.Bow }, new[] { 1, 2 }), new[] { nameof(MatchRules.TimeLimitFrames) }),
        };
        foreach ((MatchRules full, string[] times) in cases)
        {
            MatchRules rules = ArenaRoom.Shortened(full, 2400);
            foreach (PropertyInfo p in typeof(MatchRules).GetProperties(BindingFlags.Public | BindingFlags.Instance))
            {
                if (times.Contains(p.Name)) Assert.NotEqual(p.GetValue(full), p.GetValue(rules));
                else Assert.True(Equals(p.GetValue(full), p.GetValue(rules)), p.Name);
            }
        }
    }

    [Theory]
    [InlineData(0)]
    [InlineData(4)]
    public void A_room_of_15_plays_a_royale_to_the_end_and_everyone_is_placed(int teams)
    {
        ArenaRoom room = Royale(1, bots: 14, lives: 2, teams: teams);
        room.MatchFrames = 20 * Simulation.TicksPerSecond;
        room.Start(5);
        Assert.Equal(15, room.Fighters.Count);
        byte[]? state = null;
        for (int f = 0; f < 120 * Simulation.TicksPerSecond && room.Phase == ArenaPhase.Playing; f++)
        {
            int before = room.Out.Count;
            state = room.Tick(out _);
            Assert.Equal(room.Out.Count > before, room.OutGrew);
            Assert.Equal(Eliminated(state!), room.Out.Order().ToArray());
        }
        Assert.Equal(ArenaPhase.Over, room.Phase);
        int winner = (sbyte)state![10];
        int[] left = Enumerable.Range(0, 15).Except(room.Out).ToArray();
        if (winner < 0) Assert.Empty(left);
        else Assert.All(left, i => Assert.True(i == winner || Simulation.Allies(room.Rules!, i, winner)));
    }

    // ---- older games, and what a room keeps ----

    [Fact]
    public void The_mode_is_refused_while_an_older_game_is_in_the_room()
    {
        var room = new ArenaRoom("ROYAL", 10);
        Person(room, "New");
        ArenaPlayer old = Person(room, "Old", OldGame);
        room.SetBots(2); // CPUs count as current
        Assert.All(room.Members.Where(m => m.IsBot), m => Assert.Equal(ArenaLimits.ProtocolVersion, m.Version));
        Assert.False(room.SetMode(ArenaMode.Royale));
        Assert.Equal(ArenaMode.Timed, room.Mode);
        Assert.True(room.SetMode(ArenaMode.Timed));
        room.RemovePerson(old);
        Assert.True(room.SetMode(ArenaMode.Royale));
    }

    private ArenaJoinOutcome Join(string code, bool host, int version, out ArenaConnection connection)
    {
        connection = new ArenaConnection(new FakeWebSocket(), _server);
        return _server.Join(code, host, 10, "P", "shahn", version, connection);
    }

    [Fact]
    public void An_empty_royale_room_keeps_its_mode_for_its_host_and_turns_an_older_game_away()
    {
        long grace = (long)RelayHost.TestOptions.EmptyRoomGrace.TotalMilliseconds;
        long t0 = Environment.TickCount64;
        Assert.Equal(ArenaJoinOutcome.Joined, Join("KEPT", true, 8, out ArenaConnection host));
        ArenaRoom room = host.Room!;
        Assert.True(_server.Request(host, new ArenaRequest("bots", 4)));
        Assert.True(_server.Request(host, new ArenaRequest("mode", 0, "royale")));
        Assert.True(_server.Request(host, new ArenaRequest("lives", 5)));
        Assert.True(_server.Request(host, new ArenaRequest("start", 0)));
        Assert.Equal(ArenaPhase.Playing, room.Phase);
        _server.Leave(host, t0);
        Assert.Equal(ArenaPhase.Lobby, room.Phase);

        // Refused whether it hosts or joins, and being refused doesn't keep the room any longer.
        Assert.Equal(ArenaJoinOutcome.OldClient, Join("KEPT", false, OldGame, out ArenaConnection old));
        Assert.Equal(ArenaJoinOutcome.OldClient, Join("KEPT", true, OldGame, out _));
        Assert.Null(old.Room);
        Assert.True(room.IsEmpty);
        Assert.Equal(t0, room.EmptySinceMs);

        Assert.Equal(ArenaJoinOutcome.Joined, Join("KEPT", true, 8, out ArenaConnection back));
        Assert.Same(room, back.Room);
        Assert.Same(back.Player, room.Host);
        Assert.Equal((ArenaMode.Royale, 5, 4), (room.Mode, room.Lives, room.BotCount));
        _server.Leave(back, t0);
        _server.CloseEmptyRooms(t0 + grace);
        Assert.Equal(0, _server.RoomCount);
    }

    [Fact]
    public void The_next_host_inherits_the_mode_and_can_change_it()
    {
        Join("PASSON", true, 8, out ArenaConnection host);
        Join("PASSON", false, 8, out ArenaConnection guest);
        ArenaRoom room = host.Room!;
        _server.Request(host, new ArenaRequest("mode", 0, "royale"));
        _server.Request(host, new ArenaRequest("lives", 4));
        _server.Request(guest, new ArenaRequest("lives", 1)); // not the host yet
        Assert.Equal((ArenaMode.Royale, 4), (room.Mode, room.Lives));
        _server.Leave(host);
        Assert.Same(guest.Player, room.Host);
        Assert.Equal((ArenaMode.Royale, 4), (room.Mode, room.Lives));
        _server.Request(guest, new ArenaRequest("lives", 99));
        Assert.Equal(5, room.Lives);
        _server.Request(guest, new ArenaRequest("lives", -3));
        Assert.Equal(1, room.Lives);
        _server.Request(guest, new ArenaRequest("mode", 0, "timed"));
        Assert.Equal((ArenaMode.Timed, 1), (room.Mode, room.Lives));
    }

    // ---- end to end ----

    [Fact]
    public async Task The_host_picks_the_mode_and_lives_and_only_in_the_lobby()
    {
        await using RelayHost host = await RelayHost.StartAsync();
        using RelayClient owner = await Connect(host, "MODE1", true, "Ravi");
        JsonElement first = await NextJson(owner, "lobby");
        Assert.Equal(("timed", 3), (Mode(first), Lives(first)));
        using RelayClient guest = await Connect(host, "MODE1", false, "Neha");
        await NextJson(guest, "lobby");

        await guest.SendTextAsync("{\"type\":\"mode\",\"id\":\"royale\"}");
        await ExpectError(guest, "not_allowed");
        await guest.SendTextAsync("{\"type\":\"lives\",\"count\":5}");
        await ExpectError(guest, "not_allowed");

        await owner.SendTextAsync("{\"type\":\"mode\",\"id\":\"royale\"}");
        Assert.Equal(3, Lives(await LobbyWhere(guest, l => Mode(l) == "royale")));
        await owner.SendTextAsync("{\"type\":\"lives\",\"count\":9}");
        await LobbyWhere(guest, l => Lives(l) == 5);

        await owner.SendTextAsync("{\"type\":\"start\"}");
        JsonElement start = await NextJson(guest, "start");
        Assert.Equal(("royale", 5), (Mode(start), Lives(start)));
        await owner.SendTextAsync("{\"type\":\"mode\",\"id\":\"timed\"}");
        await ExpectError(owner, "not_allowed");
        await owner.SendTextAsync("{\"type\":\"lives\",\"count\":1}");
        await ExpectError(owner, "not_allowed");

        // Ended early: the mode and lives stay, and a timed match can follow.
        await owner.SendTextAsync("{\"type\":\"end\"}");
        JsonElement lobby = await LobbyWhere(guest, l => l.GetProperty("phase").GetString() == "lobby");
        Assert.Equal(("royale", 5), (Mode(lobby), Lives(lobby)));
        await owner.SendTextAsync("{\"type\":\"mode\",\"id\":\"timed\"}");
        await owner.SendTextAsync("{\"type\":\"start\"}");
        start = await NextJson(guest, "start");
        Assert.Equal("timed", Mode(start));
        Assert.Equal(36000, start.GetProperty("time_limit_frames").GetInt32());
        Assert.Equal("normal", start.GetProperty("size").GetString());
    }

    [Theory]
    [InlineData("{\"type\":\"mode\",\"id\":\"duel\"}")]
    [InlineData("{\"type\":\"mode\"}")]
    public async Task An_unknown_mode_is_a_bad_message(string request)
    {
        await using RelayHost host = await RelayHost.StartAsync();
        using RelayClient owner = await Connect(host, "BADMODE", true, "Ravi");
        await NextJson(owner, "lobby");
        await owner.SendTextAsync(request);
        Assert.Equal(WebSocketCloseStatus.InvalidPayloadData, await owner.SkipToCloseAsync());
    }

    [Fact]
    public async Task A_royale_alone_is_refused_with_players_needed()
    {
        await using RelayHost host = await RelayHost.StartAsync();
        using RelayClient owner = await Connect(host, "SOLO", true, "Ravi");
        await owner.SendTextAsync("{\"type\":\"mode\",\"id\":\"royale\"}");
        await owner.SendTextAsync("{\"type\":\"start\"}");
        await ExpectError(owner, "players_needed", "Add a CPU or a friend to start a battle royale.");
        await owner.SendTextAsync("{\"type\":\"bots\",\"count\":1}");
        await owner.SendTextAsync("{\"type\":\"start\"}");
        Assert.Equal("big", (await NextJson(owner, "start")).GetProperty("size").GetString());
    }

    [Fact]
    public async Task A_protocol_7_game_plays_timed_rooms_and_holds_the_mode_at_timed()
    {
        await using RelayHost host = await RelayHost.StartAsync();
        using RelayClient owner = await Connect(host, "MIXED", true, "Ravi");
        await NextJson(owner, "lobby");
        using RelayClient old = await Connect(host, "MIXED", false, "Old", OldGame);
        JsonElement lobby = await NextJson(old, "lobby");
        Assert.True(lobby.GetProperty("protocol").GetInt32() >= OldGame); // it stops at a server with a lower one
        await LobbyWhere(owner, l => l.GetProperty("players").GetArrayLength() == 2);

        await owner.SendTextAsync("{\"type\":\"mode\",\"id\":\"royale\"}");
        await ExpectError(owner, "update_needed", "Someone in the room needs to update the game first.");
        await owner.SendTextAsync("{\"type\":\"settings\",\"minutes\":12}");
        Assert.Equal("timed", Mode(await LobbyWhere(old, l => l.GetProperty("minutes").GetInt32() == 12)));

        await owner.SendTextAsync("{\"type\":\"start\"}");
        JsonElement start = await NextJson(old, "start");
        Assert.Equal(1, start.GetProperty("you").GetInt32());
        Assert.Equal(12 * 60 * 60, start.GetProperty("time_limit_frames").GetInt32());
        for (int i = 0; i < 30; i++)
        {
            Received r = await old.ReceiveAsync();
            if (r.Type != WebSocketMessageType.Binary) continue;
            Assert.Equal((ArenaBinary.State, (byte)2), (r.Data[0], r.Data[11]));
            return;
        }
        Assert.Fail("no STATE for the protocol 7 game");
    }

    [Fact]
    public async Task A_protocol_7_game_can_host_and_6_is_turned_away_at_the_door()
    {
        await using RelayHost host = await RelayHost.StartAsync();
        using RelayClient old = await Connect(host, "OLDHOST", true, "Old", OldGame);
        await NextJson(old, "lobby");
        using RelayClient older = await Connect(host, "OLDHOST", false, "Older", OldGame - 1);
        await ExpectOldClient(older);
    }

    [Fact]
    public async Task A_protocol_7_game_is_refused_by_a_royale_room_with_old_client()
    {
        await using RelayHost host = await RelayHost.StartAsync();
        using RelayClient owner = await Connect(host, "NOOLD", true, "Ravi");
        await owner.SendTextAsync("{\"type\":\"mode\",\"id\":\"royale\"}");
        await LobbyWhere(owner, l => Mode(l) == "royale");
        using RelayClient old = await Connect(host, "NOOLD", false, "Old", OldGame);
        await ExpectOldClient(old);

        // Back to the timed match, the same game gets in.
        await owner.SendTextAsync("{\"type\":\"mode\",\"id\":\"timed\"}");
        await LobbyWhere(owner, l => Mode(l) == "timed");
        using RelayClient again = await Connect(host, "NOOLD", false, "Old", OldGame);
        Assert.Equal(2, (await NextJson(again, "lobby")).GetProperty("players").GetArrayLength());
    }

    /// <summary>
    /// A whole battle royale over a real socket, its ring closed after a second: each <c>out</c> comes
    /// before the STATE that shows the knock-out, and the list is complete when the match is over.
    /// </summary>
    [Fact]
    public async Task Out_comes_before_the_state_that_shows_it_to_the_end_of_the_match()
    {
        await using RelayHost host = await RelayHost.StartAsync(RelayHost.TestOptions with { ArenaMatchSeconds = 1 });
        using RelayClient owner = await Connect(host, "ORDER", true, "Ravi");
        await owner.SendTextAsync("{\"type\":\"bots\",\"count\":5}");
        await owner.SendTextAsync("{\"type\":\"mode\",\"id\":\"royale\"}");
        await owner.SendTextAsync("{\"type\":\"lives\",\"count\":1}");
        await owner.SendTextAsync("{\"type\":\"start\"}");
        Assert.Empty(Ints((await NextJson(owner, "start")).GetProperty("out")));

        int[] order = Array.Empty<int>();
        for (int i = 0; i < 60 * 60; i++)
        {
            Received r = await owner.ReceiveAsync();
            Assert.NotEqual(WebSocketMessageType.Close, r.Type);
            if (r.Type == WebSocketMessageType.Text)
            {
                JsonElement json = Json(r.Data);
                if (json.GetProperty("type").GetString() != "out") continue;
                int[] now = Ints(json.GetProperty("order"));
                Assert.True(now.Length > order.Length);
                Assert.Equal(order, now.Take(order.Length).ToArray()); // the whole list, only ever added to
                order = now;
                continue;
            }
            Assert.Equal(Eliminated(r.Data), order.Order().ToArray());
            if (r.Data[9] == 0) continue;

            int winner = (sbyte)r.Data[10];
            Assert.Equal(winner < 0 ? 6 : 5, order.Length);
            Assert.DoesNotContain(winner, order);
            return;
        }
        Assert.Fail("the match never ended");
    }
}
