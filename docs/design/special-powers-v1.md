# Special powers v1: pick up and throw

**Status: built, 2026-12-25, not released.** The rules (section 1) are in both sims, `SIM_VERSION`
16; rooms carry them (room protocol 13, section 2); the pictures, the button, the MASH! prompt and
the sounds (sections 3 and 4) are in the client. The build notes at the end of section 1 (rules)
and in section 4.1 (everything else) say what was decided while building and what is left. Powers
are on in practice, offline battle royale and rooms; never in 1v1 duels. The art is from the pack
`round-brawler-v11` (the four `special_*` clips of `veer` and `dewashish`, `shared/anim/held.json`
and `thrown.json`, the two `<id>-throw` effects), imported into `client/assets`.

Revised the same day after the review of the v11 import: mashing can no longer beat an immediate
throw (1.5), the throw's release point is clamped and Veer's numbers are marked as not final (1.6),
statuses and Guts on a held fighter are spelled out (1.5, 1.6), mixed fighters and 1v1 duels are
covered (1.1), and the version numbers follow the import (1.8).

Revised again after two reviews of the build (section 7 lists every point): a thrower hit out of
the grab drops the held fighter in place (1.7), the throws launch less on a fresh fighter and more
on a hurt one (1.6), a boomerang is not caught mid-grab (1.7), and the tags and the MASH! prompt
were put right (4.1). Still `SIM_VERSION` 16 and room protocol 13: neither has been released.

The first special power belongs to the two strongmen. **Veer and Dewashish grab an opponent, lift
them overhead, carry them and throw them out.** Veer throws flat and fast; Dewashish throws on a
high arc. The other six fighters get their powers in a later note; the state and the button below
are meant to serve those too.

## 1. Rules (both sims, `SIM_VERSION` 16)

### 1.1 Who has it

New `MatchRules` field `powers: PackedInt32Array`, one per fighter index, in the fingerprint, as
`signatures` is: `0` none, `1` the press throw (Veer), `2` the hammer throw (Dewashish).
`Powers.for_fighter(id)` (new, both languages, beside `Weapons.signature_for`) gives it from the
fighter's id. Empty or all 0: nothing below runs, so a match without the two plays as it does now.

**Mixed fighters** (`mix.<head>.<hands>.<feet>.<moves>.<name>`): the power follows the **moves**
piece, not the head. The `special_*` clips are part of a fighter's moves, so a mixed fighter with
Veer's moves has the clips and the power, and one with only Veer's head has neither. (Signatures
follow the head, through `ArtLibrary.look` and `ArenaLimits.Look`; powers need their own
`ArtLibrary.moves_of(id)` and a C# twin.) As a guard the painter falls back to `side_heavy` for a
missing reach or throw clip and to `idle` and `run_loop` for a missing lift or carry. When this is
built, `docs/design/character-creator.md` and `docs/tech/web-client.md` stop saying that every
fighter has the same moves: all share the same moves and numbers except for the power.

**1v1 online duels have no powers in v1.** `OnlineSession` peers do not tell each other their
fighter (`online_session.gd`: "peers don't swap fighters yet", which is why duels have no
signature bonus either), so neither side can work `powers` out. Duels leave it empty. Giving duels
powers means putting the fighter id in the HELLO, which is a later change with its own
`NetProtocol` bump (1.8).

### 1.2 The button

The power uses the **Throw button** (`Buttons.DROP_WEAPON`), which today does nothing in empty
hands. No new input bit, key or touch button.

| | Empty-handed, power ready | Carrying someone | Holding a weapon |
| --- | --- | --- | --- |
| Throw (U, V solo, numpad 4, pad LB, touch Throw) | grab | throw them | throws the weapon, as now |

So a strongman must be rid of their weapon before they can grab. On touch the Throw button is
shown for these two whenever they are unarmed, labelled **Grab**, then **Throw** while carrying,
with the cooldown wedge Dodge has. `Buttons.GRAB` (bit 8) stays unused, kept for a later power.

### 1.3 The four stages

The thrower's action is a new `Action.GRAB`; `grab_phase` says which stage, `action_frame` counts
inside it. The frame counts are the clips'.

| Phase | Frames | What the sim does |
| --- | --- | --- |
| 1 reach | 36 | Started on the ground only, by a fresh press, with `power_cooldown == 0`, not blind (bucket), not hands-tied. Steering locks as in an attack. The grab box is out on frames 10 and 11. Nothing caught: the rest is the miss, and the thrower can be hit all through it. |
| 2 lift | 20 | Starts the frame the grab connects. The thrower stands still. The held fighter moves from in front to overhead. |
| 3 carry | until thrown or free | Walks at **60 %** of run speed (`13/100 x 60/100` m a frame, about 4.7 m/s; halved again if slowed, 0 if rooted), can turn, cannot jump, dodge, attack or pick anything up. |
| 4 throw | 34 | Started by a fresh Throw, Light or Heavy press in phase 3 (a direction held on that frame turns the thrower first). Stands still. The held fighter is released on frame 12; the last 22 frames are follow-through, open to hits. |

**The grab box**, from the thrower's feet, facing forward: 1/5 m to 13/10 m ahead, 1/5 m to 8/5 m
up (the jab's is 1/5 to 11/10). It catches the first fighter, lowest index first, whose hurtbox it
overlaps and who can be grabbed (1.4). A grab does no damage. On the connect both freeze 4 frames
of hit-stop.

A fighter who is out or waiting to respawn (`ELIMINATED`, `RESPAWNING`) cannot be grabbed. One
who has just come back can, from their first frame: there is no respawn protection against hits
today either, only the hidden second wind.

`power_cooldown` is set to **180 frames (3 s)** when the grab ends, however it ends (a miss runs
out, the throw's last frame, a drop, a break-out). It counts down in `_tick_timers`.

### 1.4 Who can be grabbed

Yes: any active opponent the box overlaps, on the ground or in the air, standing, attacking, in
hitstun, stunned, frozen, rooted, slipping, under a bucket, glued, or guarding (the Parat's tray
does not stop a grab: a grab beats a guard).

No: an ally (`Simulation.allies`: yourself or a teammate); a fighter in a dodge's intangible
frames (the grab just misses: no parry stun, the miss is the price); one with Guts armor
(`armor_frames > 0`); one already held, carrying someone or riding the Bowling Ball; one with
`grab_immune > 0` (1.6).

Two strongmen who connect on each other in one frame: the lower index wins; a fighter caught this
frame grabs nobody. Being grabbed ends the victim's attack, dodge, root, stun, freeze and glue
strand (`_end_hold`, `_unstick`); poison, slow, mark and a bucket stay on.

### 1.5 The held fighter

The victim's action is a new `Action.HELD`. They do not move by themselves, take no gravity, and
their buttons do one thing: **mash to escape**.

- On the connect `grip_frames = 90 + josh` (1.5 s on a fresh fighter, 3.15 s at 99).
- It counts down by 1 a frame (not in hit-stop), through the lift and the carry. It **stops when
  the throw starts**: a throw that has begun always comes out.
- **Mashing counts only in the carry (phase 3), never in the lift.** There, a frame with a fresh
  press of Light, Heavy or Jump takes **12 frames** off (the Anvil's mash is 12; several buttons
  pressed on one frame count once, as in the existing mash rule).
- **A Throw, Light or Heavy press by the thrower during the lift is remembered** and starts the
  throw on the first carry frame.
- At 0 they break free: a small hop (`vel_y = 3/20`), idle, `grab_immune = 90`; the thrower is
  stunned for 24 frames (a plain stun, no weapon) and the cooldown starts.

Why the lift is closed to mashing: the existing mash rule takes one count on any frame with a fresh
press, so a victim rolling three buttons can take 12 off every frame, and a fast single finger
(15 presses a second) 16 every 4 frames. With mashing open from the connect, a fresh victim's 90
frames would be gone in about 7 frames (rolling) or 23 (fast), before the 32 frames of lift plus
release, and the thrower would be stunned instead. With the lift closed, `grip_frames` is still
70 + josh when the carry starts, so **a thrower who presses during the lift always gets the throw**.

What mashing buys is a shorter carry (carry speed 0.078 m a frame):

| Victim | Fresh (0) | At 60 damage | At 99 |
| --- | --- | --- | --- |
| Does not mash | 70 frames, 5.5 m | 130 frames, 10.1 m | 169 frames, 13.2 m |
| Six presses a second | about 32 frames, 2.5 m | about 59 frames, 4.6 m | about 77 frames, 6.0 m |
| Fifteen presses a second | about 18 frames, 1.4 m | about 33 frames, 2.5 m | about 42 frames, 3.3 m |
| Rolls three buttons (a press every frame) | 6 frames, 0.4 m | 10 frames, 0.8 m | 13 frames, 1.0 m |

These are arithmetic from the rule, not measured. The last row is the reason for question 2b in
section 6.

**Statuses while held.** A held fighter is not on the ground (`grounded` is false from the
connect), so no hold takes on them: a hit that would root, stun, slip, freeze or bucket-daze is an
ordinary hit, as it already is on anyone in the air (`_apply_effect`), and like any hit with
knockback it knocks them out of the hands (1.7). Poison, burn, slow, mark, disarm and a bucket
are added as usual and break nothing by themselves; it is the hit's knockback, if it has any,
that ends the grab. Statuses the victim had when grabbed
are handled in 1.4.

**Guts while held.** A held fighter whose Guts armor comes on in the hands (the timer was already
running) keeps their Josh rules: hits on them add Josh and do not knock them out of the hands,
since armor blocks knockback. The throw itself is in 1.6.

Naming: the counter is `grip_frames` and the pass is `_grabs`, because "hold" in the sim already
means a root, stun, freeze or slip (`_end_hold`, `HOLD_IMMUNE_FRAMES`). The victim's action stays
`HELD`, after the shared `held` clip.

Where they are, set every frame from the thrower in a new pass `_grabs` (after `_resolve_hits`,
runs with or without weapons): `x = thrower.x + facing x hx`, `y = thrower.y + hy`. In the lift
`(hx, hy)` goes in a straight line from `(3/2, 0)` to `(0, 13/5)` over the 20 frames (integer
steps); in the carry and the throw's wind-up it is `(0, 13/5)`: feet 2.6 m above the thrower's
feet, which is the clips' `hold` point (286 art px up, 72 px to a metre, less half a body). The
picture follows the `hold` track, not these numbers (section 4).

Each frame held, `last_hit_by` is the thrower and `last_hit_timer` is refilled, so whatever
knocks the victim out while held, or just after, credits the thrower.

### 1.6 The throw

On the release frame the victim is placed ahead of the thrower, takes the throw's damage as a
soft hit through `_land_hit` (so rage, mark, the second wind, Guts, the KO credit and the record
all work as for any hit; weapon 0, fists), and is then launched by the throw's own numbers.

**The launch is a release, not a hit's knockback, so Guts armor does not stop it.** `_land_hit`
returns early for an armored fighter, and for a soft hit, before any knockback; the launch below
is done by `_grabs` after it, armor or not. A fighter whose armor came on in the hands is still
thrown, takes the throw's damage as Josh, and flies with `hitstun_frames = 0` (armor keeps their
footing: they can act at once in the air). Otherwise an armored fighter could never be let go.

**The release point is clamped.** Its x is never past the end of the platform the thrower stands
on, and never closer than 1/2 m to the blast zone's side. Unclamped, Veer's point (11/4 m ahead)
is beyond the blast line (1.2 m past the floor's end) whenever Veer stands within 1.55 m of the
end: a KO by placement, with no launch at all.

`kb = base + growth x josh` (josh after the damage), `vel = (kb x launch_x x facing, kb x launch_y)`,
`hitstun_frames = stun + josh / stun_div`, `thrown_by = thrower + 1`, `grab_immune = 90`, air jump,
air dodge and recovery given back. **Rage does not scale the launch**, only the damage: a throw's
distance should be something both players can read.

| | Veer: the press | Dewashish: the hammer |
| --- | --- | --- |
| Damage | 8 | 12 |
| `base` | 7/100 (0.07) | 3/25 (0.12) |
| `growth` | 52/10000 | 55/10000 |
| Angle | 15 degrees: `9659/10000`, `2588/10000` | 65 degrees: `4226/10000`, `9063/10000` |
| `stun`, `stun_div` | 8, 3 (8 frames at 0, 30 at 60 damage, 43 at 99) | 16, 2 (22 frames at 0, 52 at 60, 71 at 99) |
| Released at (ahead, up), before the clamp | 11/4 m, 4/5 m | 2 m, 7/2 m |

These are final for v1 (`Powers` in both sims; `SpecialPowerTests.TheThrowNumbersAreTheSpecs`
holds them). For scale: the side heavy is 0.156 + 0.0032 a point at 30 degrees with 12 + josh/8
frames of hitstun; the Sledgehammer 0.23 + 0.0031. On a fresh fighter Veer's throw launches a
little over half as hard as a side heavy and Dewashish's about as hard; Veer's catches up at about
40 damage, and both are harder from there, flatter (Veer) or higher (Dewashish).

**What was tuned, and why.** The rule tuned to: **a fresh fighter (0 damage) who steers back and
uses their air jump is rung out only by a throw from about 2 m of the floor's end; from the middle
a throw rings out from about 60 damage.** Two rounds:

1. The draft's hitstun (Veer 24 + josh/4, Dewashish 36 + josh/4) rang a fresh fighter out from far
   too much of the floor (Dewashish from 5.5 m, measured; Veer 6.75 m on paper). Hitstun that
   starts low and grows with damage (8 + josh/3, 16 + josh/2) brought the *release point* to
   within 2 m of the end, but the *thrower* still stood 4.75 m (Veer) or 3.75 m (Dewashish) from
   it: 30 % and 23 % of a 32 m floor, and on the big level the outermost spawn points (4.6 m from
   the end) were inside it, so a strongman waiting there rang a fresh fighter out as they landed.
2. So the launch was changed too (the review's finding): less `base`, more `growth` (the draft had
   0.16 and 0.22 with 0.0036 for both). A fresh fighter now flies about 4 m, not 6; a hurt one
   further than before. The thrower must stand within **3.0 m (Veer) or 2.75 m (Dewashish)** of
   the end to ring out a fresh fighter who steers, 4.25 m and 3.75 m for one who does nothing:
   outside every spawn point (the nearest is 4.6 m from an end). From the middle Veer's throw rings
   out from 57 damage, as question 7 asks.

**Why not 2 m from the thrower.** The blast line is only 1.2 m past the floor's end, and Veer lets
go 2.75 m ahead of where they stand (the clip's hands; the picture follows them), so a Veer 2.75 m
from the end already lets go at the very end of the floor. At 3.0 m the release point is 0.25 m
inside it. Going lower means a throw that drops a fresh fighter at the thrower's feet, or a release
point that leaves the hands in the picture. 3 m by the thrower, with the release point at the
floor's end, is what "about 2 m" comes to; if the owner wants it lower still, the next step is to
pull `RELEASE_AHEAD` in and redraw the clip's last frames.

**Measured in the sim** by `tools/measure_throws.gd` (about 10 s):
`godot --headless --path client -s ../tools/measure_throws.gd [-- <arena id> ...]`. Match rules
(health 100, no weapons or hazards, Guts off), the thrower throwing outward on the first carry
frame, the victim's damage before the throw. "Limp" presses nothing; "steers" holds back towards
the stage once out of hitstun and air-jumps when falling; "CPU" is the Hard bot's recovery.
Distances are the thrower's from the floor's end, with the release point's in brackets (Veer's is
2.75 m ahead of them, Dewashish's 2 m).

Rookie Rooftops and Iron Terrace (floor 32 m, blast line 1.2 m past its end; the two agree on
every ring-out figure):

| Throw, victim | Rung out at 0 when the thrower is within | At 30 | At 60 and 90 | From the middle at 0 / 30 / 60 / 90 | Rung out from the middle from |
| --- | --- | --- | --- | --- | --- |
| Veer, limp | 4.25 m (1.5 m) | 9.5 m (6.75 m) | anywhere | lands 4.3 m away / 9.6 m / out / out | 55 damage |
| Veer, steers | 3.0 m (0.25 m) | 9.75 m (7.0 m) | anywhere | 0.8 m / 9.4 m / out / out | 57 |
| Veer, CPU | 3.0 m (0.25 m) | 8.0 m (5.25 m) | anywhere | 4.3 m / 8.2 m / 14.9 m / out | 64 |
| Dewashish, limp | 3.75 m (1.75 m) | 8.5 m (6.5 m) | anywhere | 4.0 m / 8.5 m / 15.6 m / out | 62 |
| Dewashish, steers | 2.75 m (0.75 m) | 7.25 m (5.25 m) | anywhere | 1.6 m / 6.4 m / 11.1 m / out | 66 |
| Dewashish, CPU | 2.75 m (0.75 m) | 7.25 m (5.25 m) | anywhere | 2.6 m / 8.5 m / 13.3 m / out | 66 |

("Anywhere" is every spot tried, out to 12 m from the end. A victim who steers can land nearer
than a limp one because they turn back in the air. The "from the middle" landings are Rookie
Rooftops'; Iron Terrace's differ by up to 1.6 m where a platform is in the way.)

The big Rookie Rooftops (floor 40 m): the distances from the end are the same; from the middle
the end is 4 m further, so a throw rings out from 66 (Veer, limp), 69 (Veer, steers), 76 (Veer,
CPU or Dewashish, limp) and 79 damage (Dewashish, steers or CPU).

So a fresh fighter is safe unless the strongman has carried them to within about 3 m of the end
(4 m if they do nothing); near an end Veer's flat throw is the surer one, and from 60 damage
either throw from the middle of a normal level is a ring-out, or nearly. With health on, a throw
also finishes anyone with 8 (Veer) or 12 (Dewashish) health or less, in the hands.

If a placed wall stands between the thrower and the release point (`wall_between`), the victim is
released straight above the thrower instead (ahead = 0).

With health (every match played today): a throw whose damage takes the victim to 0 health knocks
them out in the thrower's hands, as any hit would, and the thrower gets the KO. So a throw always
finishes a fighter with 8 (or 12) health or less.

### 1.7 When it goes wrong

One rule covers every case, checked in `_grabs` each frame for each pair:

- **The thrower is no longer in `Action.GRAB`** (launched by a hit, stunned, frozen, flattened,
  bucketed and dazed, knocked out) or **is off the ground** in the lift, carry or wind-up (walked
  off an edge, a launch pad went off under them): the victim is dropped. They become idle where
  they are, `grab_immune = 90`, jumps given back. The cooldown starts. **A thrower knocked out of
  the grab drops them with no velocity at all**: the hit's knockback is the thrower's alone. (As
  first built the held fighter took it too, so a teammate's rescue hit on a badly hurt thrower
  near an edge rang out the fighter being rescued, and gave the thrower the KO.) Only a thrower
  who is still grabbing and has left the ground (walked off, a launch pad) passes their velocity on.
- **The victim is no longer in `Action.HELD`** (someone hit them with knockback, or they are out):
  the thrower goes idle and the cooldown starts. A hit on a held fighter is an ordinary hit: it
  knocks them out of the hands. Anyone who is not their ally can do it, the thrower's teammates too.
  Only knockback and a KO do this. A status cannot: no root, stun, slip or freeze takes on a held
  fighter (1.5), so nothing but `_grabs` and a knockback hit ever changes their action.
- Soft hits and poison ticks on either do damage and break nothing. Nor does a hit on a held
  fighter in Guts armor (1.5).
- **Statuses on the thrower.** A stun, slip, freeze or bucket daze changes the thrower's action
  and so drops the victim (the line above). A root, slow, bucket without the daze, poison or mark
  does not: a rooted thrower stands still and can still throw.
- **Hazards.** A hitter hits either (and so breaks the grab). A pusher moves the thrower and the
  victim follows. Launch pads and pushers skip a held fighter. A launch pad under the thrower
  lifts them off the ground and so drops the victim.
- **The ring.** Each takes ring damage by their own position (the same x). A held fighter rung
  out there is the thrower's KO.
- **Weapons.** The thrower is unarmed (1.2) and picks nothing up while in `Action.GRAB`. The victim
  keeps their weapon and supply, cannot use it while held, and picks nothing up. A Boomerang
  coming back flies past its thrower while they are grabbing or held, as it does past a full hand.
- **Teams.** Teammates cannot be grabbed. To save a held teammate, hit the thrower.
- **KO or respawn of either**: `clear_statuses()` clears the link fields below.

### 1.8 State

New `Fighter` fields, all ints, appended in this order to the fields, `copy_from()`, `add_to()`
(the checksum) and `clear_statuses()`, in both sims (`Fighter.cs` stays a plain value type):

| Field | Meaning |
| --- | --- |
| `power_cooldown` | frames until the power can be used again |
| `grab_phase` | 0 none, 1 reach, 2 lift, 3 carry, 4 throw (while the action is `GRAB`) |
| `holding` | 1 + the fighter in this one's hands, or 0 |
| `held_by` | 1 + the fighter holding this one, or 0 |
| `grip_frames` | on the victim: frames left before they break free |
| `grab_immune` | frames in which this fighter cannot be grabbed |
| `thrown_by` | 1 + who threw them, while the throw's hitstun lasts (for the picture); 0 after, or on any other hit |

All seven are cleared on that fighter's own spawn and KO; a pair's links are also cleared by
`_grabs` when it breaks (1.7). Two new `Action` values, `GRAB` and `HELD`, added at the end of the
enum so the existing numbers do not move. No new `GameState` or `Prop` fields.

Versions (the v11 art import already took `SIM_VERSION` 15 and room protocol 12):
`Simulation.SIM_VERSION` 15 to 16 (both sims). The room protocol (`RoomSession.PROTOCOL_VERSION`,
`ArenaProtocol.ProtocolVersion`, with `MinProtocolVersion` and `RoyaleProtocolVersion`) 12 to 13:
each fighter's block grows from 37 to 41 bytes: `grab_phase` and a thrown flag in one byte, the
link as a signed byte, `power_cooldown` (at most 180), and `grip_frames` **halved**
(`(grip_frames + 1) / 2`). Halved because `grip_frames` is 90 + josh: at most 190 with health on,
which fits a byte, but up to 390 with health off (`max_josh` 300), which does not; the mash ring on
screen needs no finer step. The start message is unchanged, both ends work `powers` out from the
fighter ids (to confirm when building: that the room's start message gives every seat's fighter
id, the whole `mix.` string included, to both). `NetProtocol.VERSION` stays 2: duels have no
powers (1.1) and the HELLO's fingerprint already carries the sim version, so an old and a new
client refuse each other. All goldens rewritten.

### 1.9 The CPU

`SparringBot`, both languages, still a pure function of the state.

- **Grabbing.** Unarmed, on the ground, cooldown 0, an opponent in the grab box who is not dodging
  or armored: it presses Throw instead of attacking when the opponent has 30 damage or more, or the
  bot is within 8 m of the floor's end; 1 time in 6, 3 and 2 by level (Easy, Normal, Hard).
- **Carrying.** Walks to the nearer end of the floor it stands on (in a royale, the nearer of that
  and the ring's edge), stops 1 m short of the end, and throws outward once within 5 m of it (Veer)
  or 4 m (Dewashish), or when `grip_frames` is 20 or less. These were where the first numbers rang out a
  fresh fighter who steers; with the final ones (1.6) that takes 3 m, so from 5 or 4 m the bot's
  throw rings out a fighter with about 10 damage or more, and it grabs mostly at 30 or more. Left
  as they are: the bot is not meant to play the power perfectly.
- The bot thinks exactly as often as before: the new branches are inside `think`, which is still
  called once a frame per CPU, and a bot whose rules have no powers takes none of them (the old
  bot traces replay with the same inputs).
- **Held.** In the carry, a fresh Light press every 20, 12 and 8 frames by level
  (`(frame + index) % n == 0`).

### 1.10 Tests

Twins in C# and GDScript (`test_special_powers.gd`, `SpecialPowerTests.cs`):

- Unit: only a fighter with a power grabs, and an armed one throws the weapon instead; the box's
  reach (caught at 1.6 m between centres, missed at 1.8) and frames (10 and 11 only); a miss runs 36
  frames and starts the cooldown; each "no" of 1.4; the lower index wins a double grab; the lift's
  positions at frames 0, 10 and 20; carry speed, and no jump, dodge or pickup; `grip_frames` is
  90 + josh, drops 12 a press in the carry and nothing in the lift, stops in the throw; a victim
  with a fresh press on every frame from the connect is still thrown when the thrower pressed in
  the lift; a break-out stuns the thrower 24; the release on frame 12 with each thrower's place,
  damage, velocity and hitstun; the release point's clamp at a platform's end and at the blast
  line; the wall case; rage scales the damage, not the launch; a throw at 8 health knocks out with
  credit; a stun, freeze or root weapon on a held fighter is an ordinary hit; an armored held
  fighter is not knocked out of the hands and is still thrown; a fighter waiting to respawn is not
  grabbed; a mixed fighter's power follows its moves piece; a duel's rules have no powers; every
  line of 1.7; the ring; KO credit after a throw off the edge; the bot grabs, carries to the edge,
  throws, and mashes.
- Spec: the table in 1.6 equals the code's numbers (as `SpecTests` does for moves).
- Determinism: `test_state_coverage.gd` and `ChecksumAndCloneCoverEveryFighterField` cover the
  seven fields; the same inputs twice give the same checksums through a whole grab.
- Rollback: save before the reach; run through connect, mashing, carry, throw and landing;
  restore and rerun: the same checksum every frame. Again from mid-carry and from the release frame.
- Goldens: all rewritten (every old trace has the same inputs and plays the same; only the
  checksums moved, because seven more ints are hashed per fighter); four new traces with powers:
  `powers_bots_4p` (four CPUs, fists), `powers_random_4p` (shaped random buttons: grabs, throws
  from a press in the lift, break-outs, held fighters knocked out of the hands, misses),
  `powers_room_bots_6p` (room rules, weapons, hazards) and `powers_royale_bots_6p` (teams, a ring).
- Rooms (built with the wire bytes): `room_e2e.gd` has a Veer in the room who walks up to
  someone and grabs them, read from the guest's frames; `ArenaPowerTests.cs` and
  `test_protocol.gd` pack and read the new bytes, `grip_frames` at 390 included, and both decode
  the one shared frame.
- Outside the sim: `client/tests/test_special_power_view.gd` (the hold point against the sim's
  release and carry points, the four clips at the sim's frame, a mixed fighter, the Throw button,
  the sounds, the mash through the input filter).

### 1.11 Build notes (2026-12-25)

Built as written above, in `client/sim` (`powers.gd`, `simulation.gd`, `fighter.gd`,
`match_rules.gd`, `sparring_bot.gd`) and `src/Rangbaazi.Sim` (`Powers.cs`, `SimulationPowers.cs`,
`Simulation.cs`, `SimulationWeapons.cs`, `Fighter.cs`, `Diagnostics/SparringBot.cs`). Decided
while building, where this note was silent:

- **The remembered press** of the lift is kept in the thrower's `attack_connected` (no new field).
  The throw then starts on the very frame the lift ends: `grab_phase` goes from 2 to 4 and is
  never 3, so there is no carry frame to mash in.
- **Order in a frame.** Each fighter's own update only counts: the thrower's frames, the held
  fighter's grip. Everything between the two (connect, placing, break-out, drop, release) is the
  one pass `_grabs`, after `_resolve_hits`, pairs first and new connects last. The grip does not
  count down in the 4 frames of hit-stop, nor once the throw has started.
- **A mash counts when the held fighter's own update sees the thrower in the carry.** A held
  fighter with a lower index than their thrower is updated first, so their first carry frame to
  mash in is one frame later than for a higher index. One frame of 12 at most; left as it is.
- **A wall between the thrower and the target stops a grab**, as it stops a swing.
- **Held and released fighters are never placed nearer than 1/2 m to the blast zone's sides or
  its top**, so the lift's first point (1.5 m ahead) cannot knock anyone out by placing either.
- **No walking off an edge while carrying** is the rule of 1.7 as written: the carrier is not
  stopped at the edge; the moment they are off the ground the victim is dropped and the grab is
  over. The CPU stops 1 m short.
- **Being grabbed** also undoes a glue strand (a shuttle's tie stays, as a bucket does), costs a
  dodging fighter their dodge cooldown, and ends a reach of their own, with its cooldown.
- **A pusher** moves the thrower after the pair is placed, so on screen the held fighter trails
  the thrower by that frame's push (0.07 m). They are skipped by the pusher themselves.
- **`thrown_by`** is cleared when the throw's hitstun ends, by any hit with knockback, a stun, a
  ride, and a KO. A fighter thrown in Guts armor has no hitstun and so never has it set.
- **Loose weapons** are picked up by neither while the action is `GRAB` or `HELD`.
- **Fingerprint.** `powers` is hashed after `teams` in `MatchRules.fingerprint()` (its length,
  then each); in C# `MatchFingerprint` walks every `MatchRules` property, so it is in there too.
- **Where powers are on.** Offline practice and offline battle royale set `rules.powers` from
  `Powers.for_fighter(id)` (`client/game/main.gd`). The relay does not (`ArenaRoom` builds its
  rules without them), so rooms play as before until the wire bytes of 1.8 are built: then
  `MatchRules.Room` / `BattleRoyale` take a `powers` list, and the copy of the rules in
  `ArenaRoom` must carry `Powers` too. 1v1 duels never set them.
- **`MatchRules.power_of`** gives no power for a number that is not one (below 1 or above 2), so
  a bad list can never index past the throw tables.
- **Built after these notes** (section 4.1): the room protocol 13 bytes and the relay's powers,
  the pictures, the touch button, the sounds and the room tests of 1.10. The "Where powers are
  on" note above is from before that: the relay now sets them.

## 2. Rooms and offline

No new room option: the power comes with the fighter. The server works `powers` out from each
seat's fighter id, as it does signatures (`ArenaRoom.Start`: `Powers.ForFighter`, a mixed
fighter's by its moves piece; the shortened test match keeps them). The client does the same from
the start message's fighter ids (`RoomSession.powers_of`), which carry the whole `mix.` string.
Offline and battle royale the same.

Each fighter's block of a STATE frame is 41 bytes (was 37), room protocol 13, with the minimum
and the battle royale minimum at 13 too (an older client is refused with `old_client`):

| Byte | What |
| --- | --- |
| 37 | bits 0 to 2 `grab_phase` (0 to 4); bit 3 set while `thrown_by` is not 0 |
| 38 | signed: 1 + the fighter in the hands, or minus (1 + the fighter holding this one), or 0 |
| 39 | `power_cooldown` (0 to 180) |
| 40 | `(grip_frames + 1) / 2` |

The client fills `grab_phase`, `holding`, `held_by`, `power_cooldown` and `grip_frames` (doubled,
so within one frame of the server's); `thrown_by` is 1 or 0 there, a flag (who threw is found for
the effect from the fighter on its throw's release frame); `grab_immune` is not sent (nothing
draws it). A frame with a stage past 4, a link to a fighter who isn't there, or to itself, is
refused like any bad frame.

## 3. Sounds

None came with the pack. Until a sound pack has them, existing ones stand in
(`SoundDirector._watch_power`): the fighter's swing, pitched low, on the reach; the pickup click
on a thud for the connect and a low whoosh for the lift; a quiet landing thud on each carry step
(every 20 frames while walking); the fighter's swing lower still on the throw, then the hit and
the launch whoosh any launch has; a pop and a boing when the held fighter breaks free (in place
of the parry's ring a plain stun has); a tick for the held player's own mash presses that counted. Wanted later: a catch, a lift grunt, a wriggle
squeak for a mash press, a break-free pop, a whistle for the flight.

## 4. On screen (presentation only)

- **Imported already** (v11 import, 2026-12-25): the `special_*` clips with their `hold` track are
  in `client/assets/characters/veer` and `dewashish` (`clips.json`), `held` and `thrown` in
  `assets/shared/clips.json`, the effects in `assets/effects/veer-throw.wbin` and
  `dewashish-throw.wbin`.
- **The thrower**: `FighterPainter` plays the four clips by `grab_phase` and `action_frame`. The
  carry loop follows distance walked and stands on frame 0 when still.
- **The held fighter** is drawn not at their sim position but at the thrower's `hold` point (art
  px from the thrower's feet, mirrored by facing, 72 px a metre), turned by the track's rotation,
  in front of the thrower, playing the shared `held` clip with the dizzy face. Over the connect's 4
  frames of hit-stop they slide from where they stood to it.
- **Mash prompt**: the two chevrons a mash hold already shows, and a ring that empties with
  `grip_frames`. Shown from the first carry frame, not in the lift, when mashing does nothing.
- **After the release**: the victim plays `thrown` (hurt face) while `thrown_by != 0`, in place of
  the usual tumble; the `<id>-throw` effect bursts at the front hand on the release frame.
- **Touch and help**: the Throw button's label and cooldown (1.2); a callout the first time a
  player is a strongman ("Get close, press Grab") and the first time held ("Mash Kick to break free").

### 4.1 Build notes (2026-12-25): rooms, pictures, button, sounds

Built as written in sections 2 to 4, with these decisions where they were silent or turned out
otherwise:

- **The hold track gives the middle of the held body, not the feet.** `held` and `thrown` are
  authored about the body's middle, so both are drawn with their origin 98 art px above where the
  feet would be (`FighterPainter.BODY_ORIGIN`: the carry's hold point is 286 px up and the sim
  holds the feet 2.6 m up). With that the art's hold point and the sim's place agree to a few
  centimetres in the carry and at both release points (a test checks all three); in the lift the
  art reaches further ahead (2.5 m) than the sim's line (1.5 m), which only the picture shows.
- **The slide** into the hands takes 6 frames from the connect (its 4 of hit-stop and 2 more).
- **The held fighter is drawn with their holder**, just after them, so they are in front and in
  the hands whatever the two fighters' order; their shadow ring is drawn by the holder, under
  both bodies. A held fighter's tag sits just above their grip ring; their holder's goes over
  it, always in that order (`ArenaView.stack_carry_tags`), rising with the held fighter through
  the lift. A held fighter whose holder is hidden in a cloud from this screen is drawn where the
  sim has them; one who is hidden themselves is not drawn at all (no body, tag, disc or ring),
  though their holder is.
- **`thrown` is shown past the throw's hitstun**: until the fighter lands, is hit again or does
  something of their own (a jump, an attack, a dodge). The hitstun is 8 frames on a fresh fighter,
  too short for the tumble to read. They face the way they fly; the first 3 frames flash white.
  The usual hit pose, tumble and (on those first frames) launch trail are off for them.
- **The carry loop** moves by the ground covered, at the loop's own stride; a carrier who stops
  walks the loop on, 2 frames a frame, to frame 0 and stands there.
- **The release burst** is `<id>-throw` at the middle of the released body (2.6 m across at its
  biggest, 18 frames), by the fighter's moves, so a mixed fighter with Veer's moves has Veer's;
  with it a shake along the throw (7 px for the press, 10 for the hammer), a small camera punch
  and streaks, in place of a blow's burst. The connect has a small ring and a light shake; a
  break-out or a drop a ring in the freed fighter's colour.
- **The MASH! prompt.** Every carried fighter has a ring round them that empties with the grip
  (gold to red). The one this screen plays also gets "MASH!" over the tags, pulsing, with two
  chevrons. From the first carry frame, as written. Where there is no room over the tags under
  the HUD (the phone's layout puts the floor high; so does a carry on a high platform) the word
  goes beside the ring, on the side with more room, and is always wholly on screen
  (`ArenaView.mash_spot`). The first-time callouts of the last bullet
  above were not built: the how-to-play card names the button ("Grab: lift and throw them") when
  the player's fighter is a strongman, and the prompt does the rest.
- **The Throw button** (touch): with empty hands a strongman's is there as "Grab", with Dodge's
  dark wedge while the reach or throw plays and the 3 s cooldown runs, and a ring as it comes
  ready; "Throw" in gold while someone is in the hands; with a weapon it is the weapon's Throw as
  for anyone. A press on a cooling Grab shakes. Keys (U or V) and the pad (LB) are the same
  button; the keyboard help line says so ("with Veer's or Dewashish's moves").
- **Who threw, in a room.** The thrown flag does not say, so the burst and shake take the nearest
  strongman who is in their throw with empty hands (one still winding up with someone else is
  never picked). Two who let go on the same frame within 6 m of each other can still swap bursts.
- **A fighter without the moves** who somehow has a power would show `side_heavy`, `idle`,
  `run_loop` and `side_heavy` for the four stages and the held fighter where the sim has them.
  It cannot happen today: the power comes with the moves.
- **Plans ahead**: the four clips, `held` and `thrown` are a fourth round of the plan warmer.
- **Frame rate** (PC, `--bench=15,45,veer,veer+dewashish`: the bench can now name its cast):
  60 fps with both strongmen in a match of 15.
- **To look at it**: `tools/shot_throws.gd` (strips of a throw each way, a miss and a break-out,
  per strongman); `tools/shot_weapons.gd` saves a brawl's first carry and first throw.
- **Not done**: no new sounds (stand-ins, section 3); nothing was tried on a phone; not released
  (the relay, the web game and an Android build must go out together: protocol 13).

## 5. Not in v1

The thrown fighter hitting others on the way; air grabs; a sweet spot from behind; throwing up,
down or a teammate; damage while held; carrying someone off the edge with you; the other six
fighters' powers.

## 6. Open questions for the owner

Each with the answer this draft assumes.

1. **Which button?** The existing Throw button: grab when empty-handed, throw when carrying;
   nothing new on the phone. (Other way: a new Grab button, usable while armed, a seventh on touch.)
2. **Can a fast masher get out before the throw?** No: mashing does not count during the lift,
   and a throw pressed in the lift comes out on the first carry frame; mashing only limits how far
   they are carried (1.5).
   2b. **Should mashing be capped?** Assumed no, as for the Anvil: a player rolling three buttons
   gets out of a carry in 6 frames, so against them only the immediate throw works. (Other way:
   count at most one press every 4 frames, which needs one more state field.)
3. **A longer carry on a hurt fighter?** Yes: 1.5 s fresh, up to 3.15 s.
4. **Cooldown?** 3 s after every grab, hit or miss; 5 s if two strongmen prove to rule a match.
5. **Can others hit a held fighter out of the hands?** Yes, anyone who is not their ally.
6. **Does a throw do damage?** Yes: 8 (Veer), 12 (Dewashish), so it can finish a fighter on their
   last few health.
7. **How strong?** Never a KO on a fresh fighter from the middle; from the middle at about 57
   damage (Veer). Near an end, the first numbers gave Veer a KO on a fresh fighter from within
   6.75 m, 42 % of the floor, which this draft treats as too strong: the target is about 2 m, tuned
   and measured in the sim before final (1.6). Is 2 m right, or should a strongman at the edge be
   deadlier?
8. **May a strongman walk off the edge holding someone?** No: leaving the ground drops them.
9. **Should a thrown body knock over fighters it flies into?** Not in v1; a good v2.
10. **Always there, or earned?** Always there, on the cooldown. (Other way: a meter filled by hitting.)
11. **Mixed fighters: which piece carries the power?** The moves piece (1.1), so the clips are
    always there. (Other way: the head, as signatures do, with borrowed clips.)
12. **Powers in 1v1 online duels?** Not in v1: peers don't exchange fighter ids. (Other way: add
    the fighter id to the HELLO now, `NetProtocol` 3, which would also switch signatures on there.)
13. **Hits on a held fighter with a stun, freeze or root weapon?** They are ordinary hits and knock
    the fighter out of the hands, as for anyone in the air. (Other way: they do damage only.)
14. **Guts armor in the hands?** The armored fighter cannot be knocked out of the hands and is
    still thrown, but flies without hitstun. (Other way: armor coming on breaks the grab.)

## 7. The reviews of the build (2026-12-25)

Two reviews, one of the rules and one of everything else. What was done with each point:

| Point | Done |
| --- | --- |
| Rules 1 (high): a hit on the thrower launched the held fighter with the thrower's knockback | Fixed, both sims, with a test (1.7) |
| Rules 2 (medium): "about 2 m" was met only by the release point; spawn points were in range | Launch retuned, both sims (1.6): 3.0 m and 2.75 m by the thrower, outside every spawn point. 2 m by the thrower is not reachable without moving the release point: the owner's call |
| Rules 3 (low): a returning Boomerang was caught mid-grab | Fixed, both sims, with a test (1.7) |
| Rules 4 (low): one frame of index order in the carry's first mash | Left as documented (1.11) |
| Rules 5 (low): `powers` values not range-checked | Fixed (`power_of`), with a test |
| Rules 6 (low): a limp fighter dropped by a carrier who walks off can drift out | No change: one who steers recovers |
| Rules 7 (low): the CPU uses the power weakly in a crowd | Left: not meant to play it perfectly (1.9) |
| Rules 8 (nit): a lost line break in `_grabs` | Fixed |
| Drawing H1: MASH! under the HUD on the phone's layout | Fixed (4.1), with a test and a new picture |
| Drawing M1, M2, L3: the ring over the held tag; the two tags swapping; the holder's tag jumping | Fixed: fixed order, held tag above the ring, the holder's rises with it (4.1). At the connect the holder's tag still steps up by one tag |
| Drawing M3: a carried fighter hidden in a cloud was still drawn | Fixed (4.1) |
| Drawing L1: an Array made per fighter per draw | Fixed for the every-fighter one (`_held_from`); the per-held-fighter ones are left |
| Drawing L2: in a room the thrown flag read as fighter 0 | Fixed, with a test (4.1) |
| Drawing L4: a fighter who breaks free tumbles as they hop | Left: cosmetic |
| Drawing L5, L6, L7, L8: a stale comment, the e2e's printed link, the rooms note, the help line | Fixed |
| Drawing L9: `tools/shot_throws.gd` samples every third frame | Left |
