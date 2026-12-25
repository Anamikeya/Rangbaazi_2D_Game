using System.Text;
using Rangbaazi.Sim.Diagnostics;
using Rangbaazi.Sim.FixedMath;
using Xunit.Abstractions;

namespace Rangbaazi.Sim.Tests;

/// <summary>
/// Golden traces for the GDScript port of the sim (client/sim): scripted matches with every
/// frame's inputs and the checksum after it, written to client/tests/golden. The GDScript tests
/// replay them and must match bit for bit, which proves the port behaves exactly like this
/// reference implementation. Run with RANGBAAZI_WRITE_GOLDENS=1 to (re)write the files; otherwise
/// this checks the files still match the C# sim.
/// </summary>
public class GoldenTraceTests
{
    private readonly ITestOutputHelper output;

    public GoldenTraceTests(ITestOutputHelper output) => this.output = output;

    /// <summary>
    /// A scripted match. <c>TimeLimit</c> &gt; 0 plays it under room rules on Rooftops (timed, rage, second wind).
    /// <c>Stocks</c> is each fighter's stocks in a stock match (99 keeps everyone in it to the end).
    /// <c>ArmNewer</c> hands every fighter one of the five newer weapons every 90 frames (the
    /// boomerang on), so each of them is in the trace whatever the boxes hold.
    /// <c>ArmEvery</c> &gt; 0 does the same over every weapon a crate can hold: every so many frames
    /// <c>f</c>, fighter <c>p</c> is given <c>list[(f / ArmEvery + p) % n]</c>, the list being
    /// <c>CrateList</c>, or with <c>ArmLists</c> the list <c>ArmLists[p % ArmLists.Length]</c>.
    /// <c>HoldLight</c> drives the first so many fighters (random-input scenarios only): see
    /// <see cref="HoldLightInput"/>. <c>Teams</c> puts the fighters in teams (<see cref="MatchRules.Teams"/>).
    /// <c>Size</c> plays a room scenario on the big level (<see cref="StageScaling"/>).
    /// <c>Powers</c> gives the fighters special powers (<see cref="MatchRules.Powers"/>).
    /// <c>Brawl</c> shapes the random inputs so the fighters stay in each other's reach: see <see cref="BrawlInput"/>.
    /// </summary>
    private sealed record Scenario(string Name, int Players, ulong Seed, int Frames, bool Guts, CpuLevel[]? Bots, ulong InputSeed, int TimeLimit = 0,
        bool Weapons = false, WeaponId[]? Signatures = null, bool ArmNewer = false, int ArmEvery = 0, int HoldLight = 0, int[]? Teams = null,
        int Stocks = 3, WeaponId[][]? ArmLists = null, int PressEvery = 30, StageSize Size = StageSize.Normal, int RingHold = 0, int RingClose = 0,
        int RingEndHold = 0, int RingEndClose = 0, int[]? Powers = null, bool Brawl = false);

    /// <summary>The all-weapons traces give each weapon 90 frames: they grow as crates hold more.</summary>
    private static readonly int AllWeaponsFrames = 90 * Weapons.CrateList.Length;

    /// <summary>
    /// The big-room trace's weapons. Even fighters only get shots that leave nothing behind (an Uzi
    /// among them, for bullets); odd fighters take turns between placed props that stay out (pads,
    /// gates, a decoy) and such shots. So the prop table fills; odd fighters sit at the placed limit
    /// of a big room (2), and a shot one fires into the full table replaces their own oldest placed
    /// prop; an even fighter who fires into a full table with no bullet in it has no placed prop of
    /// its own to replace, and its shot fizzles.
    /// </summary>
    private static readonly WeaponId[][] BigRoomLists =
    {
        new[] { WeaponId.Mines, WeaponId.TiffinStack, WeaponId.Bow, WeaponId.RubberChickenLauncher, WeaponId.SteelTumbler, WeaponId.Uzi,
            WeaponId.Chakram, WeaponId.Mines },
        new[] { WeaponId.Trampoline, WeaponId.TiffinStack, WeaponId.PortalDisc, WeaponId.Bow, WeaponId.Trampoline, WeaponId.RubberChickenLauncher,
            WeaponId.DecoyCrate, WeaponId.SteelTumbler },
    };

    private static readonly WeaponId[] SomeSignatures =
    {
        WeaponId.Uzi, WeaponId.Bow, WeaponId.None, WeaponId.BowlingBall, WeaponId.BaseballBat, WeaponId.CherryBombs,
    };

    private static readonly Scenario[] Scenarios =
    {
        new("random_2p", 2, 42, 1800, true, null, 3),
        new("random_4p", 4, 7, 1200, true, null, 11),
        new("bots_normal_vs_hard", 2, 1, 3000, true, new[] { CpuLevel.Normal, CpuLevel.Hard }, 0),
        new("bots_hard_vs_hard_no_guts", 2, 5, 3000, false, new[] { CpuLevel.Hard, CpuLevel.Hard }, 0),
        new("bots_easy_vs_normal", 2, 9, 2400, true, new[] { CpuLevel.Easy, CpuLevel.Normal }, 0),
        new("room_random_15p", 15, 3, 2460, true, null, 17, TimeLimit: 2400, Weapons: true, Signatures: SomeSignatures),
        new("room_bots_6p", 6, 21, 2760, true, new[] { CpuLevel.Hard, CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Normal, CpuLevel.Easy, CpuLevel.Hard }, 0, TimeLimit: 2700,
            Weapons: true, Signatures: SomeSignatures),
        new("weapons_random_4p", 4, 31, 2400, true, null, 23, Weapons: true, Signatures: SomeSignatures),
        new("weapons_bots_4p", 4, 8, 3600, true, new[] { CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Hard, CpuLevel.Easy }, 0,
            Weapons: true, Signatures: SomeSignatures),
        new("newer_weapons_random_4p", 4, 13, 2400, true, null, 29, Weapons: true, Signatures: SomeSignatures, ArmNewer: true),
        new("newer_weapons_bots_4p", 4, 17, 3600, true, new[] { CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Hard, CpuLevel.Easy }, 0,
            Weapons: true, Signatures: SomeSignatures, ArmNewer: true),
        // 99 stocks: nobody is out before the end, so every weapon is played (Coverage checks it).
        new("all_weapons_random_4p", 4, 52, AllWeaponsFrames, true, null, 50, Weapons: true, Signatures: SomeSignatures, ArmEvery: 90, HoldLight: 3,
            Stocks: 99),
        new("all_weapons_bots_4p", 4, 43, AllWeaponsFrames, true, new[] { CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Hard, CpuLevel.Easy }, 0,
            Weapons: true, Signatures: SomeSignatures, ArmEvery: 90, Stocks: 99),
        // Fifteen fighters under room rules, all firing: the placed limit of a big room (2), a full
        // prop table, shots that replace a bullet or their firer's own placed prop, and shots that fizzle.
        new("big_room_props_15p", 15, 76, 1800, true, null, 63, TimeLimit: 1800, Weapons: true, ArmEvery: 30, HoldLight: 15,
            ArmLists: BigRoomLists, PressEvery: 6),
        new("all_weapons_room_6p", 6, 47, AllWeaponsFrames + 60, true,
            new[] { CpuLevel.Hard, CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Normal, CpuLevel.Easy, CpuLevel.Hard }, 0, TimeLimit: AllWeaponsFrames,
            Weapons: true, Signatures: SomeSignatures, ArmEvery: 45),
        // Two teams of three with every weapon: the only trace in which Allies is more than "the same fighter".
        new("all_weapons_teams_6p", 6, 53, AllWeaponsFrames + 60, true,
            new[] { CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Hard, CpuLevel.Hard, CpuLevel.Easy, CpuLevel.Normal }, 0, TimeLimit: AllWeaponsFrames,
            Weapons: true, Signatures: SomeSignatures, ArmEvery: 45, Teams: new[] { 1, 2, 1, 2, 1, 2 }),
        // A full room of four teams on the big level (rooms v1, 6.2): 15 CPUs, weapons and hazards on.
        new("room_big_teams_15p", 15, 67, 2460, true,
            new[] { CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Hard, CpuLevel.Easy, CpuLevel.Normal, CpuLevel.Hard, CpuLevel.Hard, CpuLevel.Normal,
                CpuLevel.Easy, CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Hard, CpuLevel.Easy }, 0, TimeLimit: 2400,
            Weapons: true, Signatures: SomeSignatures, Teams: new[] { 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4 }, Size: StageSize.Big),
        // Battle royale v1: a stock match on the big level with a ring (RingClose > 0 plays under
        // MatchRules.BattleRoyale with a short ring). Four teams of two CPUs, two lives each.
        new("royale_bots_teams_8p", 8, 71, 3600, true,
            new[] { CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Hard, CpuLevel.Easy, CpuLevel.Normal, CpuLevel.Hard, CpuLevel.Hard, CpuLevel.Normal }, 0,
            Weapons: true, Signatures: SomeSignatures, Teams: new[] { 1, 1, 2, 2, 3, 3, 4, 4 }, Stocks: 2, RingHold: 300, RingClose: 1500,
            RingEndHold: 300, RingEndClose: 600),
        // Six mashing fighters with one life: they stray outside the ring and it rings them out; the
        // ring closes to nothing by frame 1320, which ends the match.
        new("royale_random_6p", 6, 73, 3300, true, null, 79, Weapons: true, Stocks: 1, RingHold: 120, RingClose: 600, RingEndHold: 120, RingEndClose: 480),
        // Special powers v1: the strongmen's grab, lift, carry and throw (1 Veer's, 2 Dewashish's).
        // Fists only, so the CPUs fight in reach of each other and grab often (Coverage checks it).
        new("powers_bots_4p", 4, 83, 3600, true, new[] { CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Hard, CpuLevel.Easy }, 0, Stocks: 99,
            Powers: new[] { 1, 2, 2, 1 }),
        // Mashing fighters: Throw comes at random, and so do the presses that mash and throw.
        new("powers_random_4p", 4, 89, 4800, true, null, 97, Stocks: 99, Powers: new[] { 1, 2, 0, 1 }, Brawl: true),
        // With everything else on: room rules, weapons, hazards, signatures.
        new("powers_room_bots_6p", 6, 101, 2760, true,
            new[] { CpuLevel.Hard, CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Normal, CpuLevel.Easy, CpuLevel.Hard }, 0, TimeLimit: 2700,
            Weapons: true, Signatures: SomeSignatures, Powers: new[] { 1, 2, 0, 2, 1, 0 }),
        // And in a battle royale on the big level: three teams of two, a ring.
        new("powers_royale_bots_6p", 6, 103, 3000, true,
            new[] { CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Hard, CpuLevel.Easy, CpuLevel.Normal, CpuLevel.Hard }, 0,
            Weapons: true, Signatures: SomeSignatures, Teams: new[] { 1, 1, 2, 2, 3, 3 }, Stocks: 2, RingHold: 300, RingClose: 1500,
            RingEndHold: 300, RingEndClose: 600, Powers: new[] { 1, 0, 2, 1, 0, 2 }),
    };

    /// <summary>The rules a scenario plays under; room scenarios copy <see cref="MatchRules.Room"/> with a short clock.</summary>
    private static MatchRules RulesFor(Scenario s)
    {
        if (s.RingClose > 0)
        {
            MatchRules royale = MatchRules.BattleRoyale(Stages.ById(Stages.Rooftops.Id, StageSize.Big)!, s.Stocks, s.Signatures, s.Teams);
            return new MatchRules
            {
                Stage = royale.Stage, Guts = s.Guts, Stocks = royale.Stocks, RagePercent = royale.RagePercent, RespawnShield = royale.RespawnShield,
                Health = royale.Health, GutsJosh = royale.GutsJosh, GutsDelayFrames = royale.GutsDelayFrames, RageJosh = royale.RageJosh,
                Weapons = true, Flurry = true, Hazards = true, Signatures = s.Signatures, Teams = s.Teams, Powers = s.Powers,
                RingHoldFrames = s.RingHold, RingCloseFrames = s.RingClose, RingMinHalf = royale.RingMinHalf, RingTickFrames = royale.RingTickFrames,
                RingEndHoldFrames = s.RingEndHold, RingEndCloseFrames = s.RingEndClose,
                // Royale loot (fun pass v1): the deck, faster crates, the bigger cap, crates in the ring, the loot waves.
                CrateDeck = royale.CrateDeck, FirstBoxFrames = royale.FirstBoxFrames, BoxIntervalMin = royale.BoxIntervalMin,
                BoxIntervalMax = royale.BoxIntervalMax, CrateCapBonus = royale.CrateCapBonus, CrateInRing = royale.CrateInRing,
                ItemLifeFrames = royale.ItemLifeFrames, LootWave = royale.LootWave,
            };
        }
        if (s.TimeLimit <= 0)
            return new MatchRules { Stage = Stages.Graybox, Guts = s.Guts, Weapons = s.Weapons, Flurry = s.Weapons, Signatures = s.Signatures, Teams = s.Teams, Stocks = s.Stocks,
                Powers = s.Powers };
        MatchRules room = MatchRules.Room(Stages.Rooftops, 1);
        return new MatchRules
        {
            Stage = s.Size == StageSize.Big ? Stages.ById(room.Stage.Id, StageSize.Big)! : room.Stage,
            Guts = s.Guts,
            TimeLimitFrames = s.TimeLimit,
            RagePercent = room.RagePercent,
            RespawnShield = room.RespawnShield,
            Health = room.Health,
            GutsJosh = room.GutsJosh,
            GutsDelayFrames = room.GutsDelayFrames,
            RageJosh = room.RageJosh,
            Weapons = s.Weapons,
            Flurry = s.Weapons,
            Hazards = true,
            Signatures = s.Signatures,
            Teams = s.Teams,
            Powers = s.Powers,
        };
    }

    /// <summary>
    /// What a trace played, counted from the state frame by frame (the sim keeps no counters): the
    /// frames each row's move was out or a prop of that row was on the stage, Teleporter blinks
    /// (and upward ones), Charpai pads, Chimta disarms, and for the prop table: a fighter placing
    /// a prop at the placed limit, a shot put in a full table over a bullet or over its firer's own
    /// placed prop, and a shot that fizzled for want of a slot.
    /// </summary>
    private sealed class Coverage
    {
        public readonly int[] RowFrames = new int[WeaponTable.Count];
        public int Blinks, UpBlinks, CharpaiPads, Disarms, AtPlacedLimit, OverBullet, OverOwnPlaced, Fizzles, MostShots, FullFrames;
        public bool MatchOverEarly;

        // Special powers: grabs that connected, throws released, held fighters who broke free, were
        // dropped (their thrower hit, stunned, knocked out or off the ground) or were knocked out of
        // the hands, and reaches that missed.
        public int Connects, Throws, BreakOuts, Drops, KnockedOut, Misses;
    }

    private static string Trace(Scenario s, out Coverage seen)
    {
        if (s.HoldLight > 0 && s.Bots != null) throw new InvalidOperationException("HoldLight drives random-input fighters only");
        MatchRules rules = RulesFor(s);
        GameState state = Simulation.CreateInitialState(rules, s.Players, s.Seed);
        var inputs = new Buttons[s.Players];
        seen = new Coverage();
        var json = new StringBuilder();
        json.Append("{\n");
        json.Append($"  \"name\": \"{s.Name}\",\n  \"players\": {s.Players},\n  \"seed\": {s.Seed},\n  \"frames\": {s.Frames},\n");
        json.Append($"  \"guts\": {(s.Guts ? "true" : "false")},\n");
        json.Append($"  \"stage\": \"{rules.Stage.Id}\",\n");
        if (rules.Stage.Size == StageSize.Big) json.Append("  \"stage_size\": \"big\",\n"); // only here, so the other traces keep their bytes
        if (rules.RingCloseFrames > 0) json.Append($"  \"ring\": [{rules.RingHoldFrames}, {rules.RingCloseFrames}, {rules.RingEndHoldFrames}, {rules.RingEndCloseFrames}],\n"); // only here, as above
        json.Append($"  \"time_limit_frames\": {rules.TimeLimitFrames},\n");
        json.Append($"  \"stocks\": {rules.Stocks},\n");
        json.Append($"  \"weapons\": {(rules.Weapons ? "true" : "false")},\n");
        json.Append($"  \"hazards\": {(rules.Hazards ? "true" : "false")},\n");
        json.Append($"  \"flurry\": {(rules.Flurry ? "true" : "false")},\n");
        json.Append($"  \"signatures\": [{string.Join(", ", (rules.Signatures ?? Array.Empty<WeaponId>()).Select(w => ((int)w).ToString()))}],\n");
        json.Append($"  \"arm_newer\": {(s.ArmNewer ? "true" : "false")},\n");
        json.Append($"  \"arm_every\": {s.ArmEvery},\n");
        json.Append($"  \"arm_lists\": [{string.Join(", ", (s.ArmLists ?? Array.Empty<WeaponId[]>()).Select(l => $"[{string.Join(", ", l.Select(w => ((int)w).ToString()))}]"))}],\n");
        json.Append($"  \"teams\": [{string.Join(", ", rules.Teams ?? Array.Empty<int>())}],\n");
        if (rules.Powers != null) json.Append($"  \"powers\": [{string.Join(", ", rules.Powers)}],\n"); // only here, so the other traces keep their bytes
        json.Append(s.Bots == null ? "  \"bots\": null,\n" : $"  \"bots\": [{string.Join(", ", s.Bots.Select(b => $"\"{b.ToString().ToLowerInvariant()}\""))}],\n");
        json.Append($"  \"initial\": \"{state.Checksum():X16}\",\n");
        json.Append("  \"steps\": [\n");
        for (int f = 0; f < s.Frames; f++)
        {
            if (s.ArmNewer && f % 90 == 0)
                for (int p = 0; p < s.Players; p++)
                {
                    if (!state.Fighters[p].IsActive) continue;
                    var w = (WeaponId)((int)WeaponId.Boomerang + (f / 90 + p) % 5);
                    state.Fighters[p].Weapon = w;
                    state.Fighters[p].WeaponSupply = Weapons.Get(w).Supply;
                }
            if (s.ArmEvery > 0 && f % s.ArmEvery == 0)
                for (int p = 0; p < s.Players; p++)
                {
                    if (!state.Fighters[p].IsActive) continue;
                    WeaponId[] list = s.ArmLists != null ? s.ArmLists[p % s.ArmLists.Length] : Weapons.CrateList;
                    WeaponId w = list[(f / s.ArmEvery + p) % list.Length];
                    state.Fighters[p].Weapon = w;
                    state.Fighters[p].WeaponSupply = Weapons.Get(w).Supply;
                }
            for (int p = 0; p < s.Players; p++)
            {
                inputs[p] = s.Bots != null
                    ? SparringBot.Think(state, rules, p, s.Bots[p])
                    : RandomInput(s.InputSeed, f, p);
                if (p < s.HoldLight) inputs[p] = HoldLightInput(s, f, p, inputs[p]);
                if (s.Brawl) inputs[p] = BrawlInput(state, p, f, inputs[p]);
            }
            GameState before = state.Clone();
            Simulation.Advance(state, rules, inputs);
            Count(seen, before, state, inputs);
            json.Append($"    [[{string.Join(",", inputs.Select(b => ((int)b).ToString()))}], \"{state.Checksum():X16}\"]");
            json.Append(f + 1 < s.Frames ? ",\n" : "\n");
        }
        seen.MatchOverEarly = state.MatchOver && (rules.TimeLimitFrames <= 0 || state.Frame < rules.TimeLimitFrames);
        json.Append("  ]\n}\n");
        return json.ToString();
    }

    /// <summary>
    /// A driven fighter's buttons: it keeps its random steering and, through each weapon's window
    /// of <c>ArmEvery</c> frames, holds Light, letting go for one frame every <c>PressEvery</c> so
    /// that each is a fresh press (the Gauntlet's three rows come out in turn). Every other press is
    /// Up + Light (the Teleporter's upward blink). In a window of 90 frames or more, one of each
    /// three neighbouring fighters (who are handed the same weapon one window apart) makes only two
    /// presses and then throws the weapon, pressing Drop weapon afresh every other frame from frame
    /// 60 (a thrown Gas Cylinder, Charpai or Spear becomes its hidden row).
    /// </summary>
    private static Buttons HoldLightInput(Scenario s, int f, int p, Buttons random)
    {
        int since = f % s.ArmEvery;
        Buttons b = random & (Buttons.Left | Buttons.Right);
        // One of each three neighbouring fighters throws the weapon late in its window: no third
        // press, then Drop weapon pressed afresh every other frame.
        bool drops = s.ArmEvery >= 90 && (f / s.ArmEvery + 2 * p) % 3 == 2;
        if (drops && since >= 60) return since % 2 == 0 && since < 80 ? b | Buttons.DropWeapon : b;
        // Up is held through every other press, starting with the first for odd fighters.
        if ((since / s.PressEvery + p) % 2 == 1) b |= Buttons.Up;
        return since % s.PressEvery == 0 ? b : b | Buttons.Light;
    }

    /// <summary>
    /// A brawling fighter's buttons (the powers trace): its random buttons without Dodge, Up, Down,
    /// Grab and Taunt; steered back towards the middle when more than 3 m from it, so the fighters
    /// stay in reach of each other; outside a grab, Throw only (and then on every other frame) when
    /// someone stands within 0.9 m in front, and then nothing else (unless held, a jump only in 16
    /// frames of every 64 and an attack in 8), so most reaches connect and a few miss; and, mid-grab,
    /// attack and Throw presses only in 8 frames of every 24 (fighter 0, who so often throws from a
    /// press in the lift) or from frame 6 x its index of the carry (the others), so some carries
    /// last long enough for the held fighter to mash free.
    /// </summary>
    private static Buttons BrawlInput(GameState state, int p, int f, Buttons random)
    {
        ref readonly Fighter me = ref state.Fighters[p];
        Buttons b = random & ~(Buttons.Dodge | Buttons.Up | Buttons.Down | Buttons.Grab | Buttons.Taunt);
        if (me.Position.X > Fix.FromInt(3)) b = (b & ~Buttons.Right) | Buttons.Left;
        else if (me.Position.X < Fix.FromInt(-3)) b = (b & ~Buttons.Left) | Buttons.Right;
        if (me.Action == FighterAction.Grab)
        {
            bool may = p == 0 ? f / 8 % 3 == 0 : me.GrabPhase == GrabPhase.Carry && me.ActionFrame >= 6 * p;
            if (!may) b &= ~(Buttons.Light | Buttons.Heavy | Buttons.DropWeapon);
            return b;
        }
        bool inFront = false;
        for (int o = 0; o < state.Fighters.Length; o++)
        {
            Fix ahead = (state.Fighters[o].Position.X - me.Position.X) * me.Facing;
            inFront |= o != p && state.Fighters[o].IsActive && ahead > Fix.Zero && ahead < Fix.FromRatio(9, 10);
        }
        b &= ~Buttons.DropWeapon;
        if (me.Action != FighterAction.Held)
        {
            if (f / 16 % 4 != 0) b &= ~Buttons.Jump; // mostly on the ground and not mid-attack, where a grab starts
            if (f / 8 % 8 != p) b &= ~(Buttons.Light | Buttons.Heavy);
        }
        if (inFront && f % 2 == 0) b = (b | Buttons.DropWeapon) & ~(Buttons.Left | Buttons.Right | Buttons.Jump | Buttons.Light | Buttons.Heavy);
        return b;
    }

    private static void Count(Coverage seen, GameState before, GameState after, Buttons[] inputs)
    {
        Fighter[] fighters = after.Fighters;
        Prop[] was = before.Props, now = after.Props;
        int boxSlots = Weapons.BoxSlots(fighters.Length);
        int limit = Weapons.PlacedLimit(fighters.Length);
        bool full = true, bullets = false;
        for (int i = boxSlots; i < was.Length; i++)
        {
            full &= was[i].Kind != PropKind.None;
            bullets |= was[i].Kind == PropKind.Shot && was[i].Shot == ShotKind.Bullet;
        }
        for (int i = 0; i < fighters.Length; i++)
        {
            ref Fighter a = ref fighters[i];
            ref Fighter b = ref before.Fighters[i];
            if (b.Holding == 0 && a.Holding != 0) seen.Connects++;
            if (b.ThrownBy == 0 && a.ThrownBy != 0) seen.Throws++;
            if (b.GrabPhase == GrabPhase.Reach && a.GrabPhase == GrabPhase.None && a.Action == FighterAction.Idle) seen.Misses++;
            if (b.HeldBy != 0 && a.HeldBy == 0 && a.ThrownBy == 0 && a.IsActive)
            {
                ref Fighter by = ref fighters[b.HeldBy - 1];
                if (a.Action == FighterAction.Hitstun) seen.KnockedOut++;
                else if (by.Action == FighterAction.Stunned && by.StunWeapon == 0 && a.Velocity.Y == Powers.BreakHop) seen.BreakOuts++;
                else seen.Drops++;
            }
            WeaponRow? row = a.Action == FighterAction.Attack ? Weapons.RowOfMove(a.Move) : null;
            if (row != null) seen.RowFrames[(int)row.Id]++;
            if (row != null && row.Use == WeaponUse.Blink && b.Weapon == WeaponId.Teleporter && a.WeaponSupply < b.WeaponSupply)
            {
                seen.Blinks++;
                if ((inputs[i] & Buttons.Up) != 0) seen.UpBlinks++;
            }
            // A disarm: the weapon left a hand that wasn't throwing, firing or swapping it, while a Chimta's move was out.
            if (b.Weapon != WeaponId.None && a.Weapon == WeaponId.None && a.Action == FighterAction.Hitstun
                && fighters.Any(o => o.Action == FighterAction.Attack && Weapons.RowOfMove(o.Move)?.Effect == WeaponEffect.Disarm))
                seen.Disarms++;
            // A shot of this fighter's that fizzled: its row's startup frame passed this frame with
            // nothing spent, nothing let go, and no new shot of its own.
            if (row != null && row.Use == WeaponUse.Shoot && a.ActionFrame == row.Startup && b.ActionFrame == row.Startup - 1 && b.Move == a.Move
                && a.Weapon == b.Weapon && a.WeaponSupply == b.WeaponSupply && (row.Spend == WeaponSpend.Use || row.Leave) && full && !bullets
                && !Enumerable.Range(0, now.Length).Any(k => IsNew(was[k], now[k]) && now[k].Owner == i))
                seen.Fizzles++;
        }
        if (full) seen.FullFrames++;
        seen.MostShots = Math.Max(seen.MostShots, now.Skip(boxSlots).Count(p => p.Kind != PropKind.None));
        for (int k = 0; k < now.Length; k++)
        {
            ref Prop p = ref now[k];
            if (p.Kind != PropKind.Shot) continue;
            seen.RowFrames[(int)p.Weapon]++;
            if (p.Weapon == WeaponId.ThrownCharpai && p.Shot == ShotKind.Pad) seen.CharpaiPads++;
            if (!IsNew(was[k], p)) continue;
            if (WeaponTable.Placed(p.Shot) && p.Owner >= 0 && PlacedOf(was, p.Owner) >= limit) seen.AtPlacedLimit++;
            if (k >= boxSlots && full && was[k].Kind == PropKind.Shot && p.Age == 1)
            {
                if (was[k].Shot == ShotKind.Bullet) seen.OverBullet++;
                else if (WeaponTable.Placed(was[k].Shot) && was[k].Owner == p.Owner) seen.OverOwnPlaced++;
            }
        }
    }

    /// <summary>A shot that wasn't in this slot a frame ago: put there this frame (and moved once), or left behind by a burst.</summary>
    private static bool IsNew(in Prop was, in Prop now) =>
        now.Kind == PropKind.Shot && now.Age <= 1 && (was.Kind != PropKind.Shot || was.Age >= now.Age || was.Shot != now.Shot || was.Owner != now.Owner);

    private static int WeaponsSlots(Scenario s) => Weapons.PropSlots(s.Players) - Weapons.BoxSlots(s.Players);

    private static int PlacedOf(Prop[] props, int owner) => props.Count(p => p.Kind == PropKind.Shot && p.Owner == owner && WeaponTable.Placed(p.Shot));

    /// <summary>
    /// The traces really play what they are there for, checked while they are written and every
    /// time they are compared: no stock trace ends before its last frame; the all-weapons random
    /// trace has every built row's move out or its props on the stage (the Gauntlet's three rows,
    /// the Thunder wave and the three thrown-as rows included), blinks ahead and upwards, and a
    /// thrown Charpai that became a pad (disarms are counted but too rare in random play to ask
    /// for: client/tests/test_weapon_rules.gd tests one); the big-room trace places props at the
    /// limit of 2, puts shots into a full table over a bullet and over the firer's own placed prop,
    /// and has shots that fizzle.
    /// </summary>
    private void CheckCoverage(Scenario s, Coverage c, List<string> failures)
    {
        string unplayed = string.Join(", ", Enumerable.Range(1, WeaponTable.Count - 1)
            .Where(i => WeaponTable.Rows[i].Built && c.RowFrames[i] == 0).Select(i => $"{i} {(WeaponId)i}"));
        output.WriteLine($"{s.Name}: unplayed [{unplayed}], blinks {c.Blinks} (up {c.UpBlinks}), charpai pads {c.CharpaiPads}, disarms {c.Disarms}, " +
            $"at the placed limit {c.AtPlacedLimit}, over a bullet {c.OverBullet}, over own placed {c.OverOwnPlaced}, fizzles {c.Fizzles}, most shot slots in use {c.MostShots} of {WeaponsSlots(s)} (full on {c.FullFrames} frames), over early {c.MatchOverEarly}");
        void Need(bool ok, string what)
        {
            if (!ok) failures.Add($"{s.Name}: {what}");
        }
        if (s.Powers != null)
        {
            output.WriteLine($"{s.Name}: grabs {c.Connects}, throws {c.Throws}, break-outs {c.BreakOuts}, drops {c.Drops}, knocked out of the hands {c.KnockedOut}, misses {c.Misses}");
            Need(c.Connects > 0 && c.Throws > 0, $"grabs {c.Connects}, throws {c.Throws}");
            if (s.Name is "powers_bots_4p" or "powers_random_4p")
                Need((c.BreakOuts > 0 || s.Bots != null) && c.Drops + c.KnockedOut > 0 && c.Misses > 0,
                    $"break-outs {c.BreakOuts}, drops {c.Drops}, knocked out of the hands {c.KnockedOut}, misses {c.Misses}");
        }
        if (s.TimeLimit <= 0 && s.Stocks > 3) Need(!c.MatchOverEarly, "ended before its last frame");
        // A ring that closes to nothing ends the match, whatever the fighters do.
        if (s.RingEndClose > 0 && s.Frames > s.RingHold + s.RingClose + s.RingEndHold + s.RingEndClose + 1900)
            Need(c.MatchOverEarly, "the closed ring didn't end the match");
        if (s.Name == "all_weapons_random_4p")
        {
            Need(unplayed == "", $"rows never played: {unplayed}");
            Need(c.Blinks > c.UpBlinks && c.UpBlinks > 0, $"blinks {c.Blinks}, upward {c.UpBlinks}");
            Need(c.CharpaiPads > 0, "no thrown Charpai became a pad");
        }
        if (s.Name == "big_room_props_15p")
        {
            Need(c.AtPlacedLimit > 0, "nobody placed a prop at the big room's limit of 2");
            Need(c.OverBullet > 0, "no shot went into a full table over a bullet");
            Need(c.OverOwnPlaced > 0, "no shot went into a full table over its firer's own placed prop");
            Need(c.Fizzles > 0, "no shot fizzled");
        }
    }


    /// <summary>Button mashing that changes often, like DeterminismTests.</summary>
    private static Buttons RandomInput(ulong seed, int frame, int player)
    {
        var rng = new SimRandom(seed ^ ((ulong)frame * 0x9E3779B97F4A7C15UL) ^ ((ulong)player << 56));
        return (Buttons)(rng.NextUInt() & 0x7FF);
    }

    [Fact]
    public void GoldenTracesMatchTheSim()
    {
        string dir = Path.Combine(RepoRoot(), "client", "tests", "golden");
        bool write = Environment.GetEnvironmentVariable("RANGBAAZI_WRITE_GOLDENS") == "1";
        if (write) Directory.CreateDirectory(dir);
        var failures = new List<string>();
        foreach (Scenario s in Scenarios)
        {
            string path = Path.Combine(dir, s.Name + ".json");
            string trace = Trace(s, out Coverage seen);
            CheckCoverage(s, seen, failures);
            if (write)
            {
                File.WriteAllText(path, trace);
                continue;
            }
            Assert.True(File.Exists(path), $"{path} is missing; run the tests with RANGBAAZI_WRITE_GOLDENS=1");
            Assert.True(File.ReadAllText(path).Replace("\r\n", "\n") == trace,
                $"{s.Name}.json no longer matches the C# sim; if the change is intended, rewrite the goldens (RANGBAAZI_WRITE_GOLDENS=1) and port it to client/sim");
        }
        Assert.True(failures.Count == 0, "a trace no longer plays what it is for:\n" + string.Join("\n", failures));
    }

    /// <summary>
    /// A hash of every arena stage, in the order StageDefinition.add_to hashes one in GDScript:
    /// each platform's min x, min y, max x, max y, then the spawn points, then the blast zone; then
    /// the same for every big level (StageScaling.BigAll), keyed "&lt;id&gt;@big".
    /// </summary>
    private static string ArenaStageHashes()
    {
        var json = new StringBuilder("{\n");
        var stages = ArenaStages.All.Concat(StageScaling.BigAll).ToList();
        for (int i = 0; i < stages.Count; i++)
        {
            StageDefinition s = stages[i];
            var h = new StateHasher();
            foreach (var p in s.Platforms)
            {
                h.Add(p.MinX.Raw);
                h.Add(p.MinY.Raw);
                h.Add(p.MaxX.Raw);
                h.Add(p.MaxY.Raw);
            }
            foreach (var sp in s.SpawnPoints)
            {
                h.Add(sp.X.Raw);
                h.Add(sp.Y.Raw);
            }
            h.Add(s.BlastZone.MinX.Raw);
            h.Add(s.BlastZone.MinY.Raw);
            h.Add(s.BlastZone.MaxX.Raw);
            h.Add(s.BlastZone.MaxY.Raw);
            foreach (Hazard z in s.Hazards)
            {
                h.Add((int)z.Kind);
                h.Add(z.Zone.MinX.Raw);
                h.Add(z.Zone.MinY.Raw);
                h.Add(z.Zone.MaxX.Raw);
                h.Add(z.Zone.MaxY.Raw);
                h.Add(z.Direction);
            }
            string key = s.Size == StageSize.Big ? s.Id + "@big" : s.Id;
            json.Append($"  \"{key}\": \"{h.Value:X16}\"{(i + 1 < stages.Count ? "," : "")}\n");
        }
        return json.Append("}\n").ToString();
    }

    [Fact]
    public void ArenaStageGoldenMatchesTheSim()
    {
        string path = Path.Combine(RepoRoot(), "client", "tests", "golden", "arena_stages.json");
        string hashes = ArenaStageHashes();
        if (Environment.GetEnvironmentVariable("RANGBAAZI_WRITE_GOLDENS") == "1")
        {
            File.WriteAllText(path, hashes);
            return;
        }
        Assert.True(File.Exists(path) && File.ReadAllText(path).Replace("\r\n", "\n") == hashes,
            "arena_stages.json doesn't match ArenaStages; rerun tools/gen_arena_stages.py and rewrite the goldens");
    }

    /// <summary>
    /// A hash of every row of the weapon table over its columns in order, and one of the shared
    /// spread list: what client/tests/test_weapon_table.gd computes from the GDScript table. A
    /// generated file that is stale in either sim fails its own side of this golden.
    /// </summary>
    private static string WeaponTableHashes()
    {
        var json = new StringBuilder("{\n");
        json.Append($"  \"columns\": {WeaponTable.ColumnCount},\n  \"rows\": [\n");
        for (int i = 0; i < WeaponTable.Rows.Length; i++)
        {
            var h = new StateHasher();
            foreach (long v in WeaponTable.Rows[i].Columns) h.Add(v);
            json.Append($"    \"{h.Value:X16}\"{(i + 1 < WeaponTable.Rows.Length ? "," : "")}\n");
        }
        var spreads = new StateHasher();
        foreach (Fix v in WeaponTable.Spreads) spreads.Add(v.Raw);
        json.Append($"  ],\n  \"spreads\": \"{spreads.Value:X16}\",\n");
        json.Append($"  \"crate_list\": [{string.Join(", ", Weapons.CrateList.Select(w => ((int)w).ToString()))}]\n");
        return json.Append("}\n").ToString();
    }

    [Fact]
    public void WeaponTableGoldenMatchesTheSim()
    {
        string path = Path.Combine(RepoRoot(), "client", "tests", "golden", "weapon_table.json");
        string hashes = WeaponTableHashes();
        if (Environment.GetEnvironmentVariable("RANGBAAZI_WRITE_GOLDENS") == "1")
        {
            File.WriteAllText(path, hashes);
            return;
        }
        Assert.True(File.Exists(path) && File.ReadAllText(path).Replace("\r\n", "\n") == hashes,
            "weapon_table.json doesn't match WeaponTable; rerun tools/gen_weapons.py and rewrite the goldens");
    }

    private static string RepoRoot()
    {
        string? dir = AppContext.BaseDirectory;
        while (dir != null && !File.Exists(Path.Combine(dir, "Rangbaazi.sln"))) dir = Path.GetDirectoryName(dir);
        return dir ?? throw new InvalidOperationException("Rangbaazi.sln not found above the test directory.");
    }
}
