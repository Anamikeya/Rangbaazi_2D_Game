using Rangbaazi.Sim.Diagnostics;
using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Sim.Tests;

/// <summary>
/// Battle royale v1 (docs/design/battle-royale-v1.md): the ring that closes, Josh rising outside
/// it, a stock match one team can win, and bots that walk back inside. The twins of
/// client/tests/test_battle_royale.gd.
/// </summary>
public class BattleRoyaleTests
{
    /// <summary>The wide test stage, fists only, with a ring that holds 100 frames and closes over 400 to 6 m.</summary>
    private static MatchRules Ringed(int stocks = 3, int[]? teams = null) => new()
    {
        Stage = TestStages.Wide,
        Stocks = stocks,
        Teams = teams,
        RingHoldFrames = 100,
        RingCloseFrames = 400,
    };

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
    public void TheRingHoldsThenClosesToItsSmallestAndStays()
    {
        MatchRules rules = Ringed();
        FixRect zone = rules.Stage.BlastZone;
        Fix open = Fix.Max(-zone.MinX, zone.MaxX);
        Assert.True(open > rules.RingMinHalf);
        Assert.Equal(open, Simulation.RingHalf(rules, 0));
        Assert.Equal(open, Simulation.RingHalf(rules, 100));
        Fix half = Simulation.RingHalf(rules, 300); // half way through closing
        Assert.Equal(Fix.FromRaw(open.Raw - (open.Raw - rules.RingMinHalf.Raw) / 2), half);
        Fix before = open;
        for (int f = 101; f <= 500; f++)
        {
            Fix now = Simulation.RingHalf(rules, f);
            Assert.True(now <= before, $"the ring never widens (frame {f})");
            before = now;
        }
        Assert.Equal(rules.RingMinHalf, Simulation.RingHalf(rules, 500));
        Assert.Equal(rules.RingMinHalf, Simulation.RingHalf(rules, 100000));
    }

    [Fact]
    public void AtTheEndTheRingClosesToNothingAndThatEndsTheMatch()
    {
        var rules = new MatchRules
        {
            Stage = TestStages.Wide, Stocks = 1, RingHoldFrames = 100, RingCloseFrames = 400, RingEndHoldFrames = 50, RingEndCloseFrames = 200,
        };
        Assert.Equal(rules.RingMinHalf, Simulation.RingHalf(rules, 500));
        Assert.Equal(rules.RingMinHalf, Simulation.RingHalf(rules, 550)); // it waits at its smallest
        Assert.Equal(Fix.FromInt(3), Simulation.RingHalf(rules, 650)); // half way through the last close
        Assert.Equal(Fix.Zero, Simulation.RingHalf(rules, 750));
        Assert.Equal(Fix.Zero, Simulation.RingHalf(rules, 100000));

        // Nobody can stay inside nothing: Josh rises for both, the one hurt more goes first, and the other wins.
        GameState s = Standing(rules, -100, 100);
        s.Frame = 750;
        s.Fighters[1].Josh = 100;
        Idle(s, rules, 1300);
        Assert.True(s.MatchOver);
        Assert.Equal(0, s.WinnerIndex);
        Assert.Equal(FighterAction.Eliminated, s.Fighters[1].Action);

        // A bot in a ring that small keeps half of it as its margin, so it can still fight.
        MatchRules small = Ringed();
        GameState b = Standing(small, 250, -100);
        b.Frame = 600; // the ring is at 6 m: the margin is 2 m, and 2.5 m is well inside
        var unringed = new MatchRules { Stage = TestStages.Wide };
        Assert.Equal(SparringBot.Think(b, unringed, 0, CpuLevel.Hard), SparringBot.Think(b, small, 0, CpuLevel.Hard));
    }

    [Fact]
    public void WithNoRingTheWholeLevelIsAlwaysInside()
    {
        var rules = new MatchRules { Stage = TestStages.Wide };
        FixRect zone = rules.Stage.BlastZone;
        Assert.Equal(Fix.Max(-zone.MinX, zone.MaxX), Simulation.RingHalf(rules, 99999));
        GameState s = Standing(rules, -900, 900);
        Idle(s, rules, 1200);
        Assert.Equal(0, s.Fighters[0].Josh);
        Assert.Equal(0, s.Fighters[1].Josh);
        Assert.Equal(0, s.Fighters[0].Falls);
    }

    [Fact]
    public void JoshRisesOutsideTheRingAndNotInside()
    {
        MatchRules rules = Ringed();
        GameState s = Standing(rules, 0, 900); // P2 stands 9 m out: outside once the ring is at 6 m
        Idle(s, rules, 100);
        Assert.Equal(0, s.Fighters[1].Josh); // the ring still holds the whole level
        Idle(s, rules, 500); // frames 100..599: the ring is at 6 m from frame 500
        int josh = s.Fighters[1].Josh;
        Assert.True(josh > 0, "outside the ring Josh rises");
        Assert.Equal(0, s.Fighters[0].Josh);
        Idle(s, rules, 60);
        Assert.Equal(josh + 10, s.Fighters[1].Josh); // 1 every 6 frames
        Assert.Equal(0, s.Fighters[0].Josh);
        Assert.Equal(0, s.Fighters[1].Falls);
    }

    [Fact]
    public void AtTheMostJoshTheRingRingsAFighterOutAndCreditsTheLastHitter()
    {
        MatchRules rules = Ringed(stocks: 2);
        GameState s = Standing(rules, 0, 900);
        s.Frame = 600; // the ring is at its smallest
        s.Fighters[1].Josh = rules.MaxJosh - 1;
        s.Fighters[1].LastHitBy = 1; // P1 hit them a moment ago
        s.Fighters[1].LastHitTimer = 200;
        Idle(s, rules, 7); // a tick comes within 6 frames
        Assert.Equal(1, s.Fighters[1].Falls);
        Assert.Equal(1, s.Fighters[1].Stocks);
        Assert.Equal(FighterAction.Respawning, s.Fighters[1].Action);
        Assert.Equal(0, s.Fighters[1].Josh);
        Assert.Equal(1, s.Fighters[0].Kos);
        Assert.False(s.MatchOver);
    }

    [Fact]
    public void TheLastLifeLostEliminatesAndTheLastFighterInWins()
    {
        MatchRules rules = Ringed(stocks: 1);
        GameState s = Standing(rules, 0, 900, -100);
        s.Frame = 600;
        s.Fighters[1].Josh = rules.MaxJosh;
        Idle(s, rules, 1);
        Assert.Equal(FighterAction.Eliminated, s.Fighters[1].Action);
        Assert.False(s.MatchOver); // two are still in
        s.Fighters[2].Position = new FixVec2(Fix.FromInt(5000), Fix.Zero); // out of the blast zone
        Idle(s, rules, 1);
        Assert.True(s.MatchOver);
        Assert.Equal(0, s.WinnerIndex);
    }

    [Fact]
    public void AStockMatchEndsWhenOneTeamIsLeft()
    {
        MatchRules rules = Ringed(stocks: 1, teams: new[] { 1, 2, 1, 2 });
        GameState s = Standing(rules, -100, 0, 100, 200);
        s.Fighters[1].Position = new FixVec2(Fix.FromInt(5000), Fix.Zero);
        Idle(s, rules, 1);
        Assert.False(s.MatchOver); // team 2 still has P4
        s.Fighters[3].Position = new FixVec2(Fix.FromInt(5000), Fix.Zero);
        Idle(s, rules, 1);
        Assert.True(s.MatchOver); // both of team 1 are in: the team has won
        Assert.Equal(0, s.WinnerIndex);

        // The first of the winning side still in is the winner, whoever that is.
        s = Standing(rules, -100, 0, 100, 200);
        s.Fighters[0].Position = new FixVec2(Fix.FromInt(5000), Fix.Zero);
        s.Fighters[2].Position = new FixVec2(Fix.FromInt(5000), Fix.Zero);
        Idle(s, rules, 1);
        Assert.True(s.MatchOver);
        Assert.Equal(1, s.WinnerIndex);

        // Everyone out on one frame: nobody wins.
        s = Standing(rules, -100, 0, 100, 200);
        for (int i = 0; i < 4; i++) s.Fighters[i].Position = new FixVec2(Fix.FromInt(5000), Fix.Zero);
        Idle(s, rules, 1);
        Assert.True(s.MatchOver);
        Assert.Equal(-1, s.WinnerIndex);
    }

    [Fact]
    public void BattleRoyaleRulesMatchTheDesign()
    {
        MatchRules rules = MatchRules.BattleRoyale(Stages.Rooftops, 3);
        Assert.Equal(3, rules.Stocks);
        Assert.Equal(0, rules.TimeLimitFrames);
        Assert.Equal(45 * 60, rules.RingHoldFrames);
        Assert.Equal(135 * 60, rules.RingCloseFrames);
        Assert.Equal(Fix.FromInt(6), rules.RingMinHalf);
        Assert.Equal(6, rules.RingTickFrames);
        Assert.Equal(20 * 60, rules.RingEndHoldFrames);
        Assert.Equal(20 * 60, rules.RingEndCloseFrames);
        Assert.Equal(50, rules.RagePercent);
        Assert.Equal(20, rules.RespawnShield);
        Assert.True(rules.Weapons && rules.Hazards && rules.Flurry);
    }

    [Fact]
    public void ABotOutsideTheRingWalksBackIn()
    {
        MatchRules rules = Ringed();
        GameState s = Standing(rules, 900, -100);
        s.Frame = 600; // the ring is at 6 m: the bot at 9 m is outside, and its opponent is to its left
        Assert.Equal(Buttons.Left, SparringBot.Think(s, rules, 0, CpuLevel.Hard));
        s.Fighters[0].Position = new FixVec2(Fix.FromInt(-9), Fix.Zero);
        Assert.Equal(Buttons.Right, SparringBot.Think(s, rules, 0, CpuLevel.Hard));
        // Within 2 m of the edge counts too; well inside, it does as it always did.
        s.Fighters[0].Position = new FixVec2(Fix.FromInt(5), Fix.Zero);
        Assert.Equal(Buttons.Left, SparringBot.Think(s, rules, 0, CpuLevel.Hard));
        var unringed = new MatchRules { Stage = TestStages.Wide };
        s.Fighters[0].Position = new FixVec2(Fix.FromInt(1), Fix.Zero);
        Assert.Equal(SparringBot.Think(s, unringed, 0, CpuLevel.Hard), SparringBot.Think(s, rules, 0, CpuLevel.Hard));
    }

    [Fact]
    public void BotsStayInARingedMatchToTheEndAndRollbackGivesTheSameMatch()
    {
        MatchRules rules = MatchRules.BattleRoyale(Stages.ById(Stages.Rooftops.Id, StageSize.Big)!, 2, teams: new[] { 1, 1, 2, 2, 3, 3 });
        rules = new MatchRules
        {
            Stage = rules.Stage, Stocks = 2, Teams = rules.Teams, RagePercent = 50, RespawnShield = 20, Weapons = true, Hazards = true, Flurry = true,
            RingHoldFrames = 120, RingCloseFrames = 900, RingEndHoldFrames = 120, RingEndCloseFrames = 300,
        };
        GameState s = Simulation.CreateInitialState(rules, 6, 5);
        var inputs = new Buttons[6];
        GameState? saved = null;
        var sums = new List<ulong>();
        for (int f = 0; f < 3000 && !s.MatchOver; f++)
        {
            if (f == 400) saved = s.Clone();
            for (int p = 0; p < 6; p++) inputs[p] = SparringBot.Think(s, rules, p, CpuLevel.Hard);
            Simulation.Advance(s, rules, inputs);
            if (f >= 400) sums.Add(s.Checksum());
        }
        Assert.True(s.Frame > 400);

        // Restore frame 400 and play it again: every checksum is the same (the ring is no state).
        GameState again = saved!.Clone();
        for (int i = 0; i < sums.Count; i++)
        {
            for (int p = 0; p < 6; p++) inputs[p] = SparringBot.Think(again, rules, p, CpuLevel.Hard);
            Simulation.Advance(again, rules, inputs);
            Assert.Equal(sums[i], again.Checksum());
        }
    }
}
