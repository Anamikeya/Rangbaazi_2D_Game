using Rangbaazi.Sim.Diagnostics;
using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Sim.Tests;

/// <summary>
/// Owner pass v2, batch 4 (combat spec v0.4, section 14d): stuck to someone or something
/// (Fighter.StuckFrames, StuckWeapon, StuckTo). The Badminton shuttle that ties the hands for 2 s
/// but leaves the feet and the head free; the Glue Gun that glues its target to the nearest one or
/// two opponents, who drag each other; the Bowling Ball that scoops whoever it rolls into up to ride
/// on it and flings them off, and its road roller (the throw button, hidden row 110) that flattens
/// everyone in its path. Each test has a twin in client/tests/test_owner_pass_v2_stuck.gd.
/// </summary>
public class OwnerPassV2StuckTests
{
    private static readonly MatchRules Rules = new() { Stage = TestStages.Wide, Weapons = true, Guts = false };
    private static readonly MatchRules HealthRules = new() { Stage = TestStages.Wide, Weapons = true, Guts = false, Health = MatchRules.StandardHealth };
    private static readonly WeaponRow Racket = Weapons.Get(WeaponId.BadmintonRacket);
    private static readonly WeaponRow Glue = Weapons.Get(WeaponId.GlueGun);
    private static readonly WeaponRow Ball = Weapons.Get(WeaponId.BowlingBall);

    private static Fix Cm(int cm) => Fix.FromRatio(cm, 100);

    private static GameState Standing(params int[] xCm) => Standing(Rules, xCm);

    private static GameState Standing(MatchRules rules, params int[] xCm)
    {
        var s = Simulation.CreateInitialState(rules, xCm.Length, 1);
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

    private static void Wait(GameState s, int frames)
    {
        for (int i = 0; i < frames; i++) Step(s);
    }

    private static int FindShot(GameState s, ShotKind kind)
    {
        for (int i = 0; i < s.Props.Length; i++)
            if (s.Props[i].Kind == PropKind.Shot && s.Props[i].Shot == kind) return i;
        return -1;
    }

    /// <summary>A glue blob of <paramref name="owner"/>'s, about to burst on the fighter standing at x.</summary>
    private static void PutGlue(GameState s, int owner, int xCm)
    {
        s.Props[s.Props.Length - 1] = new Prop
        {
            Kind = PropKind.Shot, Shot = ShotKind.Bomb, Weapon = WeaponId.GlueGun, Owner = owner, OwnerClear = true,
            Position = new FixVec2(Cm(xCm), Fix.One), Timer = Glue.Fuse,
        };
    }

    /// <summary>A rolling bowling ball of <paramref name="owner"/>'s at x, rolling right.</summary>
    private static int PutBall(GameState s, int owner, int xCm)
    {
        int slot = s.Props.Length - 1;
        s.Props[slot] = new Prop
        {
            Kind = PropKind.Shot, Shot = ShotKind.Roll, Weapon = WeaponId.BowlingBall, Owner = owner, OwnerClear = true,
            Position = new FixVec2(Cm(xCm), Fix.Zero), Velocity = new FixVec2(Ball.Vx, Fix.Zero), Grounded = true,
        };
        return slot;
    }

    private static void Tie(ref Fighter f, int by)
    {
        f.StuckFrames = Racket.EffectN;
        f.StuckWeapon = (int)WeaponId.BadmintonRacket;
        f.StuckTo = by + 1;
    }

    // ---- The Badminton shuttle ----

    [Fact]
    public void ARacketHitSticksTheShuttleOnForTwoSeconds()
    {
        GameState s = Standing(0, 100);
        Arm(s, 0, WeaponId.BadmintonRacket);
        Step(s, Buttons.Light);
        int frames = 0;
        while (s.Fighters[1].HitCount == 0 && frames++ < 30) Step(s);
        ref Fighter t = ref s.Fighters[1];
        Assert.Equal(1, t.HitCount);
        Assert.Equal(((int)WeaponId.BadmintonRacket, 1), (t.StuckWeapon, t.StuckTo));
        Assert.Equal(Racket.EffectN, t.StuckFrames);
        Assert.Equal(120, Racket.EffectN);
        Assert.True(Simulation.HandsTied(in t));
        Assert.Equal(Racket.Damage, t.Josh); // and the hit's own damage
        Wait(s, Racket.EffectN + 20); // it counts down out of hit-stop
        Assert.False(Simulation.HandsTied(in s.Fighters[1]));
        Assert.True(s.Fighters[1].StuckFrames < 0, "then nothing sticks for a while");
        Assert.Equal((0, 0), (s.Fighters[1].StuckWeapon, s.Fighters[1].StuckTo));
    }

    [Fact]
    public void TiedHandsCantAttackThrowOrPickUpButCanMoveJumpAndHeadbutt()
    {
        GameState s = Standing(0, 500);
        Arm(s, 0, WeaponId.Uzi);
        Tie(ref s.Fighters[0], 1);
        Step(s, Buttons.Light);
        Assert.Equal(FighterAction.Idle, s.Fighters[0].Action); // no shot
        Step(s, Buttons.None);
        Step(s, Buttons.DropWeapon);
        Assert.Equal((FighterAction.Idle, WeaponId.Uzi), (s.Fighters[0].Action, s.Fighters[0].Weapon)); // no throw
        Step(s, Buttons.None);
        Step(s, Buttons.Heavy);
        Assert.Equal((FighterAction.Attack, MoveId.UpHeavy), (s.Fighters[0].Action, s.Fighters[0].Move)); // the headbutt
        Assert.Equal(WeaponId.Uzi, s.Fighters[0].Weapon);
        Wait(s, 60);

        // Feet and jumps still work.
        for (int i = 0; i < 20; i++) Step(s, Buttons.Right);
        Assert.True(s.Fighters[0].Velocity.X > Fix.Zero);
        Step(s, Buttons.Jump);
        Assert.False(s.Fighters[0].Grounded);

        // No pickups: an item at their feet stays there.
        GameState p = Standing(0, 500);
        Tie(ref p.Fighters[0], 1);
        p.Props[0] = new Prop { Kind = PropKind.Item, Weapon = WeaponId.Talwar, Supply = 5, Owner = -1, Position = FixVec2.Zero, Grounded = true };
        Wait(p, 5);
        Assert.Equal(WeaponId.None, p.Fighters[0].Weapon);
        Assert.Equal(PropKind.Item, p.Props[0].Kind);
        Wait(p, Racket.EffectN);
        Assert.Equal(WeaponId.Talwar, p.Fighters[0].Weapon); // hands free again: picked up
    }

    [Fact]
    public void AShuttleNeverSticksOnSomeoneAlreadyStuckOrJustFreed()
    {
        GameState s = Standing(0, 100);
        Arm(s, 0, WeaponId.BadmintonRacket);
        s.Fighters[1].StuckFrames = -30; // freed 60 frames ago
        Step(s, Buttons.Light);
        int frames = 0;
        while (s.Fighters[1].HitCount == 0 && frames++ < 30) Step(s);
        Assert.Equal(1, s.Fighters[1].HitCount);
        Assert.Equal(0, s.Fighters[1].StuckWeapon);
        Assert.True(s.Fighters[1].StuckFrames < 0);
    }

    // ---- The Glue Gun ----

    [Fact]
    public void GlueSticksItsTargetToTheTwoNearestOpponentsWhoDragEachOther()
    {
        GameState s = Standing(0, 300, 400, 500, 900);
        Arm(s, 0, WeaponId.GlueGun);
        Step(s, Buttons.Light);
        int frames = 0;
        while (s.Fighters[1].StuckFrames <= 0 && frames++ < 40) Step(s);
        Assert.Equal(((int)WeaponId.GlueGun, 3), (s.Fighters[1].StuckWeapon, s.Fighters[1].StuckTo)); // to the nearest, fighter 2
        Assert.Equal(((int)WeaponId.GlueGun, 2), (s.Fighters[2].StuckWeapon, s.Fighters[2].StuckTo)); // the others to the target
        Assert.Equal(((int)WeaponId.GlueGun, 2), (s.Fighters[3].StuckWeapon, s.Fighters[3].StuckTo));
        Assert.Equal(0, s.Fighters[4].StuckFrames); // 6 m away: free
        Assert.Equal(0, s.Fighters[0].StuckFrames);
        for (int i = 1; i <= 3; i++) Assert.True(s.Fighters[i].SlowFrames > 0, $"fighter {i} is slowed");

        // Fighter 3 runs right: never more than the rope away from the target, who is dragged along.
        Fix x1 = s.Fighters[1].Position.X;
        for (int i = 0; i < 60; i++)
        {
            Step(s, Buttons.None, Buttons.None, Buttons.None, Buttons.Right);
            Assert.True(Fix.Abs(s.Fighters[3].Position.X - s.Fighters[1].Position.X) <= Weapons.GlueRope + Cm(1), $"frame {i}");
        }
        Assert.True(s.Fighters[1].Position.X > x1 + Fix.One, "the target is dragged");
        Assert.True(Fix.Abs(s.Fighters[2].Position.X - s.Fighters[1].Position.X) <= Weapons.GlueRope + Cm(1), "and stays by their own partner");
        Wait(s, Glue.EffectN);
        for (int i = 1; i <= 3; i++) Assert.True(s.Fighters[i].StuckFrames < 0, $"fighter {i} is free");
    }

    [Fact]
    public void GlueCatchesOnlyOpponentsAndAloneItOnlySlows()
    {
        var teams = new MatchRules { Stage = TestStages.Wide, Weapons = true, Guts = false, Teams = new[] { 1, 2, 1 } };
        GameState s = Standing(teams, 0, 500, 600);
        PutGlue(s, 0, 500);
        Step(s, teams);
        Assert.Equal(1, s.Fighters[1].HitCount);
        Assert.Equal(0, s.Fighters[1].StuckFrames); // the only one near is the shooter's teammate: not glued
        Assert.Equal(0, s.Fighters[2].StuckFrames);
        Assert.Equal(Glue.EffectN, s.Fighters[1].SlowFrames); // but slowed
        Assert.Equal(0, s.Fighters[1].Josh - 1); // soft: the glue's 1 damage, no knockback
        Assert.Equal(FighterAction.Idle, s.Fighters[1].Action);
    }

    [Fact]
    public void AStrandSnapsWhenThePartnerIsKnockedOut()
    {
        GameState s = Standing(0, 500, 600);
        PutGlue(s, 0, 500);
        Step(s);
        Assert.Equal(3, s.Fighters[1].StuckTo);
        s.Fighters[2].Position = new FixVec2(Fix.Zero, Fix.FromInt(-200)); // under the blast line
        Step(s);
        Assert.False(s.Fighters[2].IsActive);
        Assert.Equal(0, s.Fighters[2].StuckFrames); // a KO clears it
        Step(s);
        Assert.Equal(0, s.Fighters[1].StuckTo); // the strand snapped
        Assert.True(s.Fighters[1].StuckFrames > 0, "still glued (and slowed) until it wears off");
    }

    // ---- The Bowling Ball ----

    [Fact]
    public void ARiderIsKnockedOffByAHitAndFlungWhenTheBallStops()
    {
        GameState s = Standing(-2000, 0);
        int ball = PutBall(s, 0, -100);
        Step(s);
        Assert.Equal(-(ball + 1), s.Fighters[1].StuckTo);
        // A hit with knockback (an arrow of the bowler's) knocks them off: they fly with the hit, not the ball.
        GameState hit = s.Clone();
        Fighter rider = hit.Fighters[1];
        hit.Props[0] = new Prop
        {
            Kind = PropKind.Shot, Shot = ShotKind.Arrow, Weapon = WeaponId.Bow, Owner = 0, OwnerClear = true,
            Position = new FixVec2(rider.Position.X + Cm(60), rider.Position.Y + Cm(80)), Velocity = new FixVec2(-Weapons.Get(WeaponId.Bow).Vx, Fix.Zero),
        };
        Step(hit);
        Assert.Equal(1, hit.Fighters[1].HitCount);
        Assert.True(hit.Fighters[1].StuckFrames < 0, "off the ball");
        Wait(hit, 5);
        Assert.NotEqual(hit.Props[ball].Position.X, hit.Fighters[1].Position.X);

        // The ball comes to rest under them: flung off with its hit at once.
        s.Props[ball].Age = Ball.Life - 1;
        Step(s);
        Assert.Equal(PropKind.Item, s.Props[ball].Kind);
        Assert.True(s.Fighters[1].StuckFrames < 0);
        Assert.Equal(Ball.Damage, s.Fighters[1].Josh);
        Assert.Equal(0, s.Fighters[1].LastHitBy - 1); // credited to the bowler
    }

    [Fact]
    public void ABallRollsIntoSomeoneAlreadyStuckAndHitsThemAsBefore()
    {
        GameState s = Standing(-2000, 0);
        Tie(ref s.Fighters[1], 0);
        PutBall(s, 0, -100);
        Step(s);
        Assert.Equal((int)WeaponId.BadmintonRacket, s.Fighters[1].StuckWeapon);
        Assert.Equal(Ball.Damage, s.Fighters[1].Josh);
        Assert.Equal(FighterAction.Hitstun, s.Fighters[1].Action);
    }

    [Fact]
    public void ARiderCarriedOffTheStageIsTheBowlersKnockOut()
    {
        var narrow = new MatchRules { Stage = Stages.Graybox, Weapons = true, Guts = false };
        GameState s = Standing(narrow, 0, 300);
        PutBall(s, 0, 200);
        s.Props[^1].Velocity = new FixVec2(Ball.Vx, Fix.Zero);
        bool rode = false;
        for (int i = 0; i < 400 && s.Fighters[1].Falls == 0; i++)
        {
            Step(s, narrow);
            rode |= s.Fighters[1].StuckFrames > 0;
        }
        Assert.True(rode);
        Assert.Equal(1, s.Fighters[1].Falls);
        Assert.Equal(1, s.Fighters[0].Kos);
    }

    [Fact]
    public void TheThrowButtonBowlsTheRoadRollerThatFlattensEveryoneInItsPath()
    {
        WeaponRow roller = Weapons.Get(WeaponId.BowledBall);
        Assert.Equal((int)WeaponId.BowledBall, Ball.ThrownAs);
        Assert.Equal((WeaponId.BowlingBall, false, WeaponEffect.Flatten), (roller.Credit, roller.Crate, roller.Effect));
        GameState s = Standing(0, 400, 600);
        Arm(s, 0, WeaponId.BowlingBall);
        Step(s, Buttons.DropWeapon);
        Wait(s, rulesStartup());
        Assert.Equal(WeaponId.None, s.Fighters[0].Weapon); // it left the hand
        int shot = FindShot(s, ShotKind.Roll);
        Assert.True(shot >= 0);
        Assert.Equal(WeaponId.BowledBall, s.Props[shot].Weapon);
        Assert.True(s.Props[shot].Velocity.X > Ball.Vx, "much faster than a roll");
        bool flat1 = false, flat2 = false;
        for (int i = 0; i < 40; i++)
        {
            Step(s);
            flat1 |= s.Fighters[1].Action == FighterAction.Stunned && s.Fighters[1].StunWeapon == (int)WeaponId.BowlingBall;
            flat2 |= s.Fighters[2].Action == FighterAction.Stunned && s.Fighters[2].StunWeapon == (int)WeaponId.BowlingBall;
        }
        Assert.True(flat1 && flat2, "both flattened, one after the other");
        Assert.Equal((roller.Damage, roller.Damage), (s.Fighters[1].Josh, s.Fighters[2].Josh));
        Assert.Equal(0, s.Fighters[1].StuckFrames); // flattened, not scooped
        Wait(s, roller.Life);
        Assert.Equal(-1, FindShot(s, ShotKind.Roll)); // and then it is gone

        static int rulesStartup() => Rules.Tuning.Moves[MoveId.WeaponThrow].Startup;
    }

    // ---- Rollback ----

    [Fact]
    public void RollbackThroughATieAGlueAndARideMatchesTheOriginalTimeline()
    {
        GameState s = Standing(HealthRules, -150, 0, 400, 500, 900);
        Arm(s, 0, WeaponId.BadmintonRacket);
        PutBall(s, 4, -1200);
        s.Props[0] = s.Props[^1];
        s.Props[^1] = default;
        PutGlue(s, 4, 400);
        Buttons[] Inputs(GameState g) => new[]
        {
            g.Frame % 6 == 0 ? Buttons.Light : Buttons.Right, g.Frame % 11 == 0 ? Buttons.Heavy : Buttons.Left,
            SparringBot.Think(g, HealthRules, 2, CpuLevel.Hard), g.Frame % 5 == 0 ? Buttons.Jump : Buttons.Right,
            SparringBot.Think(g, HealthRules, 4, CpuLevel.Normal),
        };
        GameState saved = s.Clone();
        var sums = new ulong[150];
        bool tied = false, glued = false, rode = false;
        for (int i = 0; i < sums.Length; i++)
        {
            Simulation.Advance(s, HealthRules, Inputs(s));
            sums[i] = s.Checksum();
            foreach (Fighter f in s.Fighters)
            {
                tied |= Simulation.HandsTied(in f);
                glued |= f.StuckFrames > 0 && f.StuckWeapon == (int)WeaponId.GlueGun && f.StuckTo > 0;
                rode |= f.StuckFrames > 0 && f.StuckTo < 0;
            }
        }
        Assert.True(glued, "someone was glued");
        Assert.True(rode, "someone rode the ball");
        Assert.True(tied, "someone's hands were tied");
        GameState replay = s.Clone();
        replay.CopyFrom(saved);
        for (int i = 0; i < sums.Length; i++)
        {
            Simulation.Advance(replay, HealthRules, Inputs(replay));
            Assert.True(sums[i] == replay.Checksum(), $"the replay differs {i + 1} frames after the save");
        }

        // Each stuck field is in the checksum and the copy.
        GameState a = Standing(0, 500);
        foreach (int field in new[] { 0, 1, 2 })
        {
            GameState b = a.Clone();
            if (field == 0) b.Fighters[1].StuckFrames = 5;
            if (field == 1) b.Fighters[1].StuckWeapon = 5;
            if (field == 2) b.Fighters[1].StuckTo = -5;
            Assert.NotEqual(a.Checksum(), b.Checksum());
            GameState c = a.Clone();
            c.CopyFrom(b);
            Assert.Equal(b.Checksum(), c.Checksum());
        }
    }
}
