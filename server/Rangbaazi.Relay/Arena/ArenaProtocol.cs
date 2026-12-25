using System;
using System.Buffers;
using System.Buffers.Binary;
using System.Collections.Generic;
using System.Net.WebSockets;
using System.Text;
using System.Text.Json;
using Rangbaazi.Sim;

namespace Rangbaazi.Relay.Arena;

/// <summary>Limits of arena rooms (the room design: 1 to 15 players, a 10 to 15 minute clock).</summary>
internal static class ArenaLimits
{
    public const int MaxPlayers = 15;

    /// <summary>
    /// The arena protocol version clients send as <c>v=</c>. 2 added weapons to STATE; 3 added each
    /// fighter's last hit and main weapon; 4 each prop's timer; 5 is the layout for all 100 weapons
    /// (combat spec v0.4, section 3.4): statuses on a fighter, and a prop's 16-bit timer, owner,
    /// supply and wear; teams and stage size in lobby and start, and in a team match the STATE
    /// winner is the winning team's MVP (rooms v1). Older clients are turned away with a message
    /// to update (code <c>old_client</c>), instead of misreading the frames. 6: health (polish v1):
    /// the same messages, but the server's sim knocks a fighter out at 0 health, so an older client
    /// would draw the match wrong. 7: balance v1 (docs/design/balance-v1.md): the same messages, but
    /// the server's sim has new knockback, big-level spawns and Guts timing (sim version 11), which
    /// an older client's own sim (lobby backdrop, practice) and big-level spawn points don't match.
    /// 8: battle royale (battle royale v1, section 2): <c>mode</c> and <c>lives</c> in lobby and
    /// start, the <c>out</c> message; STATE and the sim are the same.
    /// 9: fun pass v1: the bucket status bit (<see cref="ArenaBinary.StatusBucket"/>) in STATE, and
    /// the server's sim has the bucket, flattening hammers, crowd hits and the new black hole (sim
    /// version 12), which an older client's own sim and drawing don't match.
    /// 10: owner pass v2 (combat spec v0.4, section 14): the same messages, but the server's sim has
    /// the v2 weapon numbers and the Balti's daze (sim version 13); later in the same pass a prop's
    /// target and age (20 bytes a prop) and a fighter's two stuck bytes and burst count (37 bytes a fighter), so a relay
    /// and the clients of this pass ship together.
    /// 11: the same messages, but the server's sim plays a big level 40 m wide, not 48 (sim version 14),
    /// which an older client would draw with the wrong floor and edges.
    /// 12: the same messages, but there are 38 fighters and 38 arenas (art pack v11: seven new of
    /// each), and the arena "harsh" has a new layout (the Rush-Hour Flyover in place of the Laughing
    /// Ring; sim version 15): an older client would draw the old platforms and hazards over the
    /// server's match there, and has no art for the new ids.
    /// 13: special powers v1 (docs/design/special-powers-v1.md, section 1.8): four more bytes a fighter
    /// in STATE (41: the grab's stage and a thrown flag, who holds whom, the power's cooldown, the
    /// grip left), two new actions (a strongman's Grab, and Held in their hands), and the server's
    /// sim has the strongmen's grab and throw (sim version 16). Both ends work each fighter's power
    /// out from its id (<see cref="Powers.ForFighter"/>), so the start message is as it was.
    /// </summary>
    public const int ProtocolVersion = 13;

    /// <summary>The oldest game let in: 13, since STATE grew to 41 bytes a fighter for the special powers (an older game could not read a frame). Anything older is told to update.</summary>
    public const int MinProtocolVersion = 13;

    /// <summary>The oldest game that can draw a battle royale (the ring, the lives): older ones are kept out of those rooms.</summary>
    public const int RoyaleProtocolVersion = 13;

    /// <summary>Lives each in a battle royale: the host's slider.</summary>
    public const int MinLives = 1;
    public const int MaxLives = 5;
    public const int DefaultLives = 3;

    /// <summary>A battle royale needs someone to beat: with one fighter the sim's match never ends.</summary>
    public const int MinRoyaleFighters = 2;

    /// <summary>Teams in a room (rooms v1, section 1.1): 2 to 4 of them, at most 4 members each.</summary>
    public const int MaxTeams = 4;
    public const int MinTeams = 2;
    public const int MaxTeamSize = 4;

    /// <summary>The fewest teams that hold this many members: 1 to 8 need 2, 9 to 12 three, 13 to 15 four.</summary>
    public static int TeamsNeeded(int members) => Math.Max(MinTeams, (members + MaxTeamSize - 1) / MaxTeamSize);
    public const int MinMinutes = 10;
    public const int MaxMinutes = 15;
    public const int DefaultMinutes = 10;
    public const int MaxNameLength = 12;

    /// <summary>Quick-chat phrases are numbered 0 to this - 1; the client holds the words.</summary>
    public const int QuickChatPhrases = 16;

    /// <summary>One quick-chat message per player per this many milliseconds; faster ones are dropped.</summary>
    public const long ChatIntervalMs = 1000;

    /// <summary>After a match ends the room waits this long, then returns to the lobby on its own.</summary>
    public const int OverFrames = 15 * Simulation.TicksPerSecond;

    public const string DefaultStage = "rooftops";

    /// <summary>The 38 fighters (every fighter has the same moves and numbers, but for the special power of two: <see cref="Powers.ForFighter"/>): the ids of client/assets/index.json.</summary>
    public static readonly string[] Characters =
    {
        "abbas", "abhishek", "akmal", "akshat", "aman", "ankit", "artha", "avipray", "ayush", "chandan",
        "devanshu", "dewashish", "faiz", "faizal", "harsh", "jisoo", "maaz", "manish", "nikhil", "raj",
        "rajat", "rishabh", "saklan", "salik", "sanjana", "sarthak", "shahn", "shalini", "shraddha", "shruti",
        "shubham", "simran", "siraj", "suhani", "tushar", "unnati", "veer", "vinayak",
    };

    public const string DefaultCharacter = "shahn";

    /// <summary>A fighter from the character creator: "mix.head.hands.feet.moves.name", the four each one of the 38.</summary>
    public const string MixPrefix = "mix.";

    /// <summary>One of the 38 ids, or a well-formed mixed fighter (its name cleaned like a player's); anything else is the default.</summary>
    public static string CleanCharacter(string? id)
    {
        if (id is null) return DefaultCharacter;
        if (Array.IndexOf(Characters, id) >= 0) return id;
        string[] bits = id.Split('.');
        if (!id.StartsWith(MixPrefix, StringComparison.Ordinal) || bits.Length != 6) return DefaultCharacter;
        for (int i = 1; i <= 4; i++)
        {
            if (Array.IndexOf(Characters, bits[i]) < 0) return DefaultCharacter;
        }
        return $"{MixPrefix}{bits[1]}.{bits[2]}.{bits[3]}.{bits[4]}.{PlayerName.Clean(bits[5], "")}";
    }

    /// <summary>The one of the 38 a fighter counts as (for its own weapon): itself, or a mixed fighter's head.</summary>
    public static string Look(string id) => id.StartsWith(MixPrefix, StringComparison.Ordinal) ? id.Split('.')[1] : id;

    public static bool IsStage(string? id) => id is not null && ArenaStages.ById(id) is not null;
}

/// <summary>Close codes beyond the relay's (README.md).</summary>
internal static class ArenaCloseCodes
{
    public const WebSocketCloseStatus RoomTaken = (WebSocketCloseStatus)4004;
    public const WebSocketCloseStatus NoRoom = (WebSocketCloseStatus)4005;
}

/// <summary>Player names: letters, digits, spaces, '-' and '_', at most 12 characters.</summary>
internal static class PlayerName
{
    public static string Clean(string? raw, string fallback)
    {
        if (raw is null) return fallback;
        var sb = new StringBuilder(ArenaLimits.MaxNameLength);
        foreach (char c in raw.Trim())
        {
            if (sb.Length == ArenaLimits.MaxNameLength) break;
            if (char.IsAsciiLetterOrDigit(c) || c is ' ' or '-' or '_') sb.Append(c);
        }
        string name = sb.ToString().Trim();
        return name.Length == 0 ? fallback : name;
    }
}

/// <summary>What a room plays: the timed match, or a battle royale (battle royale v1).</summary>
internal enum ArenaMode
{
    Timed,
    Royale,
}

/// <summary>The modes' names in messages.</summary>
internal static class ArenaModes
{
    public const string Timed = "timed";
    public const string Royale = "royale";

    public static bool TryParse(string? id, out ArenaMode mode)
    {
        mode = id == Royale ? ArenaMode.Royale : ArenaMode.Timed;
        return id is Timed or Royale;
    }
}

/// <summary>TEXT frames the arena sends: small JSON objects encoded as UTF-8.</summary>
internal static class ArenaMessages
{
    /// <summary>The text of an <c>old_client</c> refusal, from the door or from a battle royale room.</summary>
    public const string OldClientText = "This copy of the game is out of date: refresh the page or install the new app.";

    public static byte[] Lobby(ArenaRoom room, ArenaPlayer you) => Write(w =>
    {
        w.WriteString("type", "lobby");
        // The server's protocol: a client newer than the server stops here instead of misreading STATE.
        w.WriteNumber("protocol", ArenaLimits.ProtocolVersion);
        w.WriteString("room", room.Code);
        w.WriteString("phase", room.Phase.ToString().ToLowerInvariant());
        WriteMode(w, room);
        w.WriteNumber("minutes", room.Minutes);
        w.WriteString("stage", room.StageId);
        w.WriteNumber("you", you.Id);
        w.WriteNumber("host", room.Host?.Id ?? -1);
        w.WriteNumber("max", ArenaLimits.MaxPlayers);
        w.WriteNumber("teams", room.TeamCount);
        w.WriteStartArray("players");
        foreach (ArenaPlayer p in room.Members)
        {
            w.WriteStartObject();
            w.WriteNumber("id", p.Id);
            w.WriteString("name", p.Name);
            w.WriteBoolean("cpu", p.IsBot);
            w.WriteString("character", p.Character);
            w.WriteNumber("team", p.Team);
            w.WriteBoolean("left", p.Left);
            w.WriteEndObject();
        }
        w.WriteEndArray();
    });

    public static byte[] Start(ArenaRoom room, ArenaPlayer you) => Write(w =>
    {
        w.WriteString("type", "start");
        WriteMode(w, room);
        w.WriteString("stage", room.StageId);
        w.WriteNumber("minutes", room.Minutes);
        w.WriteNumber("time_limit_frames", room.Rules!.TimeLimitFrames);
        if (room.Mode == ArenaMode.Royale)
        {
            // The client draws the ring from its own rules; a short test match (ArenaRoom.Shortened) has another.
            w.WriteNumber("ring_hold_frames", room.Rules!.RingHoldFrames);
            w.WriteNumber("ring_close_frames", room.Rules!.RingCloseFrames);
            w.WriteNumber("ring_end_hold_frames", room.Rules!.RingEndHoldFrames);
            w.WriteNumber("ring_end_close_frames", room.Rules!.RingEndCloseFrames);
        }
        w.WriteNumber("you", you.Fighter);
        w.WriteNumber("teams", room.TeamCount);
        w.WriteString("size", room.Rules!.Stage.Size == StageSize.Big ? "big" : "normal");
        w.WriteStartArray("fighters");
        for (int i = 0; i < room.Fighters.Count; i++)
        {
            ArenaPlayer p = room.Fighters[i];
            w.WriteStartObject();
            w.WriteNumber("id", p.Id);
            w.WriteString("name", p.Name);
            w.WriteBoolean("cpu", p.IsBot);
            w.WriteString("character", p.Character);
            w.WriteNumber("team", room.Rules!.TeamOf(i));
            w.WriteEndObject();
        }
        w.WriteEndArray();
        WriteOrder(w, "out", room.Out); // for someone who joins mid-match to watch
    });

    /// <summary>Who is knocked out for good in a battle royale, the first out first: always the whole list.</summary>
    public static byte[] Out(ArenaRoom room) => Write(w =>
    {
        w.WriteString("type", "out");
        WriteOrder(w, "order", room.Out);
    });

    private static void WriteMode(Utf8JsonWriter w, ArenaRoom room)
    {
        w.WriteString("mode", room.Mode == ArenaMode.Royale ? ArenaModes.Royale : ArenaModes.Timed);
        w.WriteNumber("lives", room.Lives);
    }

    private static void WriteOrder(Utf8JsonWriter w, string name, List<int> order)
    {
        w.WriteStartArray(name);
        foreach (int fighter in order) w.WriteNumberValue(fighter);
        w.WriteEndArray();
    }

    public static byte[] Chat(ArenaPlayer from, int phrase) => Write(w =>
    {
        w.WriteString("type", "chat");
        w.WriteNumber("from", from.Id);
        w.WriteString("name", from.Name);
        w.WriteNumber("fighter", from.Fighter);
        w.WriteNumber("phrase", phrase);
    });

    public static byte[] Error(string code, string message) => Write(w =>
    {
        w.WriteString("type", "error");
        w.WriteString("code", code);
        w.WriteString("message", message);
    });

    private static byte[] Write(Action<Utf8JsonWriter> body)
    {
        var buffer = new ArrayBufferWriter<byte>(256);
        using (var writer = new Utf8JsonWriter(buffer))
        {
            writer.WriteStartObject();
            body(writer);
            writer.WriteEndObject();
        }
        return buffer.WrittenSpan.ToArray();
    }
}

/// <summary>A request a player sends as TEXT JSON (see README.md, arena rooms).</summary>
internal readonly record struct ArenaRequest(string Type, int Number, string? Id = null)
{
    public static bool TryParse(ReadOnlySpan<byte> utf8, out ArenaRequest request)
    {
        request = default;
        try
        {
            var reader = new Utf8JsonReader(utf8);
            using JsonDocument doc = JsonDocument.ParseValue(ref reader);
            JsonElement root = doc.RootElement;
            if (root.ValueKind != JsonValueKind.Object) return false;
            if (!root.TryGetProperty("type", out JsonElement type) || type.ValueKind != JsonValueKind.String) return false;
            int number = 0;
            foreach (string key in NumberKeys)
            {
                if (root.TryGetProperty(key, out JsonElement value) && value.ValueKind == JsonValueKind.Number && value.TryGetInt32(out int n))
                {
                    number = n;
                    break;
                }
            }
            string? id = root.TryGetProperty("id", out JsonElement idValue) && idValue.ValueKind == JsonValueKind.String ? idValue.GetString() : null;
            request = new ArenaRequest(type.GetString()!, number, id);
            return true;
        }
        catch (JsonException)
        {
            return false;
        }
    }

    private static readonly string[] NumberKeys = { "minutes", "count", "phrase", "team" };
}

/// <summary>
/// The binary messages. A player sends INPUT (3 bytes: 1, then its buttons as a little-endian
/// 16-bit number). The server sends STATE every frame: the match as the players need it to draw,
/// without hidden values (the second wind) or anything the screen never shows.
/// </summary>
internal static class ArenaBinary
{
    public const byte Input = 1;
    public const byte State = 2;
    public const int HeaderBytes = 12;
    public const int FighterBytes = 41;
    public const int PropBytes = 20;

    /// <summary>The main-weapon byte of a fighter with no main weapon: an all-rounder.</summary>
    public const int AllRounder = 127;

    /// <summary>Added to the main-weapon byte for a master, and to the last-hit byte for a sweet spot.</summary>
    public const int MasterBit = 128;

    // A fighter's status bits (byte 31).
    public const int StatusSlowed = 1;
    public const int StatusRooted = 2;
    public const int StatusDot = 4;        // poisoned or burning
    public const int StatusMarked = 8;
    public const int StatusStunImmune = 16;
    public const int StatusHidden = 32;    // in a cloud (Simulation.IsHidden)
    public const int StatusGuarding = 64;  // holding a guard up (Simulation.Guarding)
    public const int StatusBucket = 128;   // a bucket over the head (Fighter.BucketFrames)

    // A fighter's grab byte (byte 37; special powers v1): the stage in the low bits, and the thrown flag.
    public const int GrabPhaseMask = 7;    // Fighter.GrabPhase: 0 none, 1 reach, 2 lift, 3 carry, 4 throw
    public const int GrabThrown = 8;       // flying from a strongman's throw (Fighter.ThrownBy is not 0)

    /// <summary>Every defined button (Left to Taunt); anything else is masked off.</summary>
    public const ushort KnownButtons = (1 << 11) - 1;

    public static bool TryReadInput(ReadOnlySpan<byte> message, out ushort buttons)
    {
        buttons = 0;
        if (message.Length != 3 || message[0] != Input) return false;
        buttons = (ushort)(BinaryPrimitives.ReadUInt16LittleEndian(message[1..]) & KnownButtons);
        return true;
    }

    public static byte[] EncodeInput(Buttons buttons)
    {
        var bytes = new byte[3];
        bytes[0] = Input;
        BinaryPrimitives.WriteUInt16LittleEndian(bytes.AsSpan(1), (ushort)buttons);
        return bytes;
    }

    /// <summary>
    /// STATE: type, frame (u32), frames left on the clock (u32), flags (1 = match over), winner
    /// (i8, -1 none), fighter count (u8), then per fighter: x, y (i32 raw fixed point, metres x 65536),
    /// facing (i8), action, move, flags (1 grounded, 2 frozen by a hit, 4 attack connected, 8 Guts
    /// used, 16 air dodge used), action frame (u16), Josh, KOs, falls (u16 each), hit-stop, armor
    /// (u8), Guts timer (u16), hitstun, dodge cooldown, weapon, weapon supply (u8), the last
    /// hit taken (u8: its weapon, +128 for a sweet spot), the hit count (u8, wrapping), the main
    /// weapon so far (u8: a weapon id, 0 for fists, or 127 for an all-rounder, +128 for a master),
    /// the status bits (u8: 1 slowed, 2 rooted, 4 poisoned or burning, 8 marked, 16 stun-immune,
    /// 32 hidden in a cloud, 64 guarding), the weapon of the poison or burn (u8) and the weapon of
    /// the hold the fighter is in (u8), the weapon that has them stuck (u8: the Badminton shuttle,
    /// the Glue Gun, the Bowling Ball they ride; 0 for none) and who they are stuck to (u8: 1 + the
    /// fighter they are glued to or who tied them, 0 for none or a ball; owner pass v2, batch 4) and
    /// the shots of the move so far (u8: how far a growing stream, the Pichkari, reaches), and the
    /// special power (protocol 13): the grab byte (u8: the grab's stage, 0 to 4, + 8 while thrown),
    /// the link (i8: 1 + the fighter in this one's hands, or minus (1 + the fighter holding this
    /// one), or 0), the power's cooldown (u8, frames, at most 180) and the grip left (u8: half the
    /// frames, rounded up, since it can be 390). 41 bytes. Then the props in use: count (u8), and per prop:
    /// kind, weapon, shot kind (u8), x, y (i32 raw), facing of its flight (i8: -1, 0, 1), its
    /// timer (u16: a fuse, a mine arming, a boomerang's leg, a zone's life), its owner (u8, 255
    /// for none), its supply (i8: a speaker's facing, a decoy's pretended weapon), its wear
    /// (u8: the swings a breakable shot has taken) and its target (u8: 1 + the fighter a locked
    /// missile steers at, or 0; protocol 10) and its age (u16: frames since it was put out, for a
    /// shot that grows, the Chicken, and a mine's timed blink). 20 bytes.
    /// Little-endian. In a team match the winner byte is the winning team's MVP, or -1 for a draw
    /// (<see cref="Simulation.TimedTeamWinner"/>); the teams themselves come in the start message.
    /// </summary>
    public static byte[] EncodeState(GameState state, MatchRules rules)
    {
        Fighter[] fighters = state.Fighters;
        int props = 0;
        foreach (Prop p in state.Props)
            if (p.Kind is PropKind.Box or PropKind.Item or PropKind.Shot) props++;
        var bytes = new byte[HeaderBytes + FighterBytes * fighters.Length + 1 + PropBytes * props];
        Span<byte> s = bytes;
        s[0] = State;
        BinaryPrimitives.WriteUInt32LittleEndian(s[1..], (uint)state.Frame);
        int left = rules.TimeLimitFrames > 0 ? Math.Max(0, rules.TimeLimitFrames - state.Frame) : 0;
        BinaryPrimitives.WriteUInt32LittleEndian(s[5..], (uint)left);
        s[9] = (byte)(state.MatchOver ? 1 : 0);
        s[10] = (byte)(sbyte)state.WinnerIndex;
        s[11] = (byte)fighters.Length;
        int o = HeaderBytes;
        for (int i = 0; i < fighters.Length; i++, o += FighterBytes)
        {
            ref Fighter f = ref fighters[i];
            BinaryPrimitives.WriteInt32LittleEndian(s[o..], ClampRaw(f.Position.X.Raw));
            BinaryPrimitives.WriteInt32LittleEndian(s[(o + 4)..], ClampRaw(f.Position.Y.Raw));
            s[o + 8] = (byte)(sbyte)f.Facing;
            s[o + 9] = (byte)f.Action;
            s[o + 10] = (byte)f.Move;
            s[o + 11] = (byte)((f.Grounded ? 1 : 0) | (f.FrozenByHit ? 2 : 0) | (f.AttackConnected ? 4 : 0) | (f.GutsUsed ? 8 : 0) | (f.AirDodgeUsed ? 16 : 0));
            BinaryPrimitives.WriteUInt16LittleEndian(s[(o + 12)..], U16(f.ActionFrame));
            BinaryPrimitives.WriteUInt16LittleEndian(s[(o + 14)..], U16(f.Josh));
            BinaryPrimitives.WriteUInt16LittleEndian(s[(o + 16)..], U16(f.Kos));
            BinaryPrimitives.WriteUInt16LittleEndian(s[(o + 18)..], U16(f.Falls));
            s[o + 20] = U8(f.HitStop);
            s[o + 21] = U8(f.ArmorFrames);
            BinaryPrimitives.WriteUInt16LittleEndian(s[(o + 22)..], U16(f.GutsTimer));
            s[o + 24] = U8(f.HitstunFrames);
            s[o + 25] = U8(f.DodgeCooldown);
            s[o + 26] = (byte)f.Weapon;
            s[o + 27] = U8(f.WeaponSupply);
            s[o + 28] = (byte)((int)f.LastHitWeapon | (f.LastHitSweet ? 128 : 0));
            s[o + 29] = (byte)f.HitCount;
            int main = Simulation.MainWeapon(state, i, out bool master);
            s[o + 30] = (byte)((main < 0 ? AllRounder : main) | (master ? MasterBit : 0));
            s[o + 31] = (byte)((f.SlowFrames > 0 ? StatusSlowed : 0) | (f.RootFrames > 0 ? StatusRooted : 0) | (f.DotFrames > 0 ? StatusDot : 0)
                | (f.MarkFrames > 0 ? StatusMarked : 0) | (f.StunImmune > 0 ? StatusStunImmune : 0)
                | (Simulation.IsHidden(state, rules, i) ? StatusHidden : 0) | (Simulation.Guarding(in f) ? StatusGuarding : 0)
                | (f.BucketFrames > 0 ? StatusBucket : 0));
            s[o + 32] = U8(f.DotWeapon);
            s[o + 33] = U8(f.StunWeapon);
            s[o + 34] = f.StuckFrames > 0 ? U8(f.StuckWeapon) : (byte)0;
            s[o + 35] = f.StuckFrames > 0 && f.StuckTo > 0 ? U8(f.StuckTo) : (byte)0;
            s[o + 36] = U8(f.BurstShots); // how far a growing stream (the Pichkari) has grown
            s[o + 37] = (byte)((f.GrabPhase & GrabPhaseMask) | (f.ThrownBy != 0 ? GrabThrown : 0));
            s[o + 38] = (byte)(sbyte)GrabLink(in f);
            s[o + 39] = U8(f.PowerCooldown);
            s[o + 40] = U8((f.GripFrames + 1) / 2); // halved: 90 + Josh is up to 390 with health off
        }
        s[o++] = (byte)props;
        foreach (Prop p in state.Props)
        {
            if (p.Kind is not (PropKind.Box or PropKind.Item or PropKind.Shot)) continue;
            s[o] = (byte)p.Kind;
            s[o + 1] = (byte)p.Weapon;
            s[o + 2] = (byte)p.Shot;
            BinaryPrimitives.WriteInt32LittleEndian(s[(o + 3)..], ClampRaw(p.Position.X.Raw));
            BinaryPrimitives.WriteInt32LittleEndian(s[(o + 7)..], ClampRaw(p.Position.Y.Raw));
            s[o + 11] = (byte)(sbyte)(p.Velocity.X.Raw > 0 ? 1 : p.Velocity.X.Raw < 0 ? -1 : 0);
            BinaryPrimitives.WriteUInt16LittleEndian(s[(o + 12)..], U16(p.Timer));
            s[o + 14] = (byte)(p.Owner >= 0 && p.Owner < 255 ? p.Owner : 255);
            s[o + 15] = (byte)(sbyte)Math.Clamp(p.Supply, sbyte.MinValue, sbyte.MaxValue);
            s[o + 16] = p.Kind == PropKind.Shot ? U8(p.IgnoreFighter) : (byte)0; // on a box it is who dropped it, not wear
            s[o + 17] = U8(p.Target);
            BinaryPrimitives.WriteUInt16LittleEndian(s[(o + 18)..], U16(p.Age)); // how big a growing shot is (the Chicken), a mine's blink
            o += PropBytes;
        }
        return bytes;
    }

    /// <summary>Who holds whom, in one signed byte: 1 + the fighter in this one's hands, minus (1 + the fighter holding this one), or 0.</summary>
    internal static int GrabLink(in Fighter f) =>
        f.Holding > 0 ? Math.Min(f.Holding, sbyte.MaxValue) : f.HeldBy > 0 ? -Math.Min(f.HeldBy, sbyte.MaxValue) : 0;

    private static int ClampRaw(long raw) => raw > int.MaxValue ? int.MaxValue : raw < int.MinValue ? int.MinValue : (int)raw;

    private static ushort U16(int v) => (ushort)Math.Clamp(v, 0, ushort.MaxValue);

    private static byte U8(int v) => (byte)Math.Clamp(v, 0, byte.MaxValue);
}
