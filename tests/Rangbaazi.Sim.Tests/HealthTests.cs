using Rangbaazi.Sim.FixedMath;
using System.Linq;

namespace Rangbaazi.Sim.Tests;

/// <summary>
/// Health (polish v1): with <see cref="MatchRules.Health"/>, a fighter whose Josh reaches it (0
/// health left) is knocked out where they stand. The twins of client/tests/test_health.gd.
/// </summary>
public class HealthTests
{
    private static MatchRules WithHealth(int stocks = 2) => new MatchRules { Stage = TestStages.Wide, Stocks = stocks }.WithHealth();

    private static GameState Standing(MatchRules rules, params int[] xCm)
    {
        var s = Simulation.CreateInitialState(rules, xCm.Length, 1);
        for (int i = 0; i < xCm.Length; i++)
        {
            ref Fighter f = ref s.Fighters[i];
            f.Position = new FixVec2(Fix.FromRatio(xCm[i], 100), Fix.Zero);
            f.Velocity = FixVec2.Zero;
            f.Grounded = true;
            f.Facing = i == 0 ? 1 : -1;
        }
        return s;
    }

    private static void Idle(GameState s, MatchRules rules, int frames)
    {
        var none = new Buttons[s.Fighters.Length];
        for (int i = 0; i < frames; i++) Simulation.Advance(s, rules, none);
    }

    [Fact]
    public void WithHealthSetsTheStandardHealthAndMovesGutsAndRageUnderIt()
    {
        MatchRules rules = WithHealth(stocks: 4);
        Assert.Equal(MatchRules.StandardHealth, rules.Health);
        Assert.Equal(100, rules.Health);
        Assert.Equal(MatchRules.HealthGutsJosh, rules.GutsJosh);
        Assert.Equal(MatchRules.HealthGutsDelayFrames, rules.GutsDelayFrames);
        Assert.Equal(rules.Health, rules.RageJosh);
        Assert.Equal(rules.Health, rules.KoJosh());
        Assert.Equal(4, rules.Stocks); // the rest is kept
        Assert.Equal(0, new MatchRules { Stage = TestStages.Wide }.Health); // off unless asked for
        Assert.Equal(300, new MatchRules { Stage = TestStages.Wide }.KoJosh());
        Assert.Equal(MatchRules.StandardHealth, MatchRules.Room(TestStages.Wide, 1).Health);
        Assert.Equal(MatchRules.StandardHealth, MatchRules.BattleRoyale(TestStages.Wide, 3).Health);
    }

    /// <summary>
    /// Balance v1: under health Guts pays out 2 s after the hit that started it, not 3 s (in rooms
    /// and battle royale too); without health it stays 3 s.
    /// </summary>
    [Fact]
    public void UnderHealthGutsPaysOutAfterTwoSeconds()
    {
        Assert.Equal(120, MatchRules.HealthGutsDelayFrames);
        Assert.Equal(180, new MatchRules { Stage = TestStages.Wide }.GutsDelayFrames);
        Assert.Equal(120, MatchRules.Room(TestStages.Wide, 1).GutsDelayFrames);
        Assert.Equal(120, MatchRules.BattleRoyale(TestStages.Wide, 3).GutsDelayFrames);

        MatchRules rules = WithHealth();
        GameState s = Standing(rules, 0, 80);
        s.Fighters[1].Josh = MatchRules.HealthGutsJosh - 4;
        var jab = new[] { Buttons.Light, Buttons.None };
        Simulation.Advance(s, rules, jab);
        for (int f = 0; f < 20 && !s.Fighters[1].GutsUsed; f++) Idle(s, rules, 1);
        int josh = s.Fighters[1].Josh;
        Assert.True(josh >= MatchRules.HealthGutsJosh);
        Assert.Equal(120, s.Fighters[1].GutsTimer);

        Idle(s, rules, s.Fighters[1].HitStop + 119); // timers wait out the hit-stop
        Assert.Equal(1, s.Fighters[1].GutsTimer);
        Assert.Equal(0, s.Fighters[1].ArmorFrames);
        Idle(s, rules, 1);
        Assert.Equal(josh - rules.GutsHeal, s.Fighters[1].Josh);
        Assert.Equal(rules.GutsArmorFrames, s.Fighters[1].ArmorFrames);
    }

    [Fact]
    public void AtNoHealthLeftAFighterIsKnockedOutWhereTheyStandAndTheLastHitterScores()
    {
        MatchRules rules = WithHealth();
        GameState s = Standing(rules, 0, 300);
        s.Fighters[1].Josh = rules.Health;
        s.Fighters[1].LastHitBy = 1;
        s.Fighters[1].LastHitTimer = 200;
        Idle(s, rules, 1);
        Assert.Equal(1, s.Fighters[1].Falls);
        Assert.Equal(1, s.Fighters[1].Stocks);
        Assert.Equal(FighterAction.Respawning, s.Fighters[1].Action);
        Assert.Equal(0, s.Fighters[1].Josh);
        Assert.Equal(1, s.Fighters[0].Kos);
        Assert.False(s.MatchOver);
    }

    [Fact]
    public void WithAnyHealthLeftTheyStayIn()
    {
        MatchRules rules = WithHealth();
        GameState s = Standing(rules, 0, 300);
        s.Fighters[1].Josh = rules.Health - 1;
        Idle(s, rules, 60);
        Assert.Equal(0, s.Fighters[1].Falls);
        Assert.True(s.Fighters[1].IsActive);
    }

    [Fact]
    public void WithoutHealthJoshPastAHundredKnocksNobodyOut()
    {
        var rules = new MatchRules { Stage = TestStages.Wide, Stocks = 2 };
        GameState s = Standing(rules, 0, 300);
        s.Fighters[1].Josh = 250;
        Idle(s, rules, 60);
        Assert.Equal(0, s.Fighters[1].Falls);
        Assert.Equal(250, s.Fighters[1].Josh);
    }

    [Fact]
    public void TheLastLifeLostAtNoHealthEliminatesAndTheOtherWins()
    {
        MatchRules rules = WithHealth(stocks: 1);
        GameState s = Standing(rules, 0, 300);
        s.Fighters[0].Josh = rules.Health + 20; // a big hit past 0 still knocks out
        Idle(s, rules, 1);
        Assert.Equal(FighterAction.Eliminated, s.Fighters[0].Action);
        Assert.True(s.MatchOver);
        Assert.Equal(1, s.WinnerIndex);
    }

    [Fact]
    public void WithHealthTheRingKnocksOutAtNoHealthNotAtMaxJosh()
    {
        var rules = new MatchRules { Stage = TestStages.Wide, Stocks = 2, RingHoldFrames = 100, RingCloseFrames = 400 }.WithHealth();
        GameState s = Standing(rules, 0, 900);
        s.Frame = 600; // the ring is at its smallest, 6 m: 9 m is outside
        s.Fighters[1].Josh = rules.Health - 1;
        Idle(s, rules, 7); // a tick comes within 6 frames
        Assert.Equal(1, s.Fighters[1].Falls);
        Assert.Equal(FighterAction.Respawning, s.Fighters[1].Action);
    }

    [Fact]
    public void BotsKnockEachOtherOutAtNoHealthAndRollbackGivesTheSameMatch()
    {
        MatchRules rules = new MatchRules { Stage = TestStages.Wide, Stocks = 2 }.WithHealth();
        GameState s = Simulation.CreateInitialState(rules, 4, 7);
        var inputs = new Buttons[4];
        GameState? saved = null;
        var sums = new List<ulong>();
        int inPlace = 0;
        for (int f = 0; f < 4000 && !s.MatchOver; f++)
        {
            if (f == 300) saved = s.Clone();
            for (int p = 0; p < 4; p++) inputs[p] = Diagnostics.SparringBot.Think(s, rules, p, Diagnostics.CpuLevel.Hard);
            int[] before = s.Fighters.Select(x => x.Falls).ToArray();
            Simulation.Advance(s, rules, inputs);
            for (int p = 0; p < 4; p++)
                if (s.Fighters[p].Falls > before[p] && rules.Stage.BlastZone.Contains(s.Fighters[p].Position)) inPlace++;
            if (f >= 300) sums.Add(s.Checksum());
        }
        Assert.True(inPlace > 0, "somebody was knocked out where they stood");

        GameState again = saved!.Clone();
        for (int k = 0; k < sums.Count; k++)
        {
            for (int p = 0; p < 4; p++) inputs[p] = Diagnostics.SparringBot.Think(again, rules, p, Diagnostics.CpuLevel.Hard);
            Simulation.Advance(again, rules, inputs);
            Assert.Equal(sums[k], again.Checksum());
        }
    }
}
