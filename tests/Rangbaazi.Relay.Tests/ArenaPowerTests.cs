using System.Text.Json;
using Microsoft.Extensions.Logging.Abstractions;
using Rangbaazi.Relay.Arena;
using Rangbaazi.Sim;
using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Relay.Tests;

/// <summary>
/// The special power in arena rooms (docs/design/special-powers-v1.md, sections 1.8 and 2): the
/// server gives the sim each fighter's power from its id, and STATE carries the grab (protocol 13).
/// </summary>
public sealed class ArenaPowerTests : IDisposable
{
    private readonly ArenaServer _server = new(RelayHost.TestOptions, NullLogger<ArenaServer>.Instance);

    public void Dispose() => _server.Dispose();

    private ArenaPlayer Person(ArenaRoom room, string name, string character) =>
        room.AddPerson(name, character, ArenaLimits.ProtocolVersion, new ArenaConnection(new FakeWebSocket(), _server));

    private static int At(byte[] state, int fighter, int offset) => state[ArenaBinary.HeaderBytes + fighter * ArenaBinary.FighterBytes + offset];

    [Fact]
    public void A_room_gives_each_fighter_the_power_of_its_moves()
    {
        var room = new ArenaRoom("POWER", 10);
        Person(room, "V", "veer");
        Person(room, "D", "dewashish");
        Person(room, "S", "shahn");
        Person(room, "MixMoves", "mix.shahn.simran.raj.veer.Tiny");   // Veer's moves: the press
        Person(room, "MixHead", "mix.dewashish.simran.raj.shahn.Big"); // only Dewashish's head: nothing
        room.Start(1);
        Assert.Equal(new[] { Power.Press, Power.Hammer, Power.None, Power.Press, Power.None },
            Enumerable.Range(0, 5).Select(i => room.Rules!.PowerOf(i)).ToArray());
        Assert.True(room.Rules!.HasPowers());

        // The start message is as it was: both ends work the power out from the fighter ids it already carries.
        JsonElement start = JsonDocument.Parse(ArenaMessages.Start(room, room.Members[0])).RootElement;
        Assert.Equal("mix.shahn.simran.raj.veer.Tiny", start.GetProperty("fighters")[3].GetProperty("character").GetString());
        Assert.False(start.TryGetProperty("powers", out _));
    }

    [Fact]
    public void A_battle_royale_and_a_shortened_match_keep_the_powers()
    {
        var room = new ArenaRoom("POWBR", 10) { Lives = 2 };
        Person(room, "V", "veer");
        Person(room, "S", "shahn");
        Assert.True(room.SetMode(ArenaMode.Royale));
        room.MatchFrames = 2400; // ARENA_MATCH_SECONDS=40: the rules are copied (ArenaRoom.Shortened)
        room.Start(1);
        Assert.Equal((Power.Press, Power.None), (room.Rules!.PowerOf(0), room.Rules!.PowerOf(1)));

        var timed = new ArenaRoom("POWTM", 10) { MatchFrames = 2400 };
        Person(timed, "S", "shahn");
        Person(timed, "D", "dewashish");
        timed.Start(1);
        Assert.Equal((Power.None, Power.Hammer), (timed.Rules!.PowerOf(0), timed.Rules!.PowerOf(1)));
    }

    [Fact]
    public void A_room_without_a_strongman_has_no_powers()
    {
        var room = new ArenaRoom("PLAIN", 10);
        Person(room, "A", "shahn");
        Person(room, "B", "simran");
        room.Start(1);
        Assert.False(room.Rules!.HasPowers());
    }

    [Fact]
    public void A_grab_in_a_room_reaches_the_state_frames()
    {
        // Veer (a person) stands beside a fighter who presses nothing, and presses Throw: the reach,
        // the connect, the lift, the carry, the throw and the flight are all in the frames.
        var room = new ArenaRoom("GRABS", 10);
        ArenaPlayer veer = Person(room, "V", "veer");
        Person(room, "S", "shahn");
        room.Start(1);
        GameState state = room.State!;
        state.Fighters[0].Position = new FixVec2(Fix.Zero, state.Fighters[0].Position.Y);
        state.Fighters[0].Facing = 1;
        state.Fighters[1].Position = new FixVec2(Fix.One, state.Fighters[0].Position.Y);
        for (int n = 0; n < 60 && !(state.Fighters[0].Grounded && state.Fighters[1].Grounded); n++) room.Tick(out _);
        state.Fighters[0].Position = new FixVec2(Fix.Zero, state.Fighters[0].Position.Y);
        state.Fighters[1].Position = new FixVec2(Fix.One, state.Fighters[1].Position.Y);
        state.Fighters[0].Facing = 1;

        var seenPhases = new HashSet<int>();
        bool held = false, thrown = false, cooled = false;
        int grip = 0;
        void Press(Buttons b)
        {
            veer.Held = (ushort)b;
            veer.PressedSinceTick = (ushort)b;
        }
        Press(Buttons.DropWeapon);
        for (int n = 0; n < 400; n++)
        {
            byte[] frame = room.Tick(out _)!;
            Press(Buttons.None);
            int grab = At(frame, 0, 37);
            int link = (sbyte)At(frame, 0, 38);
            if (At(frame, 0, 9) == (int)FighterAction.Grab) seenPhases.Add(grab & ArenaBinary.GrabPhaseMask);
            else Assert.Equal(0, grab & ArenaBinary.GrabPhaseMask);
            if (link == 2)
            {
                held = true;
                Assert.Equal((int)FighterAction.Held, At(frame, 1, 9));
                Assert.Equal(-1, (sbyte)At(frame, 1, 38)); // held by fighter 1
                grip = Math.Max(grip, At(frame, 1, 40));
                // In the carry, throw.
                if ((grab & ArenaBinary.GrabPhaseMask) == GrabPhase.Carry) Press(Buttons.DropWeapon);
            }
            if ((At(frame, 1, 37) & ArenaBinary.GrabThrown) != 0)
            {
                thrown = true;
                Assert.Equal((int)FighterAction.Hitstun, At(frame, 1, 9));
                Assert.Equal(0, (sbyte)At(frame, 1, 38)); // out of the hands
            }
            if (At(frame, 0, 39) > 0) cooled = true;
            Assert.True(At(frame, 0, 39) <= Powers.CooldownFrames);
        }
        Assert.Equal(new[] { GrabPhase.Reach, GrabPhase.Lift, GrabPhase.Carry, GrabPhase.Throw }, seenPhases.OrderBy(p => p).ToArray());
        Assert.True(held, "the link bytes said who held whom");
        Assert.True(thrown, "the thrown flag came after the release");
        Assert.True(cooled, "the cooldown counted in the frames");
        Assert.Equal((Powers.GripFrames + 1) / 2, grip); // a fresh fighter's 90 frames, sent halved
        Assert.True(state.Fighters[1].Josh >= Powers.ThrowDamage[Power.Press], "the throw did its damage");
    }

    [Fact]
    public void The_grab_bytes_fit_every_value_the_sim_can_hold()
    {
        MatchRules rules = MatchRules.Room(Stages.Rooftops, 10);
        GameState state = Simulation.CreateInitialState(rules, 15, 1);
        // Health off, the grip is 90 + Josh, up to 390: it does not fit a byte, so it is sent halved.
        state.Fighters[14].HeldBy = 15;
        state.Fighters[14].GripFrames = Powers.GripFrames + 300;
        state.Fighters[13].Holding = 15;
        state.Fighters[13].GrabPhase = GrabPhase.Throw;
        state.Fighters[13].PowerCooldown = 9999; // never more than 180 in a match; clamped all the same
        state.Fighters[2].ThrownBy = 14;
        byte[] frame = ArenaBinary.EncodeState(state, rules);
        Assert.Equal((0, -15, 0, 195), (At(frame, 14, 37), (sbyte)At(frame, 14, 38), At(frame, 14, 39), At(frame, 14, 40)));
        Assert.Equal((4, 15, 255, 0), (At(frame, 13, 37), (sbyte)At(frame, 13, 38), At(frame, 13, 39), At(frame, 13, 40)));
        Assert.Equal((ArenaBinary.GrabThrown, 0), (At(frame, 2, 37), (sbyte)At(frame, 2, 38)));
        Assert.Equal((0, 0, 0, 0), (At(frame, 0, 37), At(frame, 0, 38), At(frame, 0, 39), At(frame, 0, 40)));
        state.Fighters[14].GripFrames = 1;
        Assert.Equal(1, At(ArenaBinary.EncodeState(state, rules), 14, 40)); // rounded up: 1 frame left is not "none"
    }

    [Fact]
    public void Cpus_in_a_room_grab_and_throw()
    {
        // Six CPUs, two of them strongmen, on the server's own loop: within two minutes a grab
        // connects and a throw comes out, read from the frames a client would get.
        var room = new ArenaRoom("CPUGR", 10);
        Person(room, "Host", "veer").Left = true; // a person who left: the CPU plays their fighter
        room.SetBots(5);
        room.Members[1].Character = "dewashish";
        room.Start(7);
        Assert.Equal((Power.Press, Power.Hammer), (room.Rules!.PowerOf(0), room.Rules!.PowerOf(1)));
        int connects = 0, throws = 0;
        var holding = new bool[6];
        var flying = new bool[6];
        for (int n = 0; n < 120 * 60 && (connects == 0 || throws == 0); n++)
        {
            byte[]? frame = room.Tick(out _);
            if (frame is null) break;
            for (int i = 0; i < 6; i++)
            {
                bool has = (sbyte)At(frame, i, 38) > 0;
                if (has && !holding[i]) connects++;
                holding[i] = has;
                bool flies = (At(frame, i, 37) & ArenaBinary.GrabThrown) != 0;
                if (flies && !flying[i]) throws++;
                flying[i] = flies;
            }
        }
        Assert.True(connects > 0, "no CPU strongman caught anyone in two minutes");
        Assert.True(throws > 0, "nobody was thrown in two minutes");
    }
}
