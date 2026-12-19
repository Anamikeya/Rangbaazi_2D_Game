using Rangbaazi.Sim.Diagnostics;
using Rangbaazi.Sim.FixedMath;

namespace Rangbaazi.Sim.Tests;

/// <summary>
/// Royale loot (fun pass v1, docs/design/battle-royale-v1.md section 5b): the crate deck, faster
/// crates, a bigger cap, crates inside the ring, a shorter item life and the loot waves. The twins of
/// client/tests/test_royale_loot.gd.
/// </summary>
public class RoyaleLootTests
{
    private static StageDefinition Big => Stages.ById(Stages.Rooftops.Id, StageSize.Big)!;

    private static MatchRules Deck() => new() { Stage = TestStages.Wide, Weapons = true, CrateDeck = true };

    /// <summary>Picks as a box drop does: the pick, then it is the last box's weapon.</summary>
    private static WeaponId Pick(GameState s, MatchRules rules)
    {
        WeaponId w = Simulation.PickCrate(s, rules);
        s.LastBoxWeapon = w;
        return w;
    }

    private static int SeenCount(GameState s)
    {
        int n = 0;
        for (int k = 0; k < Weapons.CrateList.Length; k++)
            if (Simulation.CrateSeen(s, k)) n++;
        return n;
    }

    [Fact]
    public void BattleRoyaleRulesHaveTheLootSettingsAndOtherMatchesKeepTheOldOnes()
    {
        MatchRules royale = MatchRules.BattleRoyale(Big, 2);
        Assert.True(royale.CrateDeck && royale.CrateInRing);
        Assert.Equal((45, 75, 135, 4, 480, 3),
            (royale.FirstBoxFrames, royale.BoxIntervalMin, royale.BoxIntervalMax, royale.CrateCapBonus, royale.ItemLifeFrames, royale.LootWave));
        foreach (MatchRules other in new[] { MatchRules.Room(Big, 5), new MatchRules { Stage = Stages.Graybox } })
        {
            Assert.False(other.CrateDeck || other.CrateInRing);
            Assert.Equal((Weapons.FirstBoxFrames, Weapons.BoxIntervalMin, Weapons.BoxIntervalMax, 0, Weapons.ItemLifeFrames, 0),
                (other.FirstBoxFrames, other.BoxIntervalMin, other.BoxIntervalMax, other.CrateCapBonus, other.ItemLifeFrames, other.LootWave));
        }
        // WithHealth keeps them.
        MatchRules again = royale.WithHealth();
        Assert.Equal((royale.CrateDeck, royale.FirstBoxFrames, royale.BoxIntervalMin, royale.BoxIntervalMax, royale.CrateCapBonus, royale.CrateInRing, royale.ItemLifeFrames, royale.LootWave),
            (again.CrateDeck, again.FirstBoxFrames, again.BoxIntervalMin, again.BoxIntervalMax, again.CrateCapBonus, again.CrateInRing, again.ItemLifeFrames, again.LootWave));
        Assert.Equal(45, Simulation.CreateInitialState(royale, 2, 1).PropTimer);
    }

    [Fact]
    public void TheCapBonusAddsToTheCap()
    {
        Assert.Equal(8, Weapons.Cap(15));
        Assert.Equal(12, Weapons.Cap(15, 4));
        Assert.Equal(8, Weapons.Cap(2, 4));
        Assert.Equal(Weapons.Cap(6), Weapons.Cap(6, 0));
    }

    [Fact]
    public void TheDeckGivesEveryCrateWeaponOnceThenStartsAgainWithoutRepeatingTheLast()
    {
        int n = Weapons.CrateList.Length;
        Assert.True(n > 0 && n <= 128, "the deck's four words hold 128 weapons");
        foreach (ulong seed in new ulong[] { 1, 2, 99 })
        {
            MatchRules rules = Deck();
            GameState s = Simulation.CreateInitialState(rules, 2, seed);
            var seen = new HashSet<WeaponId>();
            WeaponId last = WeaponId.None;
            for (int i = 0; i < n; i++)
            {
                last = Pick(s, rules);
                Assert.True(seen.Add(last), $"seed {seed}: {last} came twice in one round (pick {i + 1})");
                Assert.Equal(i + 1, SeenCount(s));
            }
            Assert.Equal(n, seen.Count);
            WeaponId next = Pick(s, rules);
            Assert.NotEqual(last, next);
            Assert.Equal(1, SeenCount(s)); // a new round, with only the one just picked
        }
    }

    /// <summary>Pinned in both languages (test_royale_loot.gd has the same numbers).</summary>
    [Fact]
    public void TheDeckPicksTheSameWeaponsAsTheGdscriptPort()
    {
        MatchRules rules = Deck();
        GameState s = Simulation.CreateInitialState(rules, 2, 1);
        var picks = new int[6];
        for (int i = 0; i < picks.Length; i++) picks[i] = (int)Pick(s, rules);
        Assert.Equal(new[] { 55, 73, 97, 42, 41, 74 }, picks);
        Assert.Equal(new uint[] { 0, 4195072, 768, 1 }, new[] { (uint)s.CrateSeen0, (uint)s.CrateSeen1, (uint)s.CrateSeen2, (uint)s.CrateSeen3 });
    }

    [Fact]
    public void WithTheDeckOffThePickIsThePlainOne()
    {
        var rules = new MatchRules { Stage = TestStages.Wide, Weapons = true };
        GameState s = Simulation.CreateInitialState(rules, 2, 7);
        SimRandom twin = s.Random;
        WeaponId last = WeaponId.None;
        for (int i = 0; i < 300; i++)
        {
            WeaponId expected = Simulation.PickCrate(ref twin, Weapons.CrateList, last);
            last = Pick(s, rules);
            Assert.Equal(expected, last);
        }
        Assert.Equal((0, 0, 0, 0), (s.CrateSeen0, s.CrateSeen1, s.CrateSeen2, s.CrateSeen3));
    }

    [Fact]
    public void RoyaleBoxesLandInsideTheRing()
    {
        MatchRules rules = MatchRules.BattleRoyale(Big, 3);
        int dropped = 0;
        // While the ring closes, at its smallest (with the second loot wave) and when it closes to nothing.
        foreach (int start in new[] { rules.RingHoldFrames + 1500, rules.RingHoldFrames + rules.RingCloseFrames - 200,
                     rules.RingHoldFrames + rules.RingCloseFrames + rules.RingEndHoldFrames + 600 })
        {
            GameState s = Simulation.CreateInitialState(rules, 4, 11);
            s.Frame = start;
            var none = new Buttons[4];
            for (int f = 0; f < 700 && !s.MatchOver; f++)
            {
                var before = new PropKind[s.Props.Length];
                for (int i = 0; i < before.Length; i++) before[i] = s.Props[i].Kind;
                int frame = s.Frame;
                Simulation.Advance(s, rules, none);
                for (int i = 0; i < before.Length; i++)
                {
                    if (before[i] == PropKind.Box || s.Props[i].Kind != PropKind.Box) continue;
                    dropped++;
                    Fix half = Simulation.RingHalf(rules, frame);
                    if (half < Fix.FromRatio(1, 8)) continue; // no room left in the ring: anywhere, as before
                    Fix x = s.Props[i].Position.X;
                    Assert.True(Fix.Abs(x) <= half, $"a box at {x} outside the ring's {half} (frame {frame})");
                }
            }
        }
        Assert.True(dropped >= 10, $"only {dropped} boxes dropped");
    }

    [Fact]
    public void WithoutCratesInTheRingABoxCanLandOutsideIt()
    {
        MatchRules royale = MatchRules.BattleRoyale(Big, 3);
        var rules = new MatchRules
        {
            Stage = Big, Weapons = true, Stocks = 3, RingHoldFrames = royale.RingHoldFrames, RingCloseFrames = royale.RingCloseFrames,
        };
        bool outside = false;
        for (ulong seed = 1; seed < 40 && !outside; seed++)
        {
            GameState s = Simulation.CreateInitialState(rules, 2, seed);
            s.Frame = rules.RingHoldFrames + rules.RingCloseFrames;
            for (int i = 0; i < s.Props.Length; i++) s.Props[i] = default;
            s.PropTimer = 1;
            Simulation.Advance(s, rules, new Buttons[2]);
            foreach (Prop p in s.Props)
                if (p.Kind == PropKind.Box && Fix.Abs(p.Position.X) > Simulation.RingHalf(rules, s.Frame - 1)) outside = true;
        }
        Assert.True(outside, "the plain placement never left the ring");
    }

    [Fact]
    public void ALootWaveDropsBoxesWhenTheRingStartsToCloseAndAtItsSmallest()
    {
        MatchRules rules = MatchRules.BattleRoyale(Big, 3);
        int[] waves = { rules.RingHoldFrames, rules.RingHoldFrames + rules.RingCloseFrames };
        foreach (int frame in new[] { waves[0], waves[1], waves[0] + 1, waves[0] - 1 })
        {
            GameState s = Simulation.CreateInitialState(rules, 2, 3);
            s.Frame = frame;
            s.PropTimer = 1000;
            Simulation.Advance(s, rules, new Buttons[2]);
            int boxes = s.Props.Count(p => p.Kind == PropKind.Box);
            Assert.Equal(Array.IndexOf(waves, frame) >= 0 ? rules.LootWave : 0, boxes);
            Assert.Equal(999, s.PropTimer); // the wave leaves the timer alone
        }

        // Up to the cap only.
        GameState full = Simulation.CreateInitialState(rules, 2, 3);
        int cap = Weapons.Cap(2, rules.CrateCapBonus);
        for (int i = 0; i < cap - 1; i++)
            full.Props[i] = new Prop { Kind = PropKind.Box, Weapon = WeaponId.Belan, Supply = 3, Owner = -1, 
                Position = new FixVec2(Fix.FromInt(-10 + i), Fix.FromInt(10)) }; // up out of reach
        full.Frame = waves[0];
        full.PropTimer = 1000;
        Simulation.Advance(full, rules, new Buttons[2]);
        Assert.Equal(cap, full.Props.Count(p => p.Kind == PropKind.Box));
    }

    [Fact]
    public void AnUntouchedBoxVanishesAfterTheRulesItemLife()
    {
        foreach (MatchRules rules in new[] { MatchRules.BattleRoyale(TestStages.Wide, 3), new MatchRules { Stage = TestStages.Wide, Weapons = true } })
        {
            GameState s = Simulation.CreateInitialState(rules, 2, 3);
            s.PropTimer = 10_000;
            s.Props[0] = new Prop { Kind = PropKind.Box, Weapon = WeaponId.Belan, Supply = 3, Owner = -1, Grounded = true,
                Position = new FixVec2(Fix.FromInt(100), Fix.Zero), Timer = 478 };
            Simulation.Advance(s, rules, new Buttons[2]);
            Assert.Equal(PropKind.Box, s.Props[0].Kind);
            Simulation.Advance(s, rules, new Buttons[2]);
            Assert.Equal(rules.ItemLifeFrames == 480 ? PropKind.None : PropKind.Box, s.Props[0].Kind);
        }
    }

    [Fact]
    public void RollbackWithAHalfUsedDeckMatchesTheOriginalTimeline()
    {
        MatchRules rules = MatchRules.BattleRoyale(Big, 2, teams: new[] { 1, 1, 2, 2, 3, 3 });
        GameState s = Simulation.CreateInitialState(rules, 6, 21);
        // Half the deck already dropped, the top bit of the first word included.
        s.CrateSeen0 = -1;
        s.CrateSeen1 = 0x0F0F0F0F;
        s.Frame = rules.RingHoldFrames - 300; // the first loot wave comes in the replay
        var inputs = new Buttons[6];
        GameState? saved = null;
        var sums = new List<ulong>();
        for (int f = 0; f < 900 && !s.MatchOver; f++)
        {
            if (f == 100) saved = s.Clone();
            for (int p = 0; p < 6; p++) inputs[p] = SparringBot.Think(s, rules, p, CpuLevel.Hard);
            Simulation.Advance(s, rules, inputs);
            if (f >= 100) sums.Add(s.Checksum());
        }
        Assert.True(SeenCount(s) > 48, "the deck went on from where it was");
        Assert.True(SeenCount(s) < Weapons.CrateList.Length);

        GameState again = saved!.Clone();
        Assert.Equal(saved.Checksum(), again.Checksum());
        for (int i = 0; i < sums.Count; i++)
        {
            for (int p = 0; p < 6; p++) inputs[p] = SparringBot.Think(again, rules, p, CpuLevel.Hard);
            Simulation.Advance(again, rules, inputs);
            Assert.True(sums[i] == again.Checksum(), $"the replay differs {i + 1} frames after the save");
        }

        // The deck is part of the checksum.
        GameState other = saved.Clone();
        other.CrateSeen2 ^= 1;
        Assert.NotEqual(saved.Checksum(), other.Checksum());
    }
}
