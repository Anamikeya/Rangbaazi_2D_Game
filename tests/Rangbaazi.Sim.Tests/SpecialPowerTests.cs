using Rangbaazi.Sim.Diagnostics;
using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Sim.Tests;

/// <summary>
/// Special powers v1 (docs/design/special-powers-v1.md): the strongmen's grab, lift, carry and
/// throw. Each test has a twin in client/tests/test_special_powers.gd.
/// </summary>
public class SpecialPowerTests
{
    private const Buttons Throw = Buttons.DropWeapon;
    private const int Veer = Power.Press;
    private const int Dewashish = Power.Hammer;

    /// <summary>A 32 m floor, the blast lines 1.2 m past its ends, as an arena's are.</summary>
    private static readonly StageDefinition Arena = new()
    {
        Id = "test-arena",
        Platforms = new[] { new FixRect(Fix.FromInt(-16), Fix.FromInt(-2), Fix.FromInt(16), Fix.Zero) },
        SpawnPoints = new[] { new FixVec2(Fix.FromInt(-2), Fix.Zero), new FixVec2(Fix.FromInt(2), Fix.Zero) },
        BlastZone = new FixRect(Fix.FromRatio(-86, 5), Fix.FromInt(-10), Fix.FromRatio(86, 5), Fix.FromInt(40)),
    };

    private static Fix Cm(int cm) => Fix.FromRatio(cm, 100);

    /// <summary>Fists only on the 1 km floor, Guts off, fighter 0 with this power.</summary>
    private static MatchRules Rules(int power = Veer, int[]? others = null, StageDefinition? stage = null, bool weapons = false, int[]? teams = null) => new()
    {
        Stage = stage ?? TestStages.Wide, Guts = false, Weapons = weapons, Teams = teams,
        Powers = new[] { power }.Concat(others ?? Array.Empty<int>()).ToArray(),
    };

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

    private static void Step(GameState s, MatchRules rules, params Buttons[] inputs)
    {
        var all = new Buttons[s.Fighters.Length];
        inputs.CopyTo(all, 0);
        Simulation.Advance(s, rules, all);
    }

    private static void Wait(GameState s, MatchRules rules, int frames)
    {
        for (int i = 0; i < frames; i++) Step(s, rules);
    }

    /// <summary>Fighter 0 presses Throw and the reach runs to the frame the grab connects (or 12 frames pass).</summary>
    private static void Grab(GameState s, MatchRules rules)
    {
        Step(s, rules, Throw);
        for (int i = 0; i < 12 && s.Fighters[0].Holding == 0; i++) Step(s, rules);
    }

    /// <summary>From the connect to the first carry frame (the hit-stop, then the lift).</summary>
    private static void ToCarry(GameState s, MatchRules rules)
    {
        for (int i = 0; i < 40 && s.Fighters[0].GrabPhase != GrabPhase.Carry; i++) Step(s, rules);
    }

    /// <summary>Fighter 0 presses Throw in the carry and the throw runs to its release frame.</summary>
    private static void DoThrow(GameState s, MatchRules rules, Buttons held = Buttons.None)
    {
        Step(s, rules, Throw | held);
        Wait(s, rules, Powers.ReleaseFrame);
    }

    private static void GrabAndThrow(GameState s, MatchRules rules)
    {
        Grab(s, rules);
        ToCarry(s, rules);
        DoThrow(s, rules);
    }

    private static GameState Carried(MatchRules rules, params int[] xCm)
    {
        var s = Standing(rules, xCm.Length == 0 ? new[] { 0, 100 } : xCm);
        Grab(s, rules);
        ToCarry(s, rules);
        return s;
    }

    // ---- Who has it, and the button ----

    [Fact]
    public void OnlyAFighterWithAPowerGrabs()
    {
        MatchRules rules = Rules(Power.None);
        var s = Standing(rules, 0, 100);
        Step(s, rules, Throw);
        Assert.Equal(FighterAction.Idle, s.Fighters[0].Action);
        Assert.False(rules.HasPowers());
        rules = Rules();
        s = Standing(rules, 0, 100);
        Step(s, rules, Throw);
        Assert.Equal((FighterAction.Grab, GrabPhase.Reach, 0), (s.Fighters[0].Action, s.Fighters[0].GrabPhase, s.Fighters[0].ActionFrame));
        Step(s, rules, Buttons.None, Throw);
        Assert.Equal(FighterAction.Idle, s.Fighters[1].Action);
        Assert.Equal(Power.None, rules.PowerOf(5));
    }

    [Fact]
    public void TheGrabStartsOnTheGroundWithTheCooldownOverAndFreeHands()
    {
        MatchRules rules = Rules();
        var s = Standing(rules, 0, 500);
        s.Fighters[0].Grounded = false;
        s.Fighters[0].Position.Y = Cm(300);
        Step(s, rules, Throw);
        Assert.Equal(FighterAction.Idle, s.Fighters[0].Action);
        s = Standing(rules, 0, 500);
        s.Fighters[0].PowerCooldown = 2;
        Step(s, rules, Throw);
        Assert.Equal(FighterAction.Idle, s.Fighters[0].Action);
        s = Standing(rules, 0, 500);
        s.Fighters[0].BucketFrames = 50;
        Step(s, rules, Throw);
        Assert.Equal(FighterAction.Idle, s.Fighters[0].Action);
        s = Standing(rules, 0, 500);
        s.Fighters[0].StuckFrames = 50;
        s.Fighters[0].StuckWeapon = (int)WeaponId.BadmintonRacket;
        s.Fighters[0].StuckTo = 2;
        Assert.True(Simulation.HandsTied(in s.Fighters[0]));
        Step(s, rules, Throw);
        Assert.Equal(FighterAction.Idle, s.Fighters[0].Action);
        s = Standing(rules, 0, 500);
        s.Fighters[0].PreviousButtons = Throw;
        Step(s, rules, Throw);
        Assert.Equal(FighterAction.Idle, s.Fighters[0].Action); // only a fresh press
    }

    [Fact]
    public void AnArmedStrongmanThrowsTheWeaponInstead()
    {
        MatchRules rules = Rules(weapons: true);
        var s = Standing(rules, 0, 100);
        s.Fighters[0].Weapon = WeaponId.Belan;
        s.Fighters[0].WeaponSupply = 5;
        Step(s, rules, Throw);
        Assert.Equal((FighterAction.Attack, MoveId.WeaponThrow, 0), (s.Fighters[0].Action, s.Fighters[0].Move, s.Fighters[0].GrabPhase));
    }

    // ---- The reach ----

    [Fact]
    public void TheGrabBoxReaches1Point7MetresOnFrames10And11Only()
    {
        MatchRules rules = Rules();
        var s = Standing(rules, 0, 160);
        Step(s, rules, Throw);
        Wait(s, rules, 9);
        Assert.Equal((9, 0), (s.Fighters[0].ActionFrame, s.Fighters[0].Holding));
        Step(s, rules);
        Assert.Equal((2, 1, FighterAction.Held), (s.Fighters[0].Holding, s.Fighters[1].HeldBy, s.Fighters[1].Action));
        Assert.Equal((GrabPhase.Lift, 0), (s.Fighters[0].GrabPhase, s.Fighters[0].ActionFrame));
        Assert.Equal((4, 4, 0), (s.Fighters[0].HitStop, s.Fighters[1].HitStop, s.Fighters[1].Josh));

        s = Standing(rules, 0, 180);
        Grab(s, rules);
        Assert.Equal(0, s.Fighters[0].Holding);

        s = Standing(rules, 0, 500);
        Step(s, rules, Throw);
        Wait(s, rules, 10);
        s.Fighters[1].Position.X = Cm(100);
        Step(s, rules);
        Assert.Equal((2, GrabPhase.Lift), (s.Fighters[0].Holding, s.Fighters[0].GrabPhase)); // caught on frame 11
        s = Standing(rules, 0, 500);
        Step(s, rules, Throw);
        Wait(s, rules, 11);
        s.Fighters[1].Position.X = Cm(100);
        Wait(s, rules, 5);
        Assert.Equal((0, FighterAction.Grab), (s.Fighters[0].Holding, s.Fighters[0].Action)); // frame 12 on: the box is gone

        s = Standing(rules, 0, -100);
        Grab(s, rules);
        Assert.Equal(0, s.Fighters[0].Holding); // nobody behind
        s = Standing(rules, 0, 100);
        s.Fighters[1].Grounded = false;
        Step(s, rules, Throw);
        for (int i = 0; i < 10; i++)
        {
            s.Fighters[1].Position.Y = Cm(170);
            s.Fighters[1].Velocity.Y = Fix.Zero;
            Step(s, rules);
        }
        Assert.Equal(0, s.Fighters[0].Holding); // nobody above the box
    }

    [Fact]
    public void AMissRuns36FramesAndStartsThe3SecondCooldown()
    {
        MatchRules rules = Rules();
        var s = Standing(rules, 0, 500);
        Step(s, rules, Throw);
        Wait(s, rules, 35);
        Assert.Equal((FighterAction.Grab, 35, 0), (s.Fighters[0].Action, s.Fighters[0].ActionFrame, s.Fighters[0].PowerCooldown));
        Step(s, rules);
        Assert.Equal((FighterAction.Idle, 0, 180), (s.Fighters[0].Action, s.Fighters[0].GrabPhase, s.Fighters[0].PowerCooldown));
        Step(s, rules, Throw);
        Assert.Equal(FighterAction.Idle, s.Fighters[0].Action);
        Wait(s, rules, 178);
        Assert.Equal(1, s.Fighters[0].PowerCooldown);
        Step(s, rules);
        Step(s, rules, Throw);
        Assert.Equal(FighterAction.Grab, s.Fighters[0].Action);
    }

    [Fact]
    public void AReachLocksSteeringAndCanBeHit()
    {
        MatchRules rules = Rules();
        var s = Standing(rules, 0, 300);
        Step(s, rules, Throw);
        Step(s, rules, Buttons.Right | Buttons.Jump);
        Assert.Equal((Fix.Zero, true, FighterAction.Grab), (s.Fighters[0].Velocity.X, s.Fighters[0].Grounded, s.Fighters[0].Action));
        s.Fighters[1].Position.X = Cm(100);
        Step(s, rules, Buttons.None, Buttons.Light);
        Wait(s, rules, 4);
        Assert.Equal((FighterAction.Hitstun, 6), (s.Fighters[0].Action, s.Fighters[0].Josh));
        Assert.Equal((0, 180, 0), (s.Fighters[0].GrabPhase, s.Fighters[0].PowerCooldown, s.Fighters[0].Holding));
    }

    // ---- Who can be grabbed ----

    private delegate void Prepare(GameState s);

    private static GameState Try(MatchRules rules, Prepare prepare)
    {
        var s = Standing(rules, 0, 100);
        prepare(s);
        Grab(s, rules);
        return s;
    }

    [Fact]
    public void WhoCannotBeGrabbed()
    {
        Assert.Equal(0, Try(Rules(teams: new[] { 1, 1 }), _ => { }).Fighters[0].Holding); // a teammate
        MatchRules rules = Rules();
        Assert.Equal(0, Try(rules, s => s.Fighters[1].ArmorFrames = 100).Fighters[0].Holding);
        Assert.Equal(0, Try(rules, s => s.Fighters[1].GrabImmune = 100).Fighters[0].Holding);
        Assert.Equal(0, Try(rules, s => s.Fighters[1].Action = FighterAction.Respawning).Fighters[0].Holding);
        Assert.Equal(0, Try(rules, s => s.Fighters[1].Action = FighterAction.Eliminated).Fighters[0].Holding);
        Assert.Equal(0, Try(rules, s =>
        {
            s.Fighters[1].StuckFrames = 100;
            s.Fighters[1].StuckWeapon = (int)WeaponId.BowlingBall;
            s.Fighters[1].StuckTo = -1;
        }).Fighters[0].Holding); // riding a ball

        // A dodge's intangible frames: the grab just misses, and the reach goes on.
        var d = Standing(rules, 0, 100);
        Step(d, rules, Throw);
        Wait(d, rules, 7);
        Step(d, rules, Buttons.None, Buttons.Dodge);
        Wait(d, rules, 4);
        Assert.Equal((0, FighterAction.Grab, 12), (d.Fighters[0].Holding, d.Fighters[0].Action, d.Fighters[0].ActionFrame));
        Assert.Equal(FighterAction.Dodge, d.Fighters[1].Action);
    }

    [Fact]
    public void OneAlreadyHeldOrCarryingCannotBeGrabbed()
    {
        MatchRules rules = Rules(Veer, new[] { 0, Veer });
        var s = Standing(rules, 0, 100, 250);
        Grab(s, rules);
        Assert.Equal(2, s.Fighters[0].Holding);
        ToCarry(s, rules);
        s.Fighters[2].Position.X = Cm(100);
        s.Fighters[2].Facing = -1;
        Step(s, rules, Buttons.None, Buttons.None, Throw);
        Wait(s, rules, 12);
        Assert.Equal((0, FighterAction.Grab), (s.Fighters[2].Holding, s.Fighters[2].Action));
        Assert.Equal((2, 1), (s.Fighters[0].Holding, s.Fighters[1].HeldBy));
    }

    [Fact]
    public void WhoCanBeGrabbed()
    {
        MatchRules rules = Rules();
        var s = Try(rules, st =>
        {
            st.Fighters[1].Action = FighterAction.Stunned;
            st.Fighters[1].HitstunFrames = 100;
            st.Fighters[1].StunWeapon = (int)WeaponId.Anvil;
        });
        Assert.Equal((2, FighterAction.Held, 0, 0), (s.Fighters[0].Holding, s.Fighters[1].Action, s.Fighters[1].StunWeapon, s.Fighters[1].HitstunFrames));
        s = Try(rules, st =>
        {
            st.Fighters[1].RootFrames = 100;
            st.Fighters[1].StunWeapon = (int)WeaponId.Net;
        });
        Assert.Equal((2, 0, 0), (s.Fighters[0].Holding, s.Fighters[1].RootFrames, s.Fighters[1].StunWeapon));
        s = Try(rules, st =>
        {
            st.Fighters[1].DotFrames = 100;
            st.Fighters[1].DotBy = 1;
            st.Fighters[1].DotWeapon = (int)WeaponId.BlowDarts;
            st.Fighters[1].SlowFrames = 100;
            st.Fighters[1].MarkFrames = 100;
            st.Fighters[1].BucketFrames = 100;
        });
        ref Fighter v = ref s.Fighters[1];
        Assert.Equal(2, s.Fighters[0].Holding);
        Assert.True(v.DotFrames > 0 && v.SlowFrames > 0 && v.MarkFrames > 0 && v.BucketFrames > 0);
        s = Try(rules, st =>
        {
            st.Fighters[1].StuckFrames = 100;
            st.Fighters[1].StuckWeapon = (int)WeaponId.GlueGun;
            st.Fighters[1].StuckTo = 1;
        });
        Assert.Equal((2, 0, 0), (s.Fighters[0].Holding, s.Fighters[1].StuckTo, s.Fighters[1].StuckWeapon));
        Assert.Equal(2, Try(rules, st =>
        {
            st.Fighters[1].Position.Y = Cm(150);
            st.Fighters[1].Grounded = false;
        }).Fighters[0].Holding);
        s = Try(rules, st =>
        {
            st.Fighters[1].Action = FighterAction.Attack;
            st.Fighters[1].Move = MoveId.NeutralHeavy;
            st.Fighters[1].Facing = 1;
        });
        Assert.Equal((2, FighterAction.Held, MoveId.None), (s.Fighters[0].Holding, s.Fighters[1].Action, s.Fighters[1].Move));
    }

    [Fact]
    public void AGrabBeatsAGuard()
    {
        MatchRules rules = Rules(weapons: true);
        var s = Standing(rules, 0, 100);
        s.Fighters[1].Weapon = WeaponId.Parat;
        s.Fighters[1].WeaponSupply = 5;
        Step(s, rules, Throw, Buttons.Light);
        bool guarded = false;
        for (int i = 0; i < 12 && s.Fighters[0].Holding == 0; i++)
        {
            if (i == 8) guarded = Simulation.Guarding(in s.Fighters[1]);
            Step(s, rules, Buttons.None, Buttons.Light);
        }
        Assert.True(guarded);
        Assert.Equal((2, FighterAction.Held), (s.Fighters[0].Holding, s.Fighters[1].Action));
        Assert.Equal((WeaponId.Parat, 5), (s.Fighters[1].Weapon, s.Fighters[1].WeaponSupply));
    }

    [Fact]
    public void OfTwoStrongmenTheLowerIndexWins()
    {
        MatchRules rules = Rules(Veer, new[] { Dewashish });
        var s = Standing(rules, 0, 100);
        Step(s, rules, Throw, Throw);
        Wait(s, rules, 10);
        Assert.Equal((2, 1, 0), (s.Fighters[0].Holding, s.Fighters[1].HeldBy, s.Fighters[1].Holding));
        Assert.Equal((FighterAction.Held, 0, 180), (s.Fighters[1].Action, s.Fighters[1].GrabPhase, s.Fighters[1].PowerCooldown));
    }

    // ---- The lift, the carry and the grip ----

    [Fact]
    public void TheLiftMovesTheHeldFighterOverheadIn20Frames()
    {
        MatchRules rules = Rules();
        var s = Standing(rules, 0, 100);
        s.Fighters[1].Josh = 30;
        Grab(s, rules);
        Assert.Equal((Fix.FromRatio(3, 2), Fix.Zero, false, 120),
            (s.Fighters[1].Position.X, s.Fighters[1].Position.Y, s.Fighters[1].Grounded, s.Fighters[1].GripFrames));
        Wait(s, rules, 4);
        Assert.Equal((0, Fix.FromRatio(3, 2), 120), (s.Fighters[0].ActionFrame, s.Fighters[1].Position.X, s.Fighters[1].GripFrames));
        Wait(s, rules, 10);
        Assert.Equal((10, Fix.FromRatio(3, 2) * 10 / 20, Fix.FromRatio(13, 5) * 10 / 20),
            (s.Fighters[0].ActionFrame, s.Fighters[1].Position.X, s.Fighters[1].Position.Y));
        Assert.Equal(110, s.Fighters[1].GripFrames);
        Wait(s, rules, 10);
        Assert.Equal((GrabPhase.Carry, 0, Fix.Zero, Fix.FromRatio(13, 5)),
            (s.Fighters[0].GrabPhase, s.Fighters[0].ActionFrame, s.Fighters[1].Position.X, s.Fighters[1].Position.Y));
        Assert.Equal((FixVec2.Zero, FighterAction.Held, 100), (s.Fighters[1].Velocity, s.Fighters[1].Action, s.Fighters[1].GripFrames));
        Assert.Equal((1, rules.KoCreditFrames), (s.Fighters[1].LastHitBy, s.Fighters[1].LastHitTimer));
    }

    [Fact]
    public void TheCarryWalksAt60PercentAndCannotJumpDodgeOrPickUp()
    {
        MatchRules rules = Rules(weapons: true);
        var s = Carried(rules);
        Fix speed = rules.Tuning.RunSpeed * 60 / 100;
        Wait(s, rules, 1);
        for (int i = 0; i < 10; i++) Step(s, rules, Buttons.Right | Buttons.Jump);
        Assert.Equal((speed, true, FighterAction.Grab, 1), (s.Fighters[0].Velocity.X, s.Fighters[0].Grounded, s.Fighters[0].Action, s.Fighters[0].Facing));
        Assert.Equal(s.Fighters[0].Position.X, s.Fighters[1].Position.X);
        Step(s, rules, Buttons.Right | Buttons.Dodge);
        Assert.Equal((FighterAction.Grab, 0), (s.Fighters[0].Action, s.Fighters[0].DodgeCooldown));
        Step(s, rules, Buttons.Left);
        Assert.Equal(-1, s.Fighters[0].Facing);
        Wait(s, rules, 10);
        Assert.Equal(Fix.Zero, s.Fighters[0].Velocity.X);
        s.Fighters[0].SlowFrames = 50;
        for (int i = 0; i < 12; i++) Step(s, rules, Buttons.Right);
        Assert.Equal(speed / 2, s.Fighters[0].Velocity.X);
        s.Fighters[0].SlowFrames = 0;
        s.Fighters[0].RootFrames = 50;
        for (int i = 0; i < 12; i++) Step(s, rules, Buttons.Right);
        Assert.Equal(Fix.Zero, s.Fighters[0].Velocity.X);
        s.Fighters[0].RootFrames = 0;
        for (int k = 0; k < 2; k++)
        {
            s.Props[k] = new Prop
            {
                Kind = PropKind.Item, Weapon = WeaponId.Belan, Supply = 5, Owner = -1, Grounded = k == 0,
                Position = new FixVec2(s.Fighters[0].Position.X, k == 0 ? Fix.Zero : s.Fighters[1].Position.Y),
            };
        }
        Step(s, rules);
        Assert.Equal((WeaponId.None, WeaponId.None), (s.Fighters[0].Weapon, s.Fighters[1].Weapon));
    }

    [Fact]
    public void MashingCountsOnlyInTheCarry()
    {
        MatchRules rules = Rules();
        var s = Standing(rules, 0, 100);
        Grab(s, rules);
        Wait(s, rules, 4);
        for (int i = 0; i < 19; i++) Step(s, rules, Buttons.None, i % 2 == 0 ? Buttons.Light : Buttons.Heavy);
        Assert.Equal((GrabPhase.Lift, 19, 71), (s.Fighters[0].GrabPhase, s.Fighters[0].ActionFrame, s.Fighters[1].GripFrames));
        Step(s, rules);
        Assert.Equal((GrabPhase.Carry, 70), (s.Fighters[0].GrabPhase, s.Fighters[1].GripFrames));
        Step(s, rules, Buttons.None, Buttons.Light);
        Assert.Equal(70 - 1 - 12, s.Fighters[1].GripFrames);
        Step(s, rules, Buttons.None, Buttons.Light);
        Assert.Equal(70 - 2 - 12, s.Fighters[1].GripFrames); // a held button is no press
        Step(s, rules, Buttons.None, Buttons.Light | Buttons.Heavy | Buttons.Jump);
        Assert.Equal(70 - 3 - 24, s.Fighters[1].GripFrames); // several buttons count once
        Step(s, rules, Buttons.None, Buttons.Dodge);
        Assert.Equal(70 - 4 - 24, s.Fighters[1].GripFrames);
        Step(s, rules, Throw);
        int left = s.Fighters[1].GripFrames;
        Step(s, rules, Buttons.None, Buttons.Light);
        Step(s, rules, Buttons.None, Buttons.Heavy);
        Assert.Equal((GrabPhase.Throw, left), (s.Fighters[0].GrabPhase, s.Fighters[1].GripFrames));
    }

    [Theory]
    [InlineData(0)]
    [InlineData(60)]
    [InlineData(99)]
    public void ALimpFighterIsCarried70FramesPlusTheirJosh(int josh)
    {
        MatchRules rules = Rules();
        var s = Standing(rules, 0, 100);
        s.Fighters[1].Josh = josh;
        Grab(s, rules);
        ToCarry(s, rules);
        int frames = 0;
        while (s.Fighters[0].Holding != 0 && frames < 400)
        {
            Step(s, rules);
            frames++;
        }
        Assert.Equal(70 + josh, frames);
    }

    [Fact]
    public void BreakingFreeHopsTheHeldFighterAndStunsTheThrower()
    {
        MatchRules rules = Rules();
        var s = Carried(rules);
        int frames = 0;
        while (s.Fighters[0].Holding != 0 && frames < 100)
        {
            Step(s, rules, Buttons.None, frames % 2 == 0 ? Buttons.Light : Buttons.None);
            frames++;
        }
        ref Fighter f = ref s.Fighters[0];
        ref Fighter v = ref s.Fighters[1];
        Assert.Equal(10, frames);
        Assert.Equal((FighterAction.Idle, new FixVec2(Fix.Zero, Fix.FromRatio(3, 20)), false), (v.Action, v.Velocity, v.Grounded));
        Assert.Equal((0, 0, 90, rules.Tuning.AirJumps), (v.HeldBy, v.GripFrames, v.GrabImmune, v.AirJumpsLeft));
        Assert.Equal((FighterAction.Stunned, 24, 0, 0, 180), (f.Action, f.HitstunFrames, f.StunWeapon, f.GrabPhase, f.PowerCooldown));
        Wait(s, rules, 24);
        Assert.Equal(FighterAction.Idle, s.Fighters[0].Action);
    }

    [Theory]
    [InlineData(Veer)]
    [InlineData(Dewashish)]
    public void AThrowPressedInTheLiftAlwaysComesOutAgainstAMasher(int power)
    {
        MatchRules rules = Rules(power);
        var s = Standing(rules, 0, 100);
        Grab(s, rules);
        Buttons[] mash = { Buttons.Light, Buttons.Heavy, Buttons.Jump };
        bool pressed = false, released = false;
        for (int i = 0; i < 60 && !released; i++)
        {
            bool now = !pressed && s.Fighters[0].GrabPhase == GrabPhase.Lift && s.Fighters[0].ActionFrame == 5;
            pressed |= now;
            Step(s, rules, now ? Throw : Buttons.None, mash[i % 3]);
            released = s.Fighters[1].ThrownBy == 1;
            Assert.NotEqual(GrabPhase.Carry, s.Fighters[0].GrabPhase); // no carry frame to mash in
        }
        Assert.True(released);
        Assert.Equal((FighterAction.Grab, GrabPhase.Throw, 12), (s.Fighters[0].Action, s.Fighters[0].GrabPhase, s.Fighters[0].ActionFrame));
    }

    // ---- The throw ----

    [Theory]
    [InlineData(Veer, 8)]
    [InlineData(Dewashish, 12)]
    public void TheThrowReleasesOnFrame12WithItsOwnLaunch(int power, int damage)
    {
        MatchRules rules = Rules(power);
        var s = Standing(rules, 0, 100);
        s.Fighters[1].Josh = 30;
        Grab(s, rules);
        ToCarry(s, rules);
        Step(s, rules, Throw);
        Wait(s, rules, 11);
        Assert.Equal((11, FighterAction.Held, Fix.FromRatio(13, 5), 30),
            (s.Fighters[0].ActionFrame, s.Fighters[1].Action, s.Fighters[1].Position.Y, s.Fighters[1].Josh));
        Step(s, rules);
        ref Fighter f = ref s.Fighters[0];
        ref Fighter v = ref s.Fighters[1];
        int josh = 30 + damage;
        Fix kb = Powers.ThrowBase[power] + Powers.ThrowGrowth[power] * josh;
        Assert.Equal(new FixVec2(f.Position.X + Powers.ReleaseAhead[power], Powers.ReleaseUp[power]), v.Position);
        Assert.Equal((josh, 1, 0), (v.Josh, v.HitCount, v.HitStop));
        Assert.Equal(new FixVec2(kb * Powers.ThrowX[power], kb * Powers.ThrowY[power]), v.Velocity);
        int stun = Powers.ThrowStun[power] + josh / Powers.ThrowStunDiv[power];
        Assert.Equal((FighterAction.Hitstun, stun, 1, false), (v.Action, v.HitstunFrames, v.ThrownBy, v.Grounded));
        Assert.Equal((0, 0, 90, 0), (v.HeldBy, v.GripFrames, v.GrabImmune, f.Holding));
        Assert.Equal((1, WeaponId.None), (v.LastHitBy, v.LastHitWeapon));
        Assert.Equal(damage, Simulation.DamageDealt(s, 0));
        Assert.Equal((FighterAction.Grab, GrabPhase.Throw, 0), (f.Action, f.GrabPhase, f.PowerCooldown));
        var probe = s.Clone();
        int tumbling = 0;
        while (probe.Fighters[1].ThrownBy != 0 && tumbling < 200)
        {
            Step(probe, rules);
            tumbling++;
        }
        Assert.Equal(stun, tumbling); // thrown_by clears when the hitstun ends
        Wait(s, rules, 21);
        Assert.Equal((FighterAction.Grab, 33), (s.Fighters[0].Action, s.Fighters[0].ActionFrame));
        Step(s, rules);
        Assert.Equal((FighterAction.Idle, 0, 180), (s.Fighters[0].Action, s.Fighters[0].GrabPhase, s.Fighters[0].PowerCooldown));
    }

    /// <summary>The table in the spec (1.6) is the code's.</summary>
    [Fact]
    public void TheThrowNumbersAreTheSpecs()
    {
        Assert.Equal(new[] { 0, 8, 12 }, Powers.ThrowDamage);
        Assert.Equal(new[] { Fix.Zero, Fix.FromRatio(7, 100), Fix.FromRatio(3, 25) }, Powers.ThrowBase);
        Assert.Equal(new[] { Fix.Zero, Fix.FromRatio(52, 10000), Fix.FromRatio(55, 10000) }, Powers.ThrowGrowth);
        Assert.Equal(new[] { Fix.Zero, Fix.FromRatio(9659, 10000), Fix.FromRatio(4226, 10000) }, Powers.ThrowX);
        Assert.Equal(new[] { Fix.Zero, Fix.FromRatio(2588, 10000), Fix.FromRatio(9063, 10000) }, Powers.ThrowY);
        Assert.Equal(new[] { 0, 8, 16 }, Powers.ThrowStun);
        Assert.Equal(new[] { 1, 3, 2 }, Powers.ThrowStunDiv);
        Assert.Equal(new[] { Fix.Zero, Fix.FromRatio(11, 4), Fix.FromInt(2) }, Powers.ReleaseAhead);
        Assert.Equal(new[] { Fix.Zero, Fix.FromRatio(4, 5), Fix.FromRatio(7, 2) }, Powers.ReleaseUp);
        Assert.Equal((36, 10, 12, 20, 34, 12, 180), (Powers.ReachFrames, Powers.GrabFrom, Powers.GrabUntil, Powers.LiftFrames, Powers.ThrowFrames,
            Powers.ReleaseFrame, Powers.CooldownFrames));
        Assert.Equal((4, 90, 12, 24, 90, 60), (Powers.ConnectHitStop, Powers.GripFrames, Powers.MashFrames, Powers.BreakStunFrames,
            Powers.GrabImmuneFrames, Powers.CarryPercent));
        Assert.Equal(16, Simulation.SimVersion);
    }

    [Fact]
    public void ADirectionHeldOnTheThrowPressTurnsTheThrowerFirst()
    {
        MatchRules rules = Rules();
        var s = Carried(rules);
        DoThrow(s, rules, Buttons.Left);
        Assert.Equal(-1, s.Fighters[0].Facing);
        Assert.True(s.Fighters[1].Velocity.X < Fix.Zero && s.Fighters[1].Position.X < s.Fighters[0].Position.X);
        foreach (Buttons button in new[] { Buttons.Light, Buttons.Heavy })
        {
            s = Carried(rules);
            Step(s, rules, button);
            Assert.Equal(GrabPhase.Throw, s.Fighters[0].GrabPhase);
        }
    }

    [Fact]
    public void TheReleasePointIsClampedToThePlatformAndTheBlastZone()
    {
        MatchRules rules = Rules(stage: Arena);
        var s = Standing(rules, 1500, 1590);
        GrabAndThrow(s, rules);
        Assert.Equal(Fix.FromInt(16), s.Fighters[1].Position.X);
        Assert.Equal(FighterAction.Hitstun, s.Fighters[1].Action);

        var tight = new StageDefinition
        {
            Id = "test-tight",
            Platforms = new[] { new FixRect(Fix.FromInt(-16), Fix.FromInt(-2), Fix.FromInt(16), Fix.Zero) },
            SpawnPoints = new[] { FixVec2.Zero, FixVec2.Zero },
            BlastZone = new FixRect(Fix.FromRatio(-81, 5), Fix.FromInt(-10), Fix.FromRatio(81, 5), Fix.FromInt(3)),
        };
        rules = Rules(stage: tight);
        s = Standing(rules, 1500, 1590);
        Grab(s, rules);
        Assert.Equal(Fix.FromRatio(81, 5) - Fix.Half, s.Fighters[1].Position.X);
        ToCarry(s, rules);
        Assert.Equal(Fix.FromInt(3) - Fix.Half, s.Fighters[1].Position.Y);
        DoThrow(s, rules);
        Assert.Equal(Fix.FromRatio(81, 5) - Fix.Half, s.Fighters[1].Position.X);
        Assert.Equal(FighterAction.Hitstun, s.Fighters[1].Action);
    }

    [Fact]
    public void AWallInTheWayReleasesStraightAbove()
    {
        MatchRules rules = Rules(weapons: true);
        var wall = new Prop
        {
            Kind = PropKind.Shot, Shot = ShotKind.Wall, Weapon = WeaponId.Matka, Owner = 1, OwnerClear = true,
            Position = new FixVec2(Cm(150), Fix.Zero), Grounded = true, Timer = 1000,
        };
        var s = Carried(rules);
        s.Props[^1] = wall;
        DoThrow(s, rules);
        Assert.Equal(new FixVec2(s.Fighters[0].Position.X, Fix.FromRatio(4, 5)), s.Fighters[1].Position);
        Assert.True(s.Fighters[1].Velocity.X > Fix.Zero);
        s = Standing(rules, 0, 100);
        wall.Position.X = Cm(50);
        s.Props[^1] = wall;
        Grab(s, rules);
        Assert.Equal(0, s.Fighters[0].Holding); // nobody is grabbed through a wall
    }

    [Fact]
    public void RageScalesTheThrowsDamageNotItsLaunch()
    {
        var rules = new MatchRules { Stage = TestStages.Wide, Guts = false, Powers = new[] { Veer }, RagePercent = 50, RageJosh = 100 };
        var s = Standing(rules, 0, 100);
        s.Fighters[0].Josh = 100;
        GrabAndThrow(s, rules);
        Assert.Equal(12, s.Fighters[1].Josh);
        Fix kb = Powers.ThrowBase[Veer] + Powers.ThrowGrowth[Veer] * 12;
        Assert.Equal(kb * Powers.ThrowX[Veer], s.Fighters[1].Velocity.X);
    }

    private static MatchRules HealthRules() => new MatchRules { Stage = TestStages.Wide, Powers = new[] { Veer } }.WithHealth() is { } r
        ? new MatchRules
        {
            Stage = r.Stage, Guts = false, Powers = r.Powers, Health = r.Health, Stocks = r.Stocks, RagePercent = r.RagePercent,
            RageJosh = r.RageJosh, GutsJosh = r.GutsJosh, GutsDelayFrames = r.GutsDelayFrames, RespawnShield = r.RespawnShield,
        }
        : throw new InvalidOperationException();

    [Fact]
    public void AThrowAt8HealthKnocksOutInTheHandsWithCredit()
    {
        MatchRules rules = HealthRules();
        var s = Standing(rules, 0, 100);
        s.Fighters[1].Josh = 92;
        GrabAndThrow(s, rules);
        Assert.Equal((FighterAction.Respawning, 1, 1), (s.Fighters[1].Action, s.Fighters[1].Falls, s.Fighters[0].Kos));
        Assert.Equal(1, Simulation.WeaponStat(s, 0, WeaponId.None, 1));
        Assert.Equal((0, 0, 0), (s.Fighters[1].ThrownBy, s.Fighters[1].HeldBy, s.Fighters[1].GrabImmune));
        Assert.Equal((FighterAction.Grab, 0), (s.Fighters[0].Action, s.Fighters[0].Holding));
    }

    [Fact]
    public void AThrowOffTheEdgeIsTheThrowersKo()
    {
        MatchRules rules = Rules(stage: Arena);
        var s = Standing(rules, 1400, 1490);
        s.Fighters[1].Josh = 80;
        GrabAndThrow(s, rules);
        for (int i = 0; i < 300 && s.Fighters[1].IsActive; i++) Step(s, rules);
        Assert.Equal((false, 1, 1), (s.Fighters[1].IsActive, s.Fighters[1].Falls, s.Fighters[0].Kos));
    }

    [Fact]
    public void AThrownFighterCannotBeGrabbedAgainFor90Frames()
    {
        MatchRules rules = Rules(Dewashish);
        var s = Standing(rules, 0, 100);
        GrabAndThrow(s, rules);
        Assert.Equal(90, s.Fighters[1].GrabImmune);
        Wait(s, rules, 30);
        Assert.Equal(60, s.Fighters[1].GrabImmune);
        Wait(s, rules, 60);
        Assert.Equal(0, s.Fighters[1].GrabImmune);
    }

    // ---- When it goes wrong ----

    [Fact]
    public void AHitOnTheThrowerDropsTheHeldFighter()
    {
        MatchRules rules = Rules(Veer, new[] { 0, 0 });
        var s = Carried(rules, 0, 100, 5000);
        s.Fighters[2].Position.X = Cm(100);
        Step(s, rules, Buttons.None, Buttons.None, Buttons.Light);
        Wait(s, rules, 4);
        ref Fighter f = ref s.Fighters[0];
        ref Fighter v = ref s.Fighters[1];
        Assert.Equal((FighterAction.Hitstun, 6, 0, 0, 180), (f.Action, f.Josh, f.Holding, f.GrabPhase, f.PowerCooldown));
        Assert.Equal((FighterAction.Idle, 0, 90, false), (v.Action, v.HeldBy, v.GrabImmune, v.Grounded));
        Assert.True(f.Velocity.X != Fix.Zero); // the thrower takes the jab's knockback
        Assert.Equal(FixVec2.Zero, v.Velocity); // the held fighter takes none of it: they drop where they were
        Assert.Equal(rules.Tuning.AirJumps, v.AirJumpsLeft);
    }

    /// <summary>
    /// The held fighter's teammate hits a badly hurt thrower with a side heavy, near the floor's end.
    /// The knockback is the thrower's alone: the rescued fighter just drops, whatever the thrower's damage.
    /// </summary>
    [Fact]
    public void ARescueDoesNotLaunchTheRescued()
    {
        MatchRules rules = Rules(Veer, new[] { 0, 0 }, stage: Arena, teams: new[] { 1, 2, 2 });
        var s = Carried(rules, 1300, 1400, -1000);
        s.Fighters[0].Josh = 95;
        s.Fighters[2].Position.X = Cm(1190);
        s.Fighters[2].Facing = 1;
        Step(s, rules, Buttons.None, Buttons.None, Buttons.Heavy | Buttons.Right);
        for (int i = 0; i < 40 && s.Fighters[0].Holding != 0; i++) Step(s, rules);
        ref Fighter f = ref s.Fighters[0];
        ref Fighter v = ref s.Fighters[1];
        Assert.Equal((FighterAction.Hitstun, 0), (f.Action, f.Holding));
        Assert.True(f.Velocity.X > Fix.FromRatio(3, 10)); // hard: they were at 95
        Assert.Equal((FighterAction.Idle, 0, FixVec2.Zero, 0), (v.Action, v.HeldBy, v.Velocity, v.Josh));
        Wait(s, rules, 120);
        Assert.Equal((true, 0, true), (s.Fighters[1].IsActive, s.Fighters[1].Falls, s.Fighters[1].Grounded));
    }

    [Fact]
    public void AHitOnTheHeldFighterKnocksThemOutOfTheHands()
    {
        MatchRules rules = Rules(Veer, new[] { 0, 0 }, teams: new[] { 1, 2, 1 }); // the thrower's own teammate can
        var s = Standing(rules, 0, 100, 240);
        Grab(s, rules);
        Step(s, rules, Buttons.None, Buttons.None, Buttons.Light);
        Wait(s, rules, 4);
        Assert.Equal((FighterAction.Hitstun, 6, 3), (s.Fighters[1].Action, s.Fighters[1].Josh, s.Fighters[1].LastHitBy));
        Assert.True(s.Fighters[1].Velocity.X < Fix.Zero);
        Wait(s, rules, 10);
        ref Fighter f = ref s.Fighters[0];
        Assert.Equal((FighterAction.Idle, 0, 0, true), (f.Action, f.Holding, f.GrabPhase, f.PowerCooldown > 0));
        Assert.Equal((0, 0, true), (s.Fighters[1].HeldBy, s.Fighters[1].GripFrames, s.Fighters[1].GrabImmune > 0));
    }

    [Fact]
    public void AStunWeaponOnAHeldFighterIsAnOrdinaryHit()
    {
        MatchRules rules = Rules(Veer, new[] { 0, 0 }, weapons: true);
        var s = Standing(rules, 0, 100, 240);
        s.Fighters[2].Weapon = WeaponId.Taser;
        s.Fighters[2].WeaponSupply = 5;
        Grab(s, rules);
        Step(s, rules, Buttons.None, Buttons.None, Buttons.Light);
        Wait(s, rules, Weapons.Get(WeaponId.Taser).Startup);
        ref Fighter v = ref s.Fighters[1];
        Assert.Equal((FighterAction.Hitstun, 0, 0), (v.Action, v.StunWeapon, v.RootFrames));
        Assert.True(v.Josh > 0 && v.Velocity.X < Fix.Zero);
    }

    [Fact]
    public void AnArmoredHeldFighterStaysInTheHandsAndIsStillThrown()
    {
        MatchRules rules = Rules(Veer, new[] { 0, 0 });
        var s = Standing(rules, 0, 100, 240);
        Grab(s, rules);
        s.Fighters[1].ArmorFrames = 200;
        Step(s, rules, Buttons.None, Buttons.None, Buttons.Light);
        Wait(s, rules, 4);
        Assert.Equal((FighterAction.Held, 6, 1, 2), (s.Fighters[1].Action, s.Fighters[1].Josh, s.Fighters[1].HeldBy, s.Fighters[0].Holding));
        ToCarry(s, rules);
        DoThrow(s, rules);
        ref Fighter v = ref s.Fighters[1];
        Fix kb = Powers.ThrowBase[Veer] + Powers.ThrowGrowth[Veer] * 14;
        Assert.Equal((14, new FixVec2(kb * Powers.ThrowX[Veer], kb * Powers.ThrowY[Veer])), (v.Josh, v.Velocity));
        Assert.Equal((FighterAction.Idle, 0, 0, 0), (v.Action, v.HitstunFrames, v.ThrownBy, v.HeldBy));
    }

    [Fact]
    public void LeavingTheGroundDropsTheHeldFighter()
    {
        MatchRules rules = Rules(stage: Arena);
        var s = Standing(rules, 1580, 1500);
        s.Fighters[0].Facing = -1;
        s.Fighters[1].Facing = 1;
        Grab(s, rules);
        ToCarry(s, rules);
        for (int i = 0; i < 60 && s.Fighters[0].Holding != 0; i++) Step(s, rules, Buttons.Right);
        ref Fighter f = ref s.Fighters[0];
        ref Fighter v = ref s.Fighters[1];
        Assert.True(f.Position.X > Fix.FromInt(16) && !f.Grounded);
        Assert.Equal((FighterAction.Idle, 0, 180), (f.Action, f.Holding, f.PowerCooldown));
        Assert.Equal((FighterAction.Idle, 0, 90), (v.Action, v.HeldBy, v.GrabImmune));
        Assert.Equal(f.Velocity.X, v.Velocity.X);
    }

    [Fact]
    public void AStunnedThrowerDropsAndARootedOneStillThrows()
    {
        MatchRules rules = Rules();
        var s = Carried(rules);
        s.Fighters[0].Action = FighterAction.Stunned;
        s.Fighters[0].HitstunFrames = 30;
        Step(s, rules);
        Assert.Equal((FighterAction.Idle, 0, 0, 180), (s.Fighters[1].Action, s.Fighters[0].Holding, s.Fighters[0].GrabPhase, s.Fighters[0].PowerCooldown));
        s = Carried(rules);
        s.Fighters[0].RootFrames = 100;
        s.Fighters[0].SlowFrames = 100;
        s.Fighters[0].DotFrames = 100;
        s.Fighters[0].DotWeapon = (int)WeaponId.BlowDarts;
        s.Fighters[0].MarkFrames = 100;
        Wait(s, rules, 5);
        Assert.Equal((FighterAction.Grab, 2), (s.Fighters[0].Action, s.Fighters[0].Holding));
        DoThrow(s, rules);
        Assert.Equal(1, s.Fighters[1].ThrownBy);
    }

    [Fact]
    public void PoisonOnEitherBreaksNothing()
    {
        MatchRules rules = Rules();
        var s = Carried(rules, 0, 100, 5000);
        for (int i = 0; i < 2; i++)
        {
            s.Fighters[i].DotFrames = 60;
            s.Fighters[i].DotBy = 3;
            s.Fighters[i].DotWeapon = (int)WeaponId.BlowDarts;
        }
        Wait(s, rules, 40);
        Assert.True(s.Fighters[0].Josh > 0 && s.Fighters[1].Josh > 0);
        Assert.Equal((FighterAction.Grab, 2, FighterAction.Held), (s.Fighters[0].Action, s.Fighters[0].Holding, s.Fighters[1].Action));
        Assert.Equal(1, s.Fighters[1].LastHitBy);
    }

    [Fact]
    public void TheHeldFighterKeepsTheirWeaponAndCannotUseIt()
    {
        MatchRules rules = Rules(weapons: true);
        var s = Standing(rules, 0, 100);
        s.Fighters[1].Weapon = WeaponId.Belan;
        s.Fighters[1].WeaponSupply = 5;
        Grab(s, rules);
        Wait(s, rules, 10);
        Step(s, rules, Buttons.None, Buttons.Light);
        Step(s, rules, Buttons.None, Throw);
        Step(s, rules, Buttons.None, Buttons.Dodge | Buttons.Jump);
        ref Fighter v = ref s.Fighters[1];
        Assert.Equal((FighterAction.Held, WeaponId.Belan, 5, 0), (v.Action, v.Weapon, v.WeaponSupply, v.DodgeCooldown));
    }

    private static void BoomerangBack(GameState s, int owner) => s.Props[0] = new Prop
    {
        Kind = PropKind.Shot, Shot = ShotKind.Boomerang, Weapon = WeaponId.Boomerang, Supply = 3, Owner = owner, OwnerClear = true,
        Timer = 1, // on its way back
        Position = new FixVec2(s.Fighters[owner].Position.X, s.Fighters[owner].Position.Y + Fix.FromRatio(4, 5)),
    };

    [Fact]
    public void ABoomerangDoesNotComeBackIntoAGrabbingOrHeldHand()
    {
        MatchRules rules = Rules(Veer, new[] { 0 }, weapons: true);
        // The setup is a real catch: an idle thrower takes it back.
        var s = Standing(rules, 0, 100);
        BoomerangBack(s, 0);
        Step(s, rules);
        Assert.Equal(WeaponId.Boomerang, s.Fighters[0].Weapon);
        // In the reach and the carry it flies past the strongman.
        s = Standing(rules, 0, 100);
        Step(s, rules, Throw);
        BoomerangBack(s, 0);
        Step(s, rules);
        Assert.Equal((FighterAction.Grab, WeaponId.None), (s.Fighters[0].Action, s.Fighters[0].Weapon));
        s = Carried(rules);
        BoomerangBack(s, 0);
        Step(s, rules);
        Assert.Equal((2, WeaponId.None), (s.Fighters[0].Holding, s.Fighters[0].Weapon));
        // And past its thrower while they are held.
        s = Carried(rules);
        BoomerangBack(s, 1);
        Step(s, rules);
        Assert.Equal((FighterAction.Held, WeaponId.None), (s.Fighters[1].Action, s.Fighters[1].Weapon));
    }

    [Fact]
    public void ANumberThatIsNoPowerIsNone()
    {
        var odd = new MatchRules { Stage = TestStages.Wide, Powers = new[] { 3, -1, 200, Dewashish } };
        Assert.Equal((Power.None, Power.None, Power.None, Dewashish, Power.None),
            (odd.PowerOf(0), odd.PowerOf(1), odd.PowerOf(2), odd.PowerOf(3), odd.PowerOf(4)));
    }

    [Fact]
    public void AKoOfEitherEndsTheGrab()
    {
        MatchRules rules = Rules(stage: Arena);
        var s = Carried(rules);
        s.Fighters[0].Position.Y = Fix.FromInt(-30);
        Step(s, rules);
        Assert.Equal((FighterAction.Respawning, 0, 0, 0), (s.Fighters[0].Action, s.Fighters[0].Holding, s.Fighters[0].GrabPhase, s.Fighters[0].PowerCooldown));
        Step(s, rules);
        ref Fighter v = ref s.Fighters[1];
        Assert.Equal((FighterAction.Idle, 0, 0, 89, Fix.Zero, true), (v.Action, v.HeldBy, v.GripFrames, v.GrabImmune, v.Velocity.X, v.Velocity.Y < Fix.Zero));

        rules = HealthRules();
        s = Carried(rules, 0, 100, 5000);
        s.Fighters[1].Josh = 99;
        s.Fighters[1].DotFrames = 200;
        s.Fighters[1].DotBy = 3;
        s.Fighters[1].DotWeapon = (int)WeaponId.BlowDarts;
        for (int i = 0; i < 120 && s.Fighters[1].IsActive; i++) Step(s, rules);
        Assert.Equal((FighterAction.Respawning, 0, 1), (s.Fighters[1].Action, s.Fighters[1].HeldBy, s.Fighters[0].Kos));
        Step(s, rules);
        Assert.Equal((FighterAction.Idle, 0, 180), (s.Fighters[0].Action, s.Fighters[0].Holding, s.Fighters[0].PowerCooldown));
    }

    private static MatchRules HazardRules(HazardKind kind) => new()
    {
        Stage = new StageDefinition
        {
            Id = "test-hazard",
            Platforms = TestStages.Wide.Platforms,
            SpawnPoints = TestStages.Wide.SpawnPoints,
            BlastZone = TestStages.Wide.BlastZone,
            Hazards = new[] { new Hazard(kind, new FixRect(Fix.FromInt(-3), Fix.Zero, Fix.FromInt(3), Fix.FromInt(6)), 1) },
        },
        Guts = false, Hazards = true, Powers = new[] { Veer },
    };

    [Fact]
    public void HazardsAndACarriedPair()
    {
        MatchRules rules = HazardRules(HazardKind.Push);
        var s = Carried(rules);
        s.Frame = Hazards.ActiveAt;
        Fix at = s.Fighters[0].Position.X;
        Wait(s, rules, 10);
        Assert.Equal(at + Hazards.PushSpeed * 10, s.Fighters[0].Position.X);
        // The held fighter is not pushed: they follow the thrower (placed before this frame's push).
        Assert.Equal((s.Fighters[0].Position.X - Hazards.PushSpeed, FighterAction.Held), (s.Fighters[1].Position.X, s.Fighters[1].Action));

        rules = HazardRules(HazardKind.Launch);
        s = Carried(rules);
        s.Frame = Hazards.ActiveAt;
        Wait(s, rules, 2);
        Assert.Equal((false, FighterAction.Idle, 0, true), (s.Fighters[0].Grounded, s.Fighters[0].Action, s.Fighters[0].Holding, s.Fighters[0].PowerCooldown > 0));
        Assert.Equal((FighterAction.Idle, 0), (s.Fighters[1].Action, s.Fighters[1].HeldBy));

        rules = HazardRules(HazardKind.Hit);
        s = Carried(rules);
        s.Frame = Hazards.ActiveAt;
        Wait(s, rules, 2);
        Assert.Equal((FighterAction.Hitstun, FighterAction.Hitstun), (s.Fighters[0].Action, s.Fighters[1].Action));
        Assert.Equal((0, 0), (s.Fighters[0].Holding, s.Fighters[1].HeldBy));
    }

    [Fact]
    public void TheRingHurtsBothAndAHeldRingOutIsTheThrowersKo()
    {
        MatchRules royale = MatchRules.BattleRoyale(Arena, 2, powers: new[] { Veer, 0 });
        var rules = new MatchRules
        {
            Stage = royale.Stage, Guts = false, Stocks = royale.Stocks, RagePercent = royale.RagePercent, Health = royale.Health,
            GutsJosh = royale.GutsJosh, GutsDelayFrames = royale.GutsDelayFrames, RageJosh = royale.RageJosh, Flurry = royale.Flurry,
            Powers = royale.Powers, RingHoldFrames = 0, RingCloseFrames = 1, RingMinHalf = Fix.FromInt(2), RingTickFrames = royale.RingTickFrames,
            RingEndHoldFrames = royale.RingEndHoldFrames, RingEndCloseFrames = royale.RingEndCloseFrames,
        };
        var s = Standing(rules, 1000, 1100);
        s.Frame = 10;
        s.Fighters[1].Josh = 90;
        Grab(s, rules);
        ToCarry(s, rules);
        Assert.True(s.Fighters[0].Josh > 0 && s.Fighters[1].Josh > 90);
        for (int i = 0; i < 200 && s.Fighters[1].IsActive; i++) Step(s, rules);
        Assert.Equal((false, 1), (s.Fighters[1].IsActive, s.Fighters[0].Kos));
    }

    // ---- Fighters, rules and the state ----

    [Fact]
    public void AFightersPowerFollowsItsMovesPiece()
    {
        Assert.Equal((Veer, Dewashish, Power.None, Power.None, Power.None),
            (Powers.ForFighter("veer"), Powers.ForFighter("dewashish"), Powers.ForFighter("shahn"), Powers.ForFighter(""), Powers.ForFighter(null)));
        Assert.Equal(Veer, Powers.ForFighter("mix.shahn.shahn.shahn.veer.Tank"));
        Assert.Equal(Dewashish, Powers.ForFighter("mix.akmal.veer.veer.dewashish."));
        Assert.Equal(Power.None, Powers.ForFighter("mix.veer.veer.veer.shahn.Veer"));
        Assert.Equal(Power.None, Powers.ForFighter("mix.veer"));
    }

    [Fact]
    public void PowersArePartOfTheRulesAndOffByDefault()
    {
        Assert.False(new MatchRules { Stage = TestStages.Wide }.HasPowers());
        Assert.False(MatchRules.Room(Stages.Rooftops, 10).HasPowers());
        Assert.False(MatchRules.BattleRoyale(Stages.Rooftops, 2).HasPowers());
        Assert.Equal(Veer, MatchRules.Room(Stages.Rooftops, 10, powers: new[] { Veer, 0 }).PowerOf(0));
        Assert.Equal(Dewashish, MatchRules.BattleRoyale(Stages.Rooftops, 2, powers: new[] { 0, Dewashish }).PowerOf(1));
        Assert.Equal(Veer, Rules().WithHealth().PowerOf(0)); // WithHealth keeps them
        Assert.False(Rules(Power.None, new[] { 0, 0 }).HasPowers());
    }

    [Fact]
    public void AMatchWithoutPowersNeverRunsTheGrab()
    {
        MatchRules rules = Rules(Power.None);
        var s = Standing(rules, 0, 100);
        for (int i = 0; i < 40; i++) Step(s, rules, i % 2 == 0 ? Throw : Buttons.None);
        Assert.Equal((FighterAction.Idle, 0, 0), (s.Fighters[0].Action, s.Fighters[0].GrabPhase, s.Fighters[1].HeldBy));
    }

    // ---- Determinism and rollback ----

    /// <summary>A whole grab scripted by frame: fighter 0 throws, fighter 1 mashes in the carry, fighter 2 fights.</summary>
    private static Buttons[] Script(int frame)
    {
        Buttons a = Buttons.None, b = Buttons.None;
        if (frame == 2) a = Throw;
        else if (frame >= 40 && frame < 60) a = Buttons.Right;
        else if (frame == 62) a = Throw | Buttons.Left;
        if (frame >= 30 && frame < 70 && frame % 12 == 0) b = Buttons.Light;
        if (frame > 80) b = Buttons.Left | (frame % 20 == 0 ? Buttons.Jump : Buttons.None);
        return new[] { a, b, frame % 7 == 0 ? Buttons.Light : Buttons.Right };
    }

    private static readonly MatchRules Scripted = MatchRules.Room(Arena, 10, powers: new[] { Dewashish, 0, Veer });

    private static GameState ScriptedState()
    {
        var s = Standing(Scripted, 0, 100, 600);
        s.PropTimer = 200;
        return s;
    }

    private static List<ulong> RunScript(GameState s, int from, int to)
    {
        var sums = new List<ulong>();
        for (int frame = from; frame < to; frame++)
        {
            Simulation.Advance(s, Scripted, Script(frame));
            sums.Add(s.Checksum());
        }
        return sums;
    }

    [Fact]
    public void TheSameInputsGiveTheSameChecksumsThroughAWholeGrab()
    {
        var first = ScriptedState();
        bool lift = false, mashed = false, thrown = false, landed = false;
        var sums = new List<ulong>();
        for (int frame = 0; frame < 240; frame++)
        {
            Simulation.Advance(first, Scripted, Script(frame));
            sums.Add(first.Checksum());
            ref Fighter f = ref first.Fighters[0];
            ref Fighter v = ref first.Fighters[1];
            lift |= f.GrabPhase == GrabPhase.Lift;
            mashed |= f.GrabPhase == GrabPhase.Carry && v.GripFrames < 60;
            thrown |= v.ThrownBy == 1;
            landed |= thrown && v.Grounded;
        }
        Assert.True(lift && mashed && thrown && landed);
        Assert.Equal(sums, RunScript(ScriptedState(), 0, 240));
    }

    [Fact]
    public void RollbackThroughAGrabReplaysTheSameChecksums()
    {
        var s = ScriptedState();
        var sums = new List<ulong>();
        var saves = new Dictionary<int, GameState>();
        int release = -1;
        for (int frame = 0; frame < 240; frame++)
        {
            // Saved before the reach, in the lift, in mid-carry and on the frame before the release.
            if (frame == 0 || frame == 20 || frame == 50) saves[frame] = s.Clone();
            if (release < 0 && s.Fighters[0].GrabPhase == GrabPhase.Throw && s.Fighters[0].ActionFrame == Powers.ReleaseFrame - 1)
            {
                release = frame;
                saves[frame] = s.Clone();
            }
            Simulation.Advance(s, Scripted, Script(frame));
            sums.Add(s.Checksum());
        }
        Assert.True(release > 50);
        Assert.Equal(0, s.Fighters[1].ThrownBy + s.Fighters[1].HeldBy);
        Assert.Equal(GrabPhase.Lift, saves[20].Fighters[0].GrabPhase);
        Assert.Equal(GrabPhase.Carry, saves[50].Fighters[0].GrabPhase);
        foreach ((int from, GameState saved) in saves)
        {
            var again = saved.Clone();
            Assert.Equal(sums.Skip(from), RunScript(again, from, 240));
            // A prediction that went wrong first: other buttons for a while, then the restore.
            var wrong = saved.Clone();
            for (int i = 0; i < 15; i++)
                Simulation.Advance(wrong, Scripted, new[] { Buttons.Left | Buttons.Light, Buttons.Heavy | Buttons.Jump, Throw });
            wrong.CopyFrom(saved);
            Assert.Equal(sums.Skip(from), RunScript(wrong, from, 240));
        }
    }

    // ---- The CPU ----

    [Fact]
    public void TheCpuGrabsCarriesToTheEdgeAndThrows()
    {
        MatchRules rules = Rules(stage: Arena);
        var s = Standing(rules, 400, 500);
        s.Fighters[1].Josh = 60;
        bool grabbed = false, carried = false;
        Fix thrownAt = Fix.Zero;
        var inputs = new Buttons[2];
        for (int i = 0; i < 1200 && s.Fighters[1].ThrownBy != 1; i++)
        {
            inputs[0] = SparringBot.Think(s, rules, 0, CpuLevel.Hard);
            if (s.Fighters[0].GrabPhase == GrabPhase.Carry && (inputs[0] & Throw) != 0)
            {
                thrownAt = s.Fighters[0].Position.X;
                Assert.True((inputs[0] & Buttons.Right) != 0); // outward, towards the nearer end
            }
            Simulation.Advance(s, rules, inputs);
            grabbed |= s.Fighters[0].Holding != 0;
            carried |= s.Fighters[0].GrabPhase == GrabPhase.Carry && s.Fighters[0].Velocity.X > Fix.Zero;
        }
        Assert.True(grabbed && carried);
        Assert.Equal(1, s.Fighters[1].ThrownBy);
        Assert.True(thrownAt >= Fix.FromInt(16) - SparringBot.CarryThrowWithin[Veer] - Fix.One);
        Assert.True(s.Fighters[0].Position.X <= Fix.FromInt(16) - SparringBot.CarryStop);
    }

    [Fact]
    public void TheCpuGrabsMoreOftenNearAnEdge()
    {
        MatchRules rules = Rules();
        var s = Standing(rules, 0, 100);
        int presses = 0;
        for (int frame = 0; frame < 200; frame++)
        {
            s.Frame = frame;
            if ((SparringBot.Think(s, rules, 0, CpuLevel.Hard) & Throw) != 0) presses++;
        }
        Assert.Equal(0, presses); // in the middle a fresh opponent is punched, not grabbed
        rules = Rules(stage: Arena);
        MatchRules none = Rules(Power.None, stage: Arena);
        s = Standing(rules, 1200, 1300);
        int blocked = 0;
        for (int frame = 0; frame < 200; frame++)
        {
            s.Frame = frame;
            if ((SparringBot.Think(s, rules, 0, CpuLevel.Hard) & Throw) != 0) presses++;
            if ((SparringBot.Think(s, none, 0, CpuLevel.Hard) & Throw) != 0) blocked++;
            s.Fighters[0].PowerCooldown = 5;
            if ((SparringBot.Think(s, rules, 0, CpuLevel.Hard) & Throw) != 0) blocked++;
            s.Fighters[0].PowerCooldown = 0;
            s.Fighters[1].GrabImmune = 5;
            if ((SparringBot.Think(s, rules, 0, CpuLevel.Hard) & Throw) != 0) blocked++;
            s.Fighters[1].GrabImmune = 0;
        }
        Assert.True(presses > 20, $"{presses} of 200 frames");
        Assert.Equal(0, blocked);
    }

    [Theory]
    [InlineData(CpuLevel.Easy, 20)]
    [InlineData(CpuLevel.Normal, 12)]
    [InlineData(CpuLevel.Hard, 8)]
    public void TheCpuMashesWhenHeldOnlyInTheCarry(CpuLevel level, int every)
    {
        MatchRules rules = Rules();
        var s = Standing(rules, 0, 100);
        Grab(s, rules);
        while (s.Fighters[0].GrabPhase == GrabPhase.Lift)
        {
            Buttons b = SparringBot.Think(s, rules, 1, level);
            Assert.Equal(Buttons.None, b); // nothing in the lift
            Step(s, rules, Buttons.None, b);
        }
        int presses = 0, frames = 0;
        while (s.Fighters[0].Holding != 0 && frames < 200)
        {
            Buttons b = SparringBot.Think(s, rules, 1, level);
            Assert.True(b == Buttons.None || b == Buttons.Light);
            if (b != Buttons.None)
            {
                presses++;
                Assert.Equal(0, (s.Frame + 1) % every);
            }
            Step(s, rules, Buttons.None, b);
            frames++;
        }
        Assert.True(presses >= 2 && frames < 70, $"{presses} presses, {frames} frames");
        Assert.Equal(FighterAction.Stunned, s.Fighters[0].Action);
        ulong before = s.Checksum();
        SparringBot.Think(s, rules, 0, level);
        Assert.Equal(before, s.Checksum());
    }

    /// <summary>A match with powers on plays the same from any saved frame, CPUs and all (weapons, hazards, a ring).</summary>
    [Fact]
    public void ABotMatchWithPowersIsDeterministicAndRollsBack()
    {
        MatchRules rules = MatchRules.BattleRoyale(Stages.Rooftops, 3, powers: new[] { Veer, Dewashish, 0, Veer });
        CpuLevel[] levels = { CpuLevel.Hard, CpuLevel.Normal, CpuLevel.Hard, CpuLevel.Easy };
        List<ulong> Run(GameState s, int frames, Dictionary<int, GameState>? saves)
        {
            var sums = new List<ulong>();
            var inputs = new Buttons[4];
            int grabs = 0;
            for (int i = 0; i < frames; i++)
            {
                if (saves != null && s.Fighters.Any(f => f.Holding != 0) && saves.Count < 6 && grabs++ % 25 == 0) saves[s.Frame] = s.Clone();
                for (int p = 0; p < 4; p++) inputs[p] = SparringBot.Think(s, rules, p, levels[p]);
                Simulation.Advance(s, rules, inputs);
                sums.Add(s.Checksum());
            }
            return sums;
        }
        var saves = new Dictionary<int, GameState>();
        List<ulong> sums = Run(Simulation.CreateInitialState(rules, 4, 7), 2400, saves);
        Assert.Equal(sums, Run(Simulation.CreateInitialState(rules, 4, 7), 2400, null));
        Assert.NotEmpty(saves); // someone was held
        foreach ((int frame, GameState saved) in saves)
            Assert.Equal(sums.Skip(frame), Run(saved.Clone(), 2400 - frame, null));
    }
}
