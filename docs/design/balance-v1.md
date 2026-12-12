# Balance v1

A pass over the fist game after the December 2026 audit (findings combat-feel-1, 2, 8 and 11).
Both sims changed the same way: `Simulation.SIM_VERSION` / `SimVersion` 11, arena protocol 7, the
golden traces rewritten. No new mechanic: only numbers, the big level's spawn points and the CPU's
choice of attack.

## 1. What was wrong

Measured with Hard CPUs, fists only, one against one on 24 arenas (section 5 says how):

- **The jab was the kill move.** Its knockback growth (0.0030 a Josh) was the highest of any move,
  so from 51 Josh a 4-frame jab launched harder than the 16-frame side heavy. 106 of 112 KOs came
  from a jab, 85 of them ring-outs at about 70 Josh; only 22 KOs were the health bar running out.
- **Heavies had no job.** 45 of 1874 hits were heavies, nearly all of them punishes after a parry.
- **Battle royale started with a death at the edge.** The big level's first spawn slot was the far
  left one (x = -21, 4.2 m from the blast line), and offline that slot is the player. A CPU there
  was rung out 5.3 s into every 8-fighter match measured; in matches of 15 the first death came
  after 4.0 to 7.0 s, always from an end slot.
- **Guts came too late in a crowd.** It starts at 70 Josh and paid out 3 s later; in rooms 60% of
  the fighters who started one lived to get it.

## 2. Moves

| Move | Knockback growth before | Now |
|---|---|---|
| Jab | 0.0030 | 0.0010 |
| Neutral heavy | 0.00225 | 0.0028 |
| Side heavy | 0.0023 | 0.0032 |
| Down heavy | 0.0018 | 0.0024 |
| Up heavy, ground slam | 0.0022, 0.0021 | unchanged |

Everything else about the moves is as it was (`docs/design/combat-spec-v0.1.md` has the full
table and the KO table, both checked against the code by `SpecTests`). Every heavy now launches
harder than the jab at every Josh. A jab on a fighter at 94 Josh (one jab from 0 health) carries
them about 5 m; the side heavy rings a recovering fighter out from 1 m inside the graybox's edge
at 44 Josh (it was 61).

## 3. The CPU (`SparringBot`, both ports)

The smallest change that keeps CPUs getting ring-outs now that jabs don't:

- **Finisher thresholds.** At jab range, 1 attack in 3 is a heavy once the target is at 60 Josh (it
  was 70). New: from 40 Josh, 1 attack in 2 is a heavy when the target is within 8 m of the end of
  the main stage the hit would launch them towards.
- **The lunge.** Under the same conditions the CPU starts the side heavy from just past jab range
  (up to 2.2 m, the lunge's reach), but only at a target who can't get a jab in first: one in the
  air, in hitstun or in a dodge. It needs room for the lunge on the platform it stands on, and
  empty hands. A raw heavy at jab range mostly loses to the other fighter's jab; this is the one
  that lands.

Not done (the audit's wider list): the down heavy, the ground slam from above, fetching crates on
other platforms, and spreading targets in a crowd. They are a rewrite of the bot, not balance.

## 4. Spawns and Guts

- **Big level spawns.** Still 15 at y = 2, now 2.8 m apart (`x = -19.6 + 2.8 k`), filled from the
  middle out in mirrored pairs: `k = 7, 3, 11, 5, 9, 1, 13, 2, 12, 6, 8, 4, 10, 0, 14`. Fighter 0
  starts in the centre, the end slots are 5.6 m inside the blast line and are the last two used,
  and of 8 fighters nobody starts within 8 m of the blast line. Rooms of 9 or more get the same points.
- **Guts under health** (`MatchRules.with_health`, so every match in the game): still at 70 Josh,
  but the payout comes after 2 s (`HEALTH_GUTS_DELAY_FRAMES` 120), not 3 s. The audit proposed 50
  Josh and 2 s; measured, that paid out 86 to 93% of the time in rooms and battle royale, more
  than the 75% aimed for, and the delay alone gets there. Without health the delay is still 3 s.

## 5. Measured

Hard CPUs on both sides, 3 stocks, 100 health, on 24 arenas (fighter 1 starts a few frames late,
a different number each match, so the matches differ). "Before" is the tree at sim version 10.

| Fists, 1 v 1, 24 matches | Before | Now |
|---|---|---|
| KOs at 0 health | 22 | 58 |
| Ring-outs | 90 (85 by a jab, 5 by a heavy) | 52 (48 by a heavy, 4 by a jab) |
| Hits that were heavies | 45 of 1874 | 181 of 1993 |
| Josh at a ring-out, median | 72 | 74 |
| A stock lasts | 23.7 s | 22.0 s |
| The first stock falls at | 19.5 s | 18.3 s |
| A match lasts | 66.5 s (38 to 101) | 61.0 s (43 to 90) |
| Guts paid out | 67 of 90 | 92 of 110 |

Over 93 such matches the new numbers give 210 KOs at 0 health and 208 ring-outs (174 by a
heavy), a stock of 21.5 s and a match of 59.9 s. Matches are about 5 s shorter than before; no
setting tried (finisher at 70 Josh, softer heavies) moved that by more than 3 s, so it was left.

| | Before | Now |
|---|---|---|
| Battle royale, 8 on big Rooftops: first death | 5.3 s (6 of 6: the far-left slot) | 11.7 to 13.9 s |
| Battle royale, 15, six arenas: first death | 4.0 to 7.0 s | 7.0 to 7.4 s |
| Battle royale, 15: deaths within 5 s of the start | 7 in 6 matches | 0 |
| Room of 4, weapons, 3 min: KOs at 0 health / ring-outs | 23 / 112 | 55 / 97 |
| Room of 4: a stock lasts | 18.6 s | 17.1 s |
| Guts paid out: room of 4 | 52 of 86 | 87 of 117 |
| Guts paid out: battle royale of 8 | 22 of 34 | 40 of 48 |
| Guts paid out: battle royale of 15 | 44 of 63 | 57 of 86 |
| Guts paid out: 1 v 1 with weapons | 38 of 57 | 52 of 64 |

Battle royale CPUs think on alternate frames, as they do offline.

## 6. Tests

- C#: `BalanceTests`; in `SparringBotTests` the finisher test (rewritten) and the lunge test; in
  `HealthTests` the Guts delay; in `StageScalingTests` the spawns; `SpecTests` against the spec's
  tables. The `big_room_props_15p` golden trace has a new seed (76), so it still fills the prop table.
- GDScript: `client/tests/test_balance.gd`, the twins of all of them.
