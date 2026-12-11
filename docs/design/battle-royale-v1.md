# Battle royale v1

Last fighter (or team) standing, on the big level, with a ring that closes. Two ways to play it:

- **Offline**, from the menu: you and up to 14 CPU fighters. The phone runs the match itself
  (the GDScript sim); no server, no network.
- **In a room**: the host picks Battle Royale instead of the timed match. The server runs it with
  the C# sim, as it does every room match.

Also in this change, because the user asked for smoother play first: the warm-up (section 6).

## 1. Rules (both sims, `SIM_VERSION` 9)

Battle royale is the stock match the sim already has (`time_limit_frames == 0`: a fighter who
leaves the blast zone loses a stock, and is `ELIMINATED` at none), plus two things.

### 1.1 The ring

New `MatchRules` fields, all ints, all in the fingerprint:

| Field | Meaning | Battle royale |
| --- | --- | --- |
| `ring_hold_frames` | The ring stays wide open this long | 45 s |
| `ring_close_frames` | Then closes at a steady speed for this long. 0: no ring | 135 s |
| `ring_min_half` | Half-width it ends at (Fx) | 6 m |
| `ring_tick_frames` | Outside it, Josh rises by 1 every this many frames | 6 (10 a second) |
| `ring_end_hold_frames` | At its smallest it waits this long | 20 s |
| `ring_end_close_frames` | Then closes to nothing over this long. 0: it stays | 20 s |

The last close is what ends a match: with nowhere inside, everyone's Josh rises and the fighter
hurt least is the last one in. Without it three CPUs stood in a 12 m ring for four minutes (the
first build). A match of 3 lives is over within about 5.5 minutes whatever anyone does.

`Simulation.ring_half(rules, frame)` is a pure function of the rules and the frame, so the ring
adds **no state**: nothing new to copy, hash, roll back or send. It starts at the blast zone's
half-width (the wider side from x = 0), holds, then closes linearly to `ring_min_half` and stays.
The ring is centred on x = 0, as every stage is.

Each frame, after the blast zone check, for every active fighter with `abs(pos_x) > ring_half`:

- on frames where `frame % ring_tick_frames == 0`, Josh rises by 1 (up to `max_josh`);
- at `max_josh` they are rung out exactly as if they had left the blast zone: they lose a stock,
  and whoever hit them last (within `ko_credit_frames`, not an ally) gets the KO.

A dodge does not protect from the ring. With `ring_close_frames == 0` none of this runs, so every
existing match and golden is unchanged.

### 1.2 Teams in a stock match

A stock match now ends when everyone still in is on one side (`Simulation.allies`): one fighter, or
fighters of one team. `winner_index` is the lowest index still in (the team's, in a team match),
-1 if nobody is. Without teams this is the old rule.

### 1.3 The factory

`MatchRules.battle_royale(stage, lives, signatures, teams)`: `stocks = lives` (1 to 5, default 3),
no time limit, the ring above, and the room match's rage 50, second wind 20, weapons, hazards and
flurry.

### 1.4 The CPU

`SparringBot` (both languages): with a ring, a bot outside it, or within 2 m of its edge, walks
towards the middle before anything else (jumping if it is at a ledge, as it does to recover).

### 1.5 Tests

Twins in C# and GDScript: the ring's width over time; Josh rises outside and not inside; a fighter
at max Josh outside loses a stock and credits the last hitter; no ring, no change; a team match
ends with one team left; the last life eliminates; bots walk back in; rollback (save, run, restore,
rerun gives the same checksums with a ring). A new golden trace: 8 fighters, 2 lives, a short ring.

## 2. Rooms (`NetProtocol` / `ArenaLimits.ProtocolVersion` 6)

- Room state: `Mode` (`"timed"` default, `"royale"`) and `Lives` (1 to 5, default 3).
- Requests from the host, lobby only: `{"type":"mode","text":"royale"}`, `{"type":"lives","number":3}`.
- `lobby` and `start` messages carry `mode` and `lives`. `start` keeps `time_limit_frames` (0 in a
  royale).
- A royale always plays on the big level, whatever the head count, so the ring has room to close.
- The match ends when the sim says so. A leaver's fighter is played by the CPU, as now.
- The STATE layout does not change: stocks are already in it, and the ring comes from the frame.

## 3. Offline

Menu: **Battle Royale** opens a small setup: fighters (slider, 4 to 15), lives (slider, 1 to 5),
CPU level (chips), the arena (the arena picker). You are fighter 0; the CPUs get fighters at
random, no two alike while the cast lasts. The match is stepped by `main.gd` like practice, with
`SparringBot` for every other fighter. Bots think on alternate frames in two halves (even indexes
on even frames), holding their last buttons in between, to halve the cost on a phone.

## 4. On screen (presentation only)

- **The ring**: outside it the level is tinted and two soft walls mark the edges; the walls pulse
  in the last 5 s before the ring starts to close. A banner, "Get inside the ring!", shows while
  you are outside.
- **HUD**: each chip shows lives as pips; a counter shows how many are still in.
- **Knocked out**: your controls hide, the camera follows the fighters still in, and a "Leave"
  button shows. "You placed 7th of 15" stays on screen until the result.
- **Result**: the placings, 1st to last (by when each fighter was knocked out; the winner's side
  first), with KOs and damage. Tracked by the client as it sees fighters eliminated
  (`Placings`), since the sim keeps no order.
- **Announcer lines**: "5 left", "Final 3", "Final duel".

## 5. Not in v1

Loot waves, crates kept inside the ring, a kill feed, ring speed as a setting.

## 6. The warm-up (smoother play)

Measured on the PC: decoding a weapon's picture took 18 ms on average (66 at worst), loading a
sound 8 ms (57), and a fighter's 16 pictures 240 to 370 ms; all of it happened the first time a
match showed that face, weapon or sound, in the middle of play. A phone is several times slower.

Now `ArtLibrary.warm_weapons()` and `SoundDirector.warm_all()` run from the start of the game, and
`ArtLibrary.warm_fighter()` for every fighter as soon as a match's cast is known. Worker threads
decode; `pump()` hands 4 finished pictures a frame to the renderer. Fifteen fighters, every weapon
and every sound are ready 0.6 s after being named (PC), and no frame waits more than 3 ms. On the
web build (no threads) the same queue is worked through one item a frame while in the menus.

## Build notes

### Built 2026-11-23: the warm-up, the rules, offline

- **The warm-up** (section 6): `ArtLibrary.warm*` / `pump`, `SoundDirector.warm_all` / `pump`,
  `main.gd` `_warm_up`. Tests: `client/tests/test_warmup.gd`.
- **The rules** (section 1), in both sims, `SIM_VERSION` 9: `ring_half`, the ring's Josh and
  ring-out inside the blast zone check, the team win in a stock match, `battle_royale()`, the bots'
  ring margin (2 m, or half the ring's half-width when that is less). No new state. Tests:
  `BattleRoyaleTests.cs` and `test_battle_royale.gd` (twins); goldens `royale_bots_teams_8p` and
  `royale_random_6p`. The older goldens did not change.
- **Offline** (section 3): the menu's Battle Royale card, the arena slider with Fighters and
  Lives sliders (`GameSettings.royale_fighters`, `royale_lives`), `main.gd` `_royale`,
  `_restart_royale`. It is practice mode with N fighters, drawn like a room.
- **On screen** (section 4): the ring's tint, edges and banner (`ArenaView._draw_ring`,
  `ring_banner`), "N left" in place of the clock, lives as pips on each chip and a cross on a chip
  that is out, placings (`Standings.watch`, `royale_ranked`), "YOU PLACED 13TH OF 15" on the
  result. Knocked out, your controls hide and you watch; the menu button leaves.
- Measured on the PC: 15 fighters cost 1.2 ms a frame (sim and bots thinking every frame); the
  offline mode has each bot think on alternate frames.

### Not built yet

- **Rooms** (section 2): the server's mode and lives, the lobby's chips and slider, protocol 6.
- The announcer lines ("5 left", "Final 3", "Final duel"), and a "Leave" button on the
  knocked-out screen (the menu button does it today).
- On the web build (no threads) a match's fighters are still decoded as they first show; only the
  weapons and sounds are warmed, in the menus.
- Not yet played on the phone.
