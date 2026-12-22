using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Sim.Tests;

/// <summary>
/// Owner pass v2, batch 2 (combat spec v0.4, section 14): the small rules with no new state. The
/// Belan's three throws, the wide trampoline, the bat's home run, mines that burst, poison that slows
/// down, the Chicken's pop, the Anvil that sits on its victim, mashing out of a hold, slips that scale
/// with speed, the thrown pitchfork and trident, aimed Ninja Stars and the growing Pichkari. Each test
/// has a twin in client/tests/test_owner_pass_v2_rules.gd.
/// </summary>
public class OwnerPassV2RulesTests
{
    private static readonly MatchRules Rules = new() { Stage = TestStages.Wide, Weapons = true, Guts = false };
    private static readonly MatchRules HealthRules = new() { Stage = TestStages.Wide, Weapons = true, Guts = false, Health = MatchRules.StandardHealth };

    private static Fix Cm(int cm) => Fix.FromRatio(cm, 100);

    private static GameState Standing(params int[] xCm)
    {
        var s = Simulation.CreateInitialState(Rules, xCm.Length, 1);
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

    private static void PutShot(GameState s, ShotKind kind, WeaponId w, int owner, int xCm, int age = 0)
    {
        s.Props[^1] = new Prop
        {
            Kind = PropKind.Shot, Shot = kind, Weapon = w, Owner = owner,
            Position = new FixVec2(Cm(xCm), Fix.Zero), Grounded = true, Age = age, OwnerClear = true,
        };
    }

    [Fact]
    public void TheBelanSwingsForeverAndIsThrownThreeTimes()
    {
        GameState s = Standing(0, 120);
        Arm(s, 0, WeaponId.Belan);
        Assert.Equal(3, s.Fighters[0].WeaponSupply);
        for (int i = 0; i < 40 && s.Fighters[1].Josh == 0; i++) Step(s, i == 0 ? Buttons.Light : Buttons.None);
        Assert.True(s.Fighters[1].Josh > 0, "the swing hit");
        Assert.Equal(3, s.Fighters[0].WeaponSupply);              // a swing never wears it

        // Thrown with nobody in the way: it lands as a pickup holding two throws.
        GameState t = Standing(0, 4000);
        Arm(t, 0, WeaponId.Belan);
        Step(t, Buttons.DropWeapon);
        int item = -1;
        for (int i = 0; i < 120 && item < 0; i++)
        {
            Step(t);
            for (int k = 0; k < t.Props.Length; k++)
                if (t.Props[k].Kind == PropKind.Item && t.Props[k].Weapon == WeaponId.Belan) item = k;
        }
        Assert.True(item >= 0, "it lies there to pick up again");
        Assert.Equal(2, t.Props[item].Supply);
        Assert.Equal(WeaponId.None, t.Fighters[0].Weapon);

        // Its last throw is gone where it lands.
        GameState u = Standing(0, 4000);
        u.Fighters[0].Weapon = WeaponId.Belan;
        u.Fighters[0].WeaponSupply = 1;
        Step(u, Buttons.DropWeapon);
        for (int i = 0; i < 120; i++) Step(u);
        foreach (Prop p in u.Props) Assert.False(p.Kind != PropKind.None && p.Weapon == WeaponId.Belan);
        Assert.Equal(9, Weapons.Get(WeaponId.Belan).Throw);
    }

    [Fact]
    public void TheTrampolineIsThreeFightersWideAndLow()
    {
        var pad = new Prop { Kind = PropKind.Shot, Shot = ShotKind.Pad, Weapon = WeaponId.Trampoline, Position = new FixVec2(Fix.Zero, Fix.Zero) };
        FixRect box = Simulation.PropBox(in pad);
        Assert.Equal(Cm(240), box.MaxX - box.MinX);
        Assert.Equal(Cm(50), box.MaxY - box.MinY);
        // The Charpai's pad keeps its square.
        var bed = new Prop { Kind = PropKind.Shot, Shot = ShotKind.Pad, Weapon = WeaponId.ThrownCharpai, Position = new FixVec2(Fix.Zero, Fix.Zero) };
        FixRect square = Simulation.PropBox(in bed);
        Assert.Equal(Cm(90), square.MaxX - square.MinX);
        Assert.Equal(Cm(90), square.MaxY - square.MinY);
    }

    [Fact]
    public void TheBatsHomeRunIsOnlyAtTheTipOfACrowdSwing()
    {
        GameState s = Standing(0, 80, 240);
        Arm(s, 0, WeaponId.BaseballBat);
        for (int i = 0; i < 40 && s.Fighters[2].Josh == 0; i++) Step(s, i == 0 ? Buttons.Light : Buttons.None);
        // The far one, at the tip: the home run, sweet (1.25x), with the bigger launch.
        Assert.Equal(12, s.Fighters[2].Josh);
        Assert.True(s.Fighters[2].LastHitSweet);
        // The near one: a push at half damage.
        Assert.Equal(5, s.Fighters[1].Josh);
        Assert.False(s.Fighters[1].LastHitSweet);
        while (s.Fighters[2].HitStop > 0) Step(s);
        Assert.True(Fix.Abs(s.Fighters[2].Velocity.X) > Fix.Abs(s.Fighters[1].Velocity.X) * 2, "the tip flies much further");
        Assert.Equal(4, Weapons.Get(WeaponId.BaseballBat).Supply);
    }

    [Fact]
    public void AFifthMineBurstsTheOldestInsteadOfDeletingIt()
    {
        GameState s = Standing(0, 4000);
        Arm(s, 0, WeaponId.Mines);
        for (int n = 0; n < 4; n++)
        {
            Step(s, Buttons.Light);
            for (int i = 0; i < 40 && s.Fighters[0].Action != FighterAction.Idle; i++) Step(s);
        }
        Assert.Equal(4, CountShots(s, ShotKind.Mine));
        Assert.Equal(0, s.Fighters[0].Josh);
        Step(s, Buttons.Light);
        for (int i = 0; i < 10 && s.Fighters[0].Josh == 0; i++) Step(s);
        Assert.Equal(Weapons.Get(WeaponId.Mines).Damage, s.Fighters[0].Josh); // the oldest burst under its planter
        Assert.Equal(4, CountShots(s, ShotKind.Mine));
        Assert.Equal(8 - 5, s.Fighters[0].WeaponSupply);
    }

    [Fact]
    public void AMineNobodyFindsBurstsAfterFiveSeconds()
    {
        GameState s = Standing(0, 4000);
        PutShot(s, ShotKind.Mine, WeaponId.Mines, 0, 2000);
        s.Fighters[1].Position = new FixVec2(Cm(2100), Fix.Zero); // in its blast, not on it
        Wait(s, 299);
        Assert.Equal(1, CountShots(s, ShotKind.Mine));
        Assert.Equal(0, s.Fighters[1].Josh);
        Step(s);
        Assert.Equal(0, CountShots(s, ShotKind.Mine));
        Assert.Equal(12, s.Fighters[1].Josh);
    }

    [Fact]
    public void BlowDartPoisonTicksSlowerUnderThreeQuartersHealth()
    {
        int Taken(int josh)
        {
            GameState s = Standing(0, 300);
            ref Fighter f = ref s.Fighters[1];
            f.Josh = josh;
            f.DotFrames = 120;
            f.DotWeapon = (int)WeaponId.BlowDarts;
            f.DotBy = 1;
            for (int i = 0; i < 120; i++) Step(s, HealthRules);
            return s.Fighters[1].Josh - josh;
        }
        Assert.Equal(10, Taken(0));   // every 12 frames: 25 over 5 s
        Assert.Equal(4, Taken(40));   // under 75 health: every 30 frames
        WeaponRow darts = Weapons.Get(WeaponId.BlowDarts);
        Assert.Equal((WeaponEffect.Poison, 300, 6), (darts.Effect, darts.EffectN, darts.Supply));
    }

    [Fact]
    public void TheChickenGrowsAndPopsSparingItsThrower()
    {
        var young = new Prop { Kind = PropKind.Shot, Shot = ShotKind.Roll, Weapon = WeaponId.Chicken, Age = 0 };
        var old = young;
        old.Age = 75;
        Assert.Equal(Cm(30), Weapons.ShotHalf(in young));
        Assert.Equal(Cm(30) + Cm(45) * 75 / 120, Weapons.ShotHalf(in old));

        GameState s = Standing(0, 160);
        PutShot(s, ShotKind.Roll, WeaponId.Chicken, 0, 0, age: 119);
        Step(s);
        Assert.Equal(0, CountShots(s, ShotKind.Roll));
        Assert.Equal(Weapons.Get(WeaponId.Chicken).Damage, s.Fighters[1].Josh);
        Assert.Equal(0, s.Fighters[0].Josh);                      // it never takes its thrower
    }

    [Fact]
    public void TheAnvilSitsOnWhoeverItFlattensAndMashingGetsThemOutSooner()
    {
        GameState s = Standing(0, 400);
        Arm(s, 0, WeaponId.Anvil);
        for (int i = 0; i < 160 && s.Fighters[1].Action != FighterAction.Stunned; i++) Step(s, i == 0 ? Buttons.Light : Buttons.None);
        Assert.Equal(FighterAction.Stunned, s.Fighters[1].Action);
        Assert.Equal((int)WeaponId.Anvil, s.Fighters[1].StunWeapon);
        int anvil = FindShot(s, ShotKind.Drop);
        Assert.True(anvil >= 0, "it stays");
        Assert.Equal(2, s.Props[anvil].IgnoreFighter);           // sitting on fighter 1
        Step(s);
        Assert.Equal(s.Fighters[1].Position.X, s.Props[anvil].Position.X);

        int frames = 0;
        for (; frames < 200 && s.Fighters[1].Action == FighterAction.Stunned; frames++)
            Step(s, Buttons.None, frames % 2 == 0 ? Buttons.Light : Buttons.None);
        Assert.InRange(frames, 10, 60);                           // ~3 s alone; mashing cuts 12 a press
        Step(s);
        Assert.Equal(0, CountShots(s, ShotKind.Drop));            // free: the anvil is gone
    }

    [Fact]
    public void TheFreezeRaysIceLastsTwoSecondsAndAJumpPressCutsIt()
    {
        GameState s = Standing(0, 200);
        Arm(s, 0, WeaponId.FreezeRay);
        for (int i = 0; i < 200 && s.Fighters[1].StunWeapon == 0; i++) Step(s, Buttons.Light);
        Assert.Equal(Weapons.FreezeFrames, s.Fighters[1].HitstunFrames);
        Assert.Equal(120, Weapons.FreezeFrames);
        int before = s.Fighters[1].HitstunFrames;
        Step(s, Buttons.None, Buttons.Jump);
        Assert.Equal(before - Weapons.Get(WeaponId.FreezeRay).Mash - 1, s.Fighters[1].HitstunFrames);
        Assert.True(s.Fighters[1].Grounded, "frozen: the jump only works the ice");
    }

    [Fact]
    public void ABananaSlipIsLongerAndFasterForSomeoneRunning()
    {
        Fix Slid(Fix running)
        {
            GameState s = Standing(-2000, 0);
            PutShot(s, ShotKind.Mine, WeaponId.BananaPeel, 0, 0);
            s.Fighters[1].Velocity = new FixVec2(running, Fix.Zero);
            Step(s);
            Assert.Equal(FighterAction.Stunned, s.Fighters[1].Action);
            Assert.Equal(90, s.Fighters[1].HitstunFrames);
            return Fix.Abs(s.Fighters[1].Velocity.X);
        }
        Assert.Equal(Weapons.SlipSpeed, Slid(Fix.Zero));
        Fix runner = Slid(-Rules.Tuning.RunSpeed);
        // The step's own braking first takes ground accel off the run.
        Assert.Equal(Weapons.SlipSpeed + (Rules.Tuning.RunSpeed - Rules.Tuning.GroundAccel) * Weapons.SlipRunPercent / 100, runner);
        Assert.Equal(10, Weapons.Get(WeaponId.BananaPeel).Mash);
    }

    [Fact]
    public void ThePitchforkIsThrownAsAJavelinThatStopsInTheFirstFighter()
    {
        GameState s = Standing(0, 300, 360);
        Arm(s, 0, WeaponId.Pitchfork);
        for (int i = 0; i < 60 && s.Fighters[1].Josh == 0; i++) Step(s, i == 0 ? Buttons.DropWeapon : Buttons.None);
        Assert.Equal(12, s.Fighters[1].Josh);
        Wait(s, 20);
        Assert.Equal(0, s.Fighters[2].Josh);
        Assert.Equal((int)WeaponId.ThrownPitchfork, Weapons.Get(WeaponId.Pitchfork).ThrownAs);
        Assert.Equal(WeaponId.Pitchfork, Weapons.Get(WeaponId.ThrownPitchfork).Credit);
    }

    [Fact]
    public void TheTridentIsThrownAsAJavelinThatGoesThroughPeople()
    {
        GameState s = Standing(0, 300, 360);
        Arm(s, 0, WeaponId.Trident);
        for (int i = 0; i < 60 && s.Fighters[2].Josh == 0; i++) Step(s, i == 0 ? Buttons.DropWeapon : Buttons.None);
        Assert.Equal(15, s.Fighters[1].Josh);
        Assert.Equal(15, s.Fighters[2].Josh);
    }

    [Fact]
    public void NinjaStarsFlyStraightAtARandomOpponentBehindAndAbove()
    {
        GameState s = Standing(0, -500);
        s.Fighters[1].Position = new FixVec2(Cm(-500), Cm(300));
        s.Fighters[1].Grounded = false;
        Arm(s, 0, WeaponId.NinjaStars);
        Step(s, Buttons.Light);
        for (int i = 0; i < 10 && CountShots(s, ShotKind.Bullet) == 0; i++) Step(s);
        Assert.Equal(3, CountShots(s, ShotKind.Bullet));
        Fix speed = Weapons.Get(WeaponId.NinjaStars).Vx;
        foreach (Prop p in s.Props)
        {
            if (p.Kind != PropKind.Shot || p.Shot != ShotKind.Bullet) continue;
            Assert.True(p.Velocity.X < Fix.Zero, "behind the thrower");
            Assert.True(p.Velocity.Y > Fix.Zero, "and up");
        }
        int first = FindShot(s, ShotKind.Bullet);
        Fix vx = s.Props[first].Velocity.X, vy = s.Props[first].Velocity.Y;
        Fix length = Fix.FromRaw(Math32.ISqrt(vx.Raw * vx.Raw + vy.Raw * vy.Raw));
        Assert.True(Fix.Abs(length - speed) < Cm(3), "at the row's speed, give or take the spread");
    }

    [Fact]
    public void ThePichkarisStreamGrowsTheLongerItIsHeld()
    {
        WeaponRow row = Weapons.Get(WeaponId.Pichkari);
        Assert.Equal(row.BoxNear + (row.BoxFar - row.BoxNear) * 8 / 18, Weapons.SprayFar(row, 1));
        Assert.Equal(row.BoxFar, Weapons.SprayFar(row, 6));
        Assert.Equal(row.BoxFar, Weapons.SprayFar(row, 20));

        GameState s = Standing(0, 450);
        Arm(s, 0, WeaponId.Pichkari);
        for (int i = 0; i <= row.Startup + 1; i++) Step(s, Buttons.Light);
        Assert.Equal(Cm(450), s.Fighters[1].Position.X);         // the first tick falls short
        for (int i = 0; i < 60; i++) Step(s, Buttons.Light);
        Assert.True(s.Fighters[1].Position.X > Cm(500), "the grown stream pushes them away");
    }

    [Fact]
    public void ACopyOfASittingAnvilReplaysTheSame()
    {
        GameState s = Standing(0, 400);
        Arm(s, 0, WeaponId.Anvil);
        for (int i = 0; i < 160; i++)
        {
            int k = FindShot(s, ShotKind.Drop);
            if (k >= 0 && s.Props[k].IgnoreFighter > 0) break;
            Step(s, i == 0 ? Buttons.Light : Buttons.None);
        }
        Assert.True(s.Props[FindShot(s, ShotKind.Drop)].IgnoreFighter > 0);
        GameState copy = s.Clone();
        for (int i = 0; i < 90; i++)
        {
            var mash = i % 3 == 0 ? Buttons.Light : Buttons.None;
            Step(s, Buttons.None, mash);
            Step(copy, Buttons.None, mash);
            Assert.Equal(s.Checksum(), copy.Checksum());
        }
    }
}
