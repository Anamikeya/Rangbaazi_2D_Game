using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Sim.Tests;

/// <summary>
/// Owner pass v2, batch 1 (combat spec v0.4, section 14): the new weapon numbers that change what a
/// hit does, the Balti's daze, and the spray drift cap on a slowed fighter in the air. Each test has
/// a twin in client/tests/test_owner_pass_v2.gd.
/// </summary>
public class OwnerPassV2Tests
{
    private static readonly MatchRules Rules = new() { Stage = TestStages.Wide, Weapons = true, Guts = false };

    private static Fix Cm(int cm) => Fix.FromRatio(cm, 100);

    private static GameState Standing(params int[] xCm)
    {
        var s = Simulation.CreateInitialState(Rules, xCm.Length, 1);
        FixRect floor = Rules.Stage.Platforms[0];
        for (int i = 0; i < xCm.Length; i++)
        {
            ref Fighter f = ref s.Fighters[i];
            f.Position = new FixVec2(Cm(xCm[i]), floor.MaxY);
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

    private static void Step(GameState s, params Buttons[] inputs)
    {
        var all = new Buttons[s.Fighters.Length];
        inputs.CopyTo(all, 0);
        Simulation.Advance(s, Rules, all);
    }

    private static void Wait(GameState s, int frames)
    {
        for (int i = 0; i < frames; i++) Step(s);
    }

    /// <summary>Fighter 0 presses attack, and the frames pass up to and including the move's startup frame.</summary>
    private static void Fire(GameState s, WeaponId w)
    {
        Step(s, Buttons.Light);
        Wait(s, Weapons.Get(w).Startup);
    }

    [Fact]
    public void TheChakramBindsSomeoneStandingAndTheNextHitLaunchesThem()
    {
        GameState s = Standing(0, 300);
        Arm(s, 0, WeaponId.Chakram);
        for (int i = 0; i < 40 && s.Fighters[1].Josh == 0; i++) Step(s, i == 0 ? Buttons.Light : Buttons.None);
        Assert.Equal(7, s.Fighters[1].Josh);
        Assert.Equal(90, s.Fighters[1].RootFrames);              // bound for 1.5 s
        Assert.Equal((int)WeaponId.Chakram, s.Fighters[1].StunWeapon);
        Assert.Equal(Fix.Zero, s.Fighters[1].Velocity.X);        // no knockback: held in place
        Assert.True(s.Fighters[1].Grounded);

        // A punch now launches them, and ends the bind.
        for (int i = 0; i < 40 && s.Fighters[0].Action != FighterAction.Idle; i++) Step(s);
        s.Fighters[0].Position = new FixVec2(Cm(220), Fix.Zero);
        s.Fighters[0].Weapon = WeaponId.None;
        s.Fighters[0].WeaponSupply = 0;
        for (int i = 0; i < 30 && s.Fighters[1].Action != FighterAction.Hitstun; i++) Step(s, i == 0 ? Buttons.Light : Buttons.None);
        Assert.Equal(FighterAction.Hitstun, s.Fighters[1].Action);
        Assert.Equal(0, s.Fighters[1].RootFrames);
    }

    [Fact]
    public void TheThunderWaveStunsWhoeverItRollsUnder()
    {
        GameState s = Standing(0, 400);
        Arm(s, 0, WeaponId.ThunderHammer);
        for (int i = 0; i < 80 && s.Fighters[1].Josh == 0; i++) Step(s, i == 0 ? Buttons.Light : Buttons.None);
        Assert.Equal(Weapons.Get(WeaponId.ThunderWave).Damage, s.Fighters[1].Josh);
        Assert.Equal(FighterAction.Stunned, s.Fighters[1].Action);
        Assert.Equal((int)WeaponId.ThunderHammer, s.Fighters[1].StunWeapon); // credited to the hammer
        Assert.Equal(40, s.Fighters[1].HitstunFrames);
    }

    [Fact]
    public void TiffinFoodBurnsForASecondAndAHalf()
    {
        GameState s = Standing(0, 300);
        Arm(s, 0, WeaponId.TiffinStack);
        for (int i = 0; i < 60 && s.Fighters[1].DotFrames == 0; i++) Step(s, i == 0 ? Buttons.Light : Buttons.None);
        Assert.InRange(s.Fighters[1].DotFrames, 88, 90);
        Assert.Equal((int)WeaponId.TiffinStack, s.Fighters[1].DotWeapon);
        Assert.Equal(WeaponEffect.Burn, Weapons.Get(WeaponId.TiffinStack).Effect);
        Assert.Equal(3, Weapons.Get(WeaponId.TiffinStack).Damage);
    }

    [Fact]
    public void TheFreezeRayFreezesAfterAboutASecondAndAHalfOfSpray()
    {
        GameState s = Standing(0, 200);
        Arm(s, 0, WeaponId.FreezeRay);
        int frames = 0;
        for (; frames < 200 && s.Fighters[1].StunWeapon == 0; frames++) Step(s, Buttons.Light);
        Assert.Equal((int)WeaponId.FreezeRay, s.Fighters[1].StunWeapon);
        Assert.InRange(frames, 80, 110); // about 1.5 s (it was about half a second)
    }

    [Fact]
    public void TheFlamethrowerSetsThemBurningForTwoAndAHalfSeconds()
    {
        GameState s = Standing(0, 200);
        Arm(s, 0, WeaponId.Flamethrower);
        for (int i = 0; i < 40 && s.Fighters[1].DotFrames == 0; i++) Step(s, Buttons.Light);
        Assert.InRange(s.Fighters[1].DotFrames, 148, 150);
        Assert.Equal((int)WeaponId.Flamethrower, s.Fighters[1].DotWeapon);
    }

    [Fact]
    public void ThePankhaSlowsWhoeverIsInItsWind()
    {
        GameState s = Standing(0, 250);
        Arm(s, 0, WeaponId.Pankha);
        for (int i = 0; i < 30; i++) Step(s, Buttons.Light);
        Assert.True(s.Fighters[1].SlowFrames > 0, "slowed in the wind");
        Assert.True(s.Fighters[1].Position.X > Cm(250), "and blown back");
    }

    [Fact]
    public void ASprayPushesASlowedFighterInTheAirAtHalfTheUsualCap()
    {
        // In the air, a spray's drift is capped at 60% of air speed; slowed (half speed), at half that,
        // so a slowed fighter can still fly back against the wind.
        Fix Pushed(int slow)
        {
            GameState s = Standing(0, 250);
            Arm(s, 0, WeaponId.Pichkari);
            ref Fighter d = ref s.Fighters[1];
            d.Grounded = false;
            d.Position = new FixVec2(Cm(250), Cm(50));
            Step(s, Buttons.Light);
            Wait(s, Weapons.Get(WeaponId.Pichkari).Startup - 1);
            s.Fighters[1].SlowFrames = slow;
            s.Fighters[1].Velocity = FixVec2.Zero;
            s.Fighters[1].Position = new FixVec2(Cm(250), Cm(50));
            s.Fighters[1].Grounded = false;
            Step(s, Buttons.Light);
            return s.Fighters[1].Position.X - Cm(250);
        }
        Fix cap = Rules.Tuning.AirSpeed * Weapons.AirDriftPercent / 100;
        Assert.Equal(cap, Pushed(0));
        Assert.Equal(cap / 2, Pushed(100));
    }

    [Fact]
    public void ABuckettedFighterIsDazedFirstThenBlindOnly()
    {
        GameState s = Standing(0, 100);
        Arm(s, 0, WeaponId.Balti);
        Fire(s, WeaponId.Balti);
        Assert.Equal(FighterAction.Stunned, s.Fighters[1].Action);
        Assert.Equal(Weapons.BucketDazeFrames, s.Fighters[1].HitstunFrames);
        // Dazed, a jump does nothing; the bucket presses still count.
        while (s.Fighters[1].HitStop > 0) Step(s);
        Assert.Equal(FighterAction.Stunned, s.Fighters[1].Action);
        int bucket = s.Fighters[1].BucketFrames;
        Step(s, Buttons.None, Buttons.Jump | Buttons.Light);
        Assert.True(s.Fighters[1].Grounded);
        Assert.True(s.Fighters[1].BucketFrames < bucket);

        // Someone in the air only gets the bucket (no daze).
        GameState air = Standing(0, 100);
        Arm(air, 0, WeaponId.Balti);
        Step(air, Buttons.Light);
        Wait(air, Weapons.Get(WeaponId.Balti).Startup - 1);
        air.Fighters[1].Grounded = false;
        air.Fighters[1].Position = new FixVec2(Cm(100), Cm(40));
        Step(air);
        Assert.True(air.Fighters[1].BucketFrames > 0);
        Assert.NotEqual(FighterAction.Stunned, air.Fighters[1].Action);
    }

    [Fact]
    public void TheNewNumbersAreInTheTable()
    {
        Assert.Equal(13, Weapons.Get(WeaponId.Talwar).Damage);
        Assert.Equal(4, Weapons.Get(WeaponId.HealthLeech).Damage);
        Assert.Equal(60, Weapons.Get(WeaponId.Sledgehammer).EffectN);
        Assert.Equal((32, Fix.FromRatio(27, 10)), (Weapons.Get(WeaponId.StickGrenades).Damage, Weapons.Get(WeaponId.StickGrenades).BlastHalf));
        Assert.Equal((5, true), (Weapons.Get(WeaponId.ColourPowderPouch).Damage, Weapons.Get(WeaponId.ColourPowderPouch).Both));
        Assert.Equal((WeaponEffect.Stun, 60, 6), (Weapons.Get(WeaponId.Snowballs).Effect, Weapons.Get(WeaponId.Snowballs).EffectN, Weapons.Get(WeaponId.Snowballs).Supply));
        Assert.Equal(Fix.FromRatio(18, 10), Weapons.Get(WeaponId.ThrownGasCylinder).BlastHalf);
        Assert.Equal((18, Fix.FromRatio(21, 10)), (Weapons.Get(WeaponId.Plank).Damage, Weapons.Get(WeaponId.Plank).BoxFar));
        Assert.Equal(65, Weapons.Get(WeaponId.GasCylinder).Carry);
        Assert.Equal(5, Weapons.Get(WeaponId.Dhol).Damage);
        Assert.Equal((WeaponEffect.Root, 300, 0), (Weapons.Get(WeaponId.MouseTrap).Effect, Weapons.Get(WeaponId.MouseTrap).EffectN, Weapons.Get(WeaponId.MouseTrap).Damage));
    }
}
