using Rangbaazi.Sim.Diagnostics;
using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Sim.Tests;

/// <summary>
/// Owner pass v2, batch 3 (combat spec v0.4, section 14c): the set pieces. The black hole that opens
/// where it lands, rises 3 m, grows, pulls and bites everyone (its thrower and their team too) for
/// 8 s, one on the stage at a time, and that the CPU runs from whoever threw it; Dark Energy that hits
/// harder, slows, pushes a crowd apart and cancels a black hole; the RPG that locks on to a fighter
/// picked at random (now and then its own shooter) and steers only at them (Prop.Target). Each test
/// has a twin in client/tests/test_owner_pass_v2_set_pieces.gd.
/// </summary>
public class OwnerPassV2SetPieceTests
{
    private static readonly MatchRules Rules = new() { Stage = TestStages.Wide, Weapons = true, Guts = false };
    private static readonly MatchRules HealthRules = new() { Stage = TestStages.Wide, Weapons = true, Guts = false, Health = MatchRules.StandardHealth };
    private static readonly WeaponRow Hole = Weapons.Get(WeaponId.BlackHoleBomb);

    private static Fix Cm(int cm) => Fix.FromRatio(cm, 100);

    private static GameState Standing(params int[] xCm) => Standing(Rules, 1, xCm);

    private static GameState Standing(MatchRules rules, ulong seed, params int[] xCm)
    {
        var s = Simulation.CreateInitialState(rules, xCm.Length, seed);
        for (int i = 0; i < xCm.Length; i++)
        {
            ref Fighter f = ref s.Fighters[i];
            f.Position = new FixVec2(Cm(xCm[i]), Fix.Zero);
            f.Velocity = FixVec2.Zero;
            f.Grounded = true;
            f.Facing = i == 0 ? 1 : -1;
        }
        s.PropTimer = 1_000_000;
        return s;
    }

    private static void Arm(GameState s, int fighter, WeaponId w)
    {
        s.Fighters[fighter].Weapon = w;
        s.Fighters[fighter].WeaponSupply = Weapons.Get(w).Supply;
    }

    private static void Step(GameState s, params Buttons[] inputs) => Step(s, Rules, inputs);

    private static void Step(GameState s, MatchRules rules, params Buttons[] inputs)
    {
        var all = new Buttons[s.Fighters.Length];
        inputs.CopyTo(all, 0);
        Simulation.Advance(s, rules, all);
    }

    private static void Wait(GameState s, int frames, MatchRules? rules = null)
    {
        for (int i = 0; i < frames; i++) Step(s, rules ?? Rules);
    }

    private static int CountShots(GameState s, ShotKind kind)
    {
        int n = 0;
        foreach (Prop p in s.Props)
            if (p.Kind == PropKind.Shot && p.Shot == kind) n++;
        return n;
    }

    private static int FindShot(GameState s, ShotKind kind)
    {
        for (int i = 0; i < s.Props.Length; i++)
            if (s.Props[i].Kind == PropKind.Shot && s.Props[i].Shot == kind) return i;
        return -1;
    }

    /// <summary>An open black hole (its fuse at its pull) lying at x on the floor, in the last slot.</summary>
    private static int PutHole(GameState s, int owner, int xCm, int timer)
    {
        int slot = s.Props.Length - 1;
        s.Props[slot] = new Prop
        {
            Kind = PropKind.Shot, Shot = ShotKind.Hole, Weapon = WeaponId.BlackHoleBomb, Owner = owner, OwnerClear = true,
            Position = new FixVec2(Cm(xCm), Fix.Zero), Grounded = true, Timer = timer,
        };
        return slot;
    }

    private static Fix Middle(in Prop p) => p.Position.Y + Weapons.ShotHalf(in p);

    // ---- The black hole ----

    [Fact]
    public void AHoleOpensWhereItLandsThenRisesThreeMetresAndGrows()
    {
        GameState s = Standing(-3000);
        int slot = PutHole(s, 0, 0, Hole.Fuse);
        s.Props[slot].Position = new FixVec2(Fix.Zero, Fix.One);
        s.Props[slot].Grounded = false;
        int flew = 0;
        while (s.Props[slot].Timer > Hole.PullFrames && flew++ < 60) Step(s);
        Assert.Equal(Hole.PullFrames, s.Props[slot].Timer); // it opened the frame it came down
        Assert.Equal(Fix.Zero, s.Props[slot].Position.Y);
        Fix start = Middle(in s.Props[slot]);
        Assert.Equal(Hole.ShotHalf, start - s.Props[slot].Position.Y);

        Wait(s, Weapons.HoleRiseFrames);
        Assert.True(Fix.Abs(Middle(in s.Props[slot]) - (start + Fix.FromInt(3))) < Cm(1), $"its middle rose 3 m: {Middle(in s.Props[slot])}");
        Assert.Equal(Hole.ShotHalf + Hole.GrowHalf * Weapons.HoleRiseFrames / Hole.PullFrames, Weapons.ShotHalf(in s.Props[slot]));
        Fix risen = Middle(in s.Props[slot]);

        Wait(s, Hole.PullFrames - Weapons.HoleRiseFrames - 1);
        Assert.Equal(1, s.Props[slot].Timer);
        Assert.True(Fix.Abs(Middle(in s.Props[slot]) - risen) < Cm(1), "then it hangs there, growing about its middle");
        Assert.True(Weapons.ShotHalf(in s.Props[slot]) > Fix.FromRatio(19, 10), "nearly 4 m across by the end");
        Assert.Equal(FixVec2.Zero, s.Props[slot].Velocity);
        Step(s);
        Assert.Equal(0, CountShots(s, ShotKind.Hole)); // and bursts
    }

    [Fact]
    public void AHoleTakesEveryoneItsThrowerAndTheirTeamToo()
    {
        var rules = new MatchRules { Stage = TestStages.Wide, Weapons = true, Guts = false, Teams = new[] { 1, 1, 2 } };
        GameState s = Standing(rules, 1, 200, -200, 300);
        PutHole(s, 0, 0, Hole.PullFrames);
        Wait(s, 120, rules);
        for (int d = 0; d < 3; d++)
        {
            Assert.True(Fix.Abs(s.Fighters[d].Position.X) < Cm(50), $"{d} pulled in: {s.Fighters[d].Position.X}");
            Assert.True(s.Fighters[d].Position.Y > Fix.One, $"{d} lifted into it");
            Assert.True(s.Fighters[d].Josh > 20, $"{d} bitten: {s.Fighters[d].Josh}");
        }
        Assert.Equal(1, s.Fighters[2].LastHitBy); // the other team's bites are its thrower's
        Assert.NotEqual(1, s.Fighters[1].LastHitBy);
        int dealt = s.WeaponStats[Weapons.RecordSlots * Weapons.RecordSlotInts]; // all the thrower has done to others
        Assert.Equal(s.Fighters[2].Josh, dealt);                                 // only the other team's
        int before = s.Fighters[0].Josh;
        Wait(s, Hole.PullFrames, rules);
        Assert.Equal(0, CountShots(s, ShotKind.Hole));
        Assert.True(s.Fighters[0].Josh >= before + Hole.Damage, "its burst takes its thrower too");
        Assert.True(s.Fighters[1].Josh > Hole.Damage, "and their teammate");
    }

    [Fact]
    public void StandingRightUnderARisenHoleIsNoHidingPlace()
    {
        GameState s = Standing(-3000, 3000);
        PutHole(s, 0, 0, Hole.PullFrames);
        Wait(s, Weapons.HoleRiseFrames); // risen: its middle about 3.5 m up, its core well above a head
        s.Fighters[1].Position = new FixVec2(Cm(30), Fix.Zero);
        s.Fighters[1].Velocity = FixVec2.Zero;
        s.Fighters[1].Grounded = true;
        Wait(s, 40);
        Assert.True(s.Fighters[1].Position.Y > Fix.FromInt(2), $"lifted into it from under it: {s.Fighters[1].Position.Y}");
        Assert.True(s.Fighters[1].Josh > 0, "and bitten");
    }

    [Fact]
    public void FiveSecondsInsideAHoleIsAKnockOut()
    {
        GameState s = Standing(HealthRules, 1, -3000, 100);
        PutHole(s, 0, 0, Hole.PullFrames);
        Wait(s, 270, HealthRules);
        Assert.Equal(0, s.Fighters[1].Falls);
        Assert.True(s.Fighters[1].Josh >= 80, $"about 20 a second: {s.Fighters[1].Josh}");
        Wait(s, 60, HealthRules);
        Assert.Equal(1, s.Fighters[1].Falls); // knocked out inside it, about 5 s in
        Assert.Equal(1, s.Fighters[0].Kos);   // credited to its thrower
    }

    [Fact]
    public void ARunnerFromThreeMetresIsCaughtAndOneFromSixGetsAway()
    {
        GameState s = Standing(-3000, 300, -600);
        PutHole(s, 0, 0, Hole.PullFrames);
        for (int i = 0; i < 240; i++) Step(s, Buttons.None, Buttons.Right, Buttons.Left);
        Assert.Equal(0, s.Fighters[1].Josh); // the pull is weak at first: the near one is holding out
        for (int i = 0; i < Hole.PullFrames - 240 + 2; i++) Step(s, Buttons.None, Buttons.Right, Buttons.Left);
        Assert.Equal(0, CountShots(s, ShotKind.Hole));
        Assert.True(s.Fighters[1].Josh > Hole.Damage, $"caught as it grew: {s.Fighters[1].Josh}");
        Assert.Equal(0, s.Fighters[2].Josh);
        Assert.True(s.Fighters[2].Position.X < Fix.FromInt(-20), $"got away to {s.Fighters[2].Position.X}");
    }

    [Fact]
    public void AHoleNeverPullsAnyoneThroughTheFloor()
    {
        GameState s = Standing(-3000, 200, -400);
        PutHole(s, 0, 0, Hole.PullFrames);
        s.Fighters[2].Position = new FixVec2(Cm(-400), Fix.Half);
        s.Fighters[2].Grounded = false;
        for (int i = 0; i < Hole.PullFrames + 2; i++)
        {
            Step(s);
            Assert.True(s.Fighters[1].Position.Y >= Fix.Zero && s.Fighters[2].Position.Y >= Fix.Zero, $"frame {i}: above the floor");
        }
    }

    [Fact]
    public void OnlyOneBlackHoleIsEverOnTheStage()
    {
        GameState s = Standing(0, 5000);
        Arm(s, 0, WeaponId.BlackHoleBomb);
        int other = PutHole(s, 1, 5000, Hole.Fuse); // someone else's, still flying
        s.Props[other].Grounded = false;
        s.Props[other].Position = new FixVec2(Fix.FromInt(50), Fix.FromInt(20));
        Step(s, Buttons.Light);
        Wait(s, Hole.Startup);
        Assert.Equal(1, CountShots(s, ShotKind.Hole));                   // it fizzled
        Assert.Equal(WeaponId.BlackHoleBomb, s.Fighters[0].Weapon);      // nothing spent
        Assert.Equal(1, s.Fighters[0].WeaponSupply);

        s.Props[other] = default;
        Wait(s, 60);
        Step(s, Buttons.Light);
        Wait(s, Hole.Startup);
        Assert.Equal(1, CountShots(s, ShotKind.Hole));                   // with none out, it goes
        Assert.True(s.Fighters[0].Weapon == WeaponId.None || s.Fighters[0].WeaponSupply == 0);
    }

    [Fact]
    public void TheCpuRunsFromAnyHoleItsOwnTooAndDodgesWhenThePullIsStrong()
    {
        var rules = new MatchRules { Stage = TestStages.Wide, Weapons = true, Guts = false, Teams = new[] { 1, 1, 2 } };
        GameState own = Standing(rules, 1, -3000, 800, 4000);
        int slot = PutHole(own, 1, 0, Hole.Fuse); // its own, still flying
        own.Props[slot].Grounded = false;
        own.Props[slot].Position = new FixVec2(Fix.Zero, Fix.FromInt(2));
        Assert.Equal(Buttons.Right, SparringBot.Think(own, rules, 1, CpuLevel.Hard));

        GameState team = Standing(rules, 1, -3000, 800, 4000);
        PutHole(team, 0, 0, Hole.PullFrames); // its teammate's, just open: a run gets away from anywhere
        Assert.Equal(Buttons.Right, SparringBot.Think(team, rules, 1, CpuLevel.Hard));

        GameState strong = Standing(rules, 1, -3000, 600, 4000);
        PutHole(strong, 2, 0, Hole.PullFrames / 4); // three quarters through: no running out from 6 m
        Assert.Equal(Buttons.Dodge | Buttons.Right, SparringBot.Think(strong, rules, 1, CpuLevel.Hard));
        GameState far = Standing(rules, 1, -3000, 1500, 4000);
        PutHole(far, 2, 0, Hole.PullFrames / 4);
        Assert.Equal(Buttons.Right, SparringBot.Think(far, rules, 1, CpuLevel.Hard)); // from 15 m it runs
    }

    // ---- Dark Energy ----

    [Fact]
    public void DarkEnergyCancelsABlackHoleItTouchesWithNoBurst()
    {
        GameState s = Standing(-3000, 300);
        PutHole(s, 1, 0, Hole.PullFrames);
        Wait(s, 30);
        int hole = FindShot(s, ShotKind.Hole);
        Fix middle = Middle(in s.Props[hole]);
        s.Props[0] = new Prop
        {
            Kind = PropKind.Shot, Shot = ShotKind.Arrow, Weapon = WeaponId.DarkEnergy, Owner = 0, OwnerClear = true,
            Position = new FixVec2(Cm(-150), middle - Fix.Half), Velocity = new FixVec2(Weapons.Get(WeaponId.DarkEnergy).Vx, Fix.Zero),
        };
        int josh = s.Fighters[1].Josh;
        for (int i = 0; i < 20 && CountShots(s, ShotKind.Hole) > 0; i++) Step(s);
        Assert.Equal(0, CountShots(s, ShotKind.Hole));
        Assert.Equal(0, CountShots(s, ShotKind.Arrow)); // the orb is spent on it
        Wait(s, 5);
        Assert.True(s.Fighters[1].Josh - josh <= Weapons.HoleBiteDamage * 4, "no burst: at most the last bites");
    }

    [Fact]
    public void DarkEnergyHitsHarderSlowsAndPushesACrowdApart()
    {
        WeaponRow orb = Weapons.Get(WeaponId.DarkEnergy);
        Assert.Equal((16, WeaponEffect.Slow, true), (orb.Damage, orb.Effect, orb.Apart));
        GameState s = Standing(-3000, -30, 30);
        s.Props[0] = new Prop
        {
            Kind = PropKind.Shot, Shot = ShotKind.Arrow, Weapon = WeaponId.DarkEnergy, Owner = 0, OwnerClear = true,
            Position = new FixVec2(Fix.Zero, Fix.Half), Velocity = new FixVec2(orb.Vx, Fix.Zero),
        };
        Step(s);
        Assert.Equal((16, 16), (s.Fighters[1].Josh, s.Fighters[2].Josh));
        Assert.True(s.Fighters[1].SlowFrames > 0 && s.Fighters[2].SlowFrames > 0, "both slowed");
        Wait(s, 20);
        Assert.True(s.Fighters[1].Position.X < Cm(-60), $"the one behind its middle goes back: {s.Fighters[1].Position.X}");
        Assert.True(s.Fighters[2].Position.X > Cm(60), $"the one ahead goes on: {s.Fighters[2].Position.X}");
    }

    // ---- The RPG ----

    private static int FireRpg(GameState s)
    {
        Arm(s, 0, WeaponId.RPG);
        Step(s, Buttons.Light);
        Wait(s, Weapons.Get(WeaponId.RPG).Startup);
        int slot = FindShot(s, ShotKind.Missile);
        Assert.True(slot >= 0, "it fired");
        return s.Props[slot].Target;
    }

    [Fact]
    public void TheRpgLocksOnToARandomOpponentAndNowAndThenItsShooter()
    {
        var picks = new int[4];
        for (ulong seed = 1; seed <= 240; seed++)
        {
            int target = FireRpg(Standing(Rules, seed, 0, 600, -600));
            Assert.InRange(target, 1, 3);
            picks[target]++;
        }
        Assert.True(picks[1] > 0, "its shooter, now and then");
        Assert.True(picks[1] * 4 < picks[2] && picks[1] * 4 < picks[3], $"but rarely: {picks[1]}, {picks[2]}, {picks[3]}");
    }

    [Fact]
    public void AnRpgWithOneOpponentLeftAlwaysLocksOnToThem()
    {
        for (ulong seed = 1; seed <= 40; seed++)
        {
            GameState s = Standing(Rules, seed, 0, -600);
            ulong random = s.Random.State;
            Assert.Equal(2, FireRpg(s));
            Assert.Equal(random, s.Random.State); // nothing drawn from the stream
        }
        GameState alone = Standing(Rules, 1, 0);
        Assert.Equal(0, FireRpg(alone)); // nobody: it flies straight
        WeaponRow rpg = Weapons.Get(WeaponId.RPG);
        Wait(alone, rpg.Life - 2);
        Assert.Equal(1, CountShots(alone, ShotKind.Missile));
        Wait(alone, 2);
        Assert.Equal(0, CountShots(alone, ShotKind.Missile)); // and bursts at the end of its flight
    }

    private static int PutRocket(GameState s, int owner, int target)
    {
        WeaponRow rpg = Weapons.Get(WeaponId.RPG);
        s.Props[0] = new Prop
        {
            Kind = PropKind.Shot, Shot = ShotKind.Missile, Weapon = WeaponId.RPG, Owner = owner,
            Position = new FixVec2(Cm(100), Fix.One), Velocity = new FixVec2(rpg.Vx, Fix.Zero), Target = target,
        };
        return 0;
    }

    [Fact]
    public void ALockedRpgSteersOnlyAtItsTargetEvenItsOwnShooter()
    {
        // A fighter 4 m up over its path is not its target: a homing missile would climb to them.
        GameState s = Standing(0, 500, 1500);
        PutRocket(s, 0, 3);
        for (int f = 0; f < 60 && s.Fighters[2].Josh == 0; f++)
        {
            s.Fighters[1].Position = new FixVec2(Fix.FromInt(5), Fix.FromInt(4));
            s.Fighters[1].Velocity = FixVec2.Zero;
            s.Fighters[1].Grounded = false;
            Step(s);
            if (s.Props[0].Kind == PropKind.Shot) Assert.True(s.Props[0].Velocity.Y <= Fix.Zero, "it never climbs to the one overhead");
        }
        Assert.Equal(0, s.Fighters[1].Josh);
        Assert.True(s.Fighters[2].Josh > 0, "it reached its target");

        // Locked on to its own shooter: it turns round and comes back for them.
        GameState back = Standing(0, 4000);
        PutRocket(back, 0, 1);
        bool turned = false;
        for (int f = 0; f < Weapons.Get(WeaponId.RPG).Life && back.Fighters[0].Josh == 0; f++)
        {
            Step(back);
            turned |= back.Props[0].Kind == PropKind.Shot && back.Props[0].Velocity.X < Fix.Zero;
        }
        Assert.True(turned, "it turned round");
        Assert.True(back.Fighters[0].Josh > 0, "and burst on its shooter");
        Assert.Equal(0, back.Fighters[1].Josh);
    }

    // ---- Rollback ----

    [Fact]
    public void RollbackThroughAnOpenHoleALockedRpgAndACancelMatchesTheOriginalTimeline()
    {
        GameState s = Standing(HealthRules, 7, -400, 200, 600, -900);
        PutHole(s, 2, 0, Hole.PullFrames - 30);
        PutRocket(s, 0, 4); // after fighter 3, 9 m to the left, from high above the others
        s.Props[0].Position = new FixVec2(-Fix.One, Fix.FromInt(5));
        s.Props[0].Velocity = new FixVec2(-Weapons.Get(WeaponId.RPG).Vx, Fix.Zero);
        s.Props[1] = new Prop
        {
            Kind = PropKind.Shot, Shot = ShotKind.Arrow, Weapon = WeaponId.DarkEnergy, Owner = 3, OwnerClear = true,
            Position = new FixVec2(Fix.FromInt(-8), Fix.FromRatio(3, 2)), Velocity = new FixVec2(Weapons.Get(WeaponId.DarkEnergy).Vx, Fix.Zero),
        };
        Buttons[] Inputs(GameState g) => new[]
        {
            g.Frame % 9 == 0 ? Buttons.Light : Buttons.Left, g.Frame % 7 == 0 ? Buttons.Jump : Buttons.Right,
            SparringBot.Think(g, HealthRules, 2, CpuLevel.Hard), SparringBot.Think(g, HealthRules, 3, CpuLevel.Hard),
        };
        GameState saved = s.Clone();
        var sums = new ulong[120];
        bool held = false, locked = false;
        for (int i = 0; i < sums.Length; i++)
        {
            Simulation.Advance(s, HealthRules, Inputs(s));
            sums[i] = s.Checksum();
            held |= s.Fighters[1].Position.Y > Fix.One;
            foreach (Prop p in s.Props) locked |= p.Kind == PropKind.Shot && p.Target > 0;
        }
        Assert.True(held, "someone was held in the hole");
        Assert.True(locked, "the rocket was locked on");
        Assert.Equal(0, CountShots(s, ShotKind.Hole)); // the orb cancelled it (its fuse had 330 frames to go)
        GameState replay = s.Clone();
        replay.CopyFrom(saved);
        for (int i = 0; i < sums.Length; i++)
        {
            Simulation.Advance(replay, HealthRules, Inputs(replay));
            Assert.True(sums[i] == replay.Checksum(), $"the replay differs {i + 1} frames after the save");
        }

        // The lock is in the checksum and the copy.
        GameState a = Standing(0, 500);
        PutRocket(a, 0, 2);
        GameState b = a.Clone();
        Assert.Equal(2, b.Props[0].Target);
        b.Props[0].Target = 1;
        Assert.NotEqual(a.Checksum(), b.Checksum());
    }
}
