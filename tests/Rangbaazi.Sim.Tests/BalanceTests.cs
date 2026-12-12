using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Sim.Tests;

/// <summary>
/// Balance v1 (docs/design/balance-v1.md): the jab is a poke and the heavies launch. The twins of
/// client/tests/test_balance.gd, on the graybox (stage 9 m either side, blast zone 18).
/// </summary>
public class BalanceTests
{
    private static readonly MatchRules Rules = new() { Stage = Stages.Graybox, Guts = false };

    /// <summary>
    /// P1 at <paramref name="x"/> does the move once on P2, who stands 1 m to its right at this
    /// Josh and never presses anything. Returns the state 5 s later.
    /// </summary>
    private static GameState HitOnce(int x, int josh, Buttons press)
    {
        var s = Simulation.CreateInitialState(Rules, 2, 1);
        for (int i = 0; i < 2; i++)
        {
            ref Fighter f = ref s.Fighters[i];
            f.Position = new FixVec2(Fix.FromInt(x + i), Fix.Zero);
            f.Velocity = FixVec2.Zero;
            f.Grounded = true;
            f.Facing = i == 0 ? 1 : -1;
        }
        s.Fighters[1].Josh = josh;
        Simulation.Advance(s, Rules, new[] { press, Buttons.None });
        var none = new Buttons[2];
        for (int f = 0; f < 300; f++) Simulation.Advance(s, Rules, none);
        return s;
    }

    [Fact]
    public void TheJabGrowsLeastAndEveryHeavyOutLaunchesIt()
    {
        MoveSet moves = Rules.Tuning.Moves;
        Assert.Equal(Fix.FromRatio(1, 1000), moves.Jab.KnockbackGrowth);
        Assert.Equal(Fix.FromRatio(28, 10000), moves.NeutralHeavy.KnockbackGrowth);
        Assert.Equal(Fix.FromRatio(32, 10000), moves.SideHeavy.KnockbackGrowth);
        Assert.Equal(Fix.FromRatio(24, 10000), moves.DownHeavy.KnockbackGrowth);
        foreach (MoveData heavy in new[] { moves.NeutralHeavy, moves.SideHeavy, moves.UpHeavy, moves.DownHeavy, moves.GroundSlam })
        {
            Assert.True(heavy.KnockbackGrowth.Raw >= moves.Jab.KnockbackGrowth.Raw * 2);
            // At every Josh, not only past a crossover (the old jab out-launched the side heavy from 51).
            foreach (int josh in new[] { 0, 50, 100, 300 })
            {
                Assert.True(heavy.BaseKnockback + heavy.KnockbackGrowth * josh > moves.Jab.BaseKnockback + moves.Jab.KnockbackGrowth * josh);
            }
        }
        // The side heavy grows fastest: it is the ring-out move.
        Assert.True(moves.SideHeavy.KnockbackGrowth > moves.NeutralHeavy.KnockbackGrowth);
        Assert.True(moves.NeutralHeavy.KnockbackGrowth > moves.DownHeavy.KnockbackGrowth);
    }

    [Fact]
    public void AJabAtAlmostNoHealthLeavesThemOnTheStageAndASideHeavyRingsThemOut()
    {
        // From the centre, at 94 Josh (one jab from 0 health under the standard 100): the old jab
        // carried a still target 16 m, to the blast line; now they land on the stage.
        GameState jabbed = HitOnce(0, 94, Buttons.Light);
        Assert.Equal(100, jabbed.Fighters[1].Josh);
        Assert.Equal(0, jabbed.Fighters[1].Falls);
        Assert.True(jabbed.Fighters[1].Grounded);
        Assert.InRange(jabbed.Fighters[1].Position.X.Raw, Fix.FromInt(3).Raw, Fix.FromInt(8).Raw);

        // From 4 m inside the edge, the side heavy carries a still target off the stage at 40 Josh; the
        // jab leaves them on it.
        GameState launched = HitOnce(4, 40, Buttons.Heavy | Buttons.Right);
        Assert.Equal(1, launched.Fighters[1].Falls);
        Assert.Equal(1, launched.Fighters[0].Kos);
        GameState poked = HitOnce(4, 40, Buttons.Light);
        Assert.Equal(0, poked.Fighters[1].Falls);
        Assert.Equal(46, poked.Fighters[1].Josh);
        Assert.True(poked.Fighters[1].Grounded);
    }
}
