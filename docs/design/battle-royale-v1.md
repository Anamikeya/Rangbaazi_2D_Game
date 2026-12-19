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

## 2. Rooms (arena protocol 8)

`ArenaLimits.ProtocolVersion` and `RoomSession.PROTOCOL_VERSION` are 8. The sim does not change
(`SIM_VERSION` stays 11), nor does the STATE layout.

**Older games.** `ArenaLimits.MinProtocolVersion` is 7: a protocol 7 game (0.2.4) still plays timed
rooms, which are the same as before. It can't draw a battle royale, so:

- each person's version is kept on their `ArenaPlayer` (`Version`; CPUs count as current);
- a game below `RoyaleProtocolVersion` (8) that joins a room in royale mode is refused with
  `old_client`, as a game below 7 is everywhere;
- the host can't pick royale while such a game is in the room: error `update_needed`, "Someone in
  the room needs to update the game first." (a notice; the room stays as it was).

**Room state**: `Mode` (`"timed"` default, `"royale"`) and `Lives` (1 to 5, default 3). Both stay
through a match, an empty room's grace and a change of host.

**Requests**, host only, lobby only, else `not_allowed`:

- `{"type":"mode","id":"royale"}` or `"timed"`; any other id is a bad message.
- `{"type":"lives","count":3}`, clamped to 1 to 5.

**Messages**:

- `lobby` and `start` carry `"mode"` and `"lives"`. `start` keeps `time_limit_frames` (0 in a royale)
  and `size` (always `"big"` in a royale, whatever the head count, so the ring has room to close).
- In a royale `start` also carries the ring's times, `"ring_hold_frames"`, `"ring_close_frames"`,
  `"ring_end_hold_frames"` and `"ring_end_close_frames"`, so the client draws the ring the server
  runs (they differ from 1.1 only under `ARENA_MATCH_SECONDS`). Missing: the usual ring.
- `start` carries `"out"`: the fighters knocked out so far, the first out first (empty at the
  start; a person who joins mid-match to watch gets the order so far).
- `{"type":"out","order":[4,0,7]}` to everyone in the room, each time someone is knocked out for
  good in a royale: the whole list. Those out on the same frame are in index order. Everyone's
  placings come from it, so every screen shows the same ones.

**Rules**: `MatchRules.BattleRoyale(stage, Lives, signatures, teams)`. Teams work as in a timed room.
A royale needs 2 members to start: error `players_needed`, "Add a CPU or a friend to start a battle
royale." (a notice). A leaver's fighter is played by the CPU, as now, and the match ends when the sim
says so. With `ARENA_MATCH_SECONDS` (local tests) the four ring times shrink in proportion so that
the ring has closed to nothing after that many seconds. The match ends a little later than that,
once the ring has taken the lives that are left.

**Lives on the client**: STATE has no stocks, but every lost life is a fall, so the client sets
`stocks = max(0, lives - falls)` in a royale.

## 3. Offline

Menu: **Battle Royale** opens a small setup: fighters (slider, 4 to 15), lives (slider, 1 to 5),
CPU level (chips), the arena (the arena picker). You are fighter 0; the CPUs get fighters at
random, no two alike while the cast lasts. The match is stepped by `main.gd` like practice, with
`SparringBot` for every other fighter. Bots think on alternate frames in two halves (even indexes
on even frames), holding their last buttons in between, to halve the cost on a phone.

## 4. On screen (presentation only)

- **The ring**: outside it the level is tinted and two soft walls mark the edges; the walls pulse
  in the last 5 s before the ring starts to close. A banner, "Get inside the ring!", shows while
  you are outside; once the ring has closed to nothing it says "No ring left: last one in wins!".
- **HUD**: each chip shows lives as pips; a counter shows how many are still in.
- **Knocked out**: your controls hide, the camera follows the fighters still in, and a "Leave"
  button shows. "You placed 7th of 15" stays on screen until the result.
- **Result**: the placings, 1st to last (by when each fighter was knocked out; the winner's side
  first), with KOs and damage. Tracked by the client as it sees fighters eliminated
  (`Placings`), since the sim keeps no order.
- **Announcer lines**, offline and in rooms, when the number still in drops to it: "5 LEFT",
  "FINAL 3", "FINAL DUEL" (2 left who are not allies), with a sting. Only the lowest one when
  several go at once, and only on exactly that number (6 down to 4 says nothing); none once the match is over, and none on the first frame a late joiner sees.
- **The lobby**: the host picks "Timed match" or "Battle royale" from two chips; the match length
  slider gives way to a Lives slider (1 to 5). Guests see both as read-only chips. The choice is
  remembered for the next room the host opens, as the minutes are.

## 5. Not in v1

A kill feed, ring speed as a setting. (Loot waves and crates kept inside the ring came with the fun
pass: section 5b.)

## 5b. Royale loot (fun pass v1, `SIM_VERSION` 12)

A royale used the timed room's crates: a box every 2.5 to 4.5 s, at most 8 on the stage, anywhere on
the level, any weapon but the last one again. With 100 weapons most never showed up in a match,
boxes fell where the ring had already closed, and the long middle of a match had little to pick up.
`MatchRules.battle_royale()` now sets, in both sims (C# `MatchRules`, GDScript `match_rules.gd`):

| Rule | Default (other matches) | Battle royale |
|---|---|---|
| `crate_deck` / `CrateDeck` | off | on |
| `first_box_frames` | 90 (1.5 s) | 45 (0.75 s) |
| `box_interval_min` / `_max` (exclusive) | 150 / 270 | 75 / 135 |
| `crate_cap_bonus` (cap `min(8 + bonus, 3 + n/2 + bonus)`) | 0 | 4 (15 fighters: 12) |
| `crate_in_ring` | off | on |
| `item_life_frames` (an untouched box or loose weapon) | 720 (12 s) | 480 (8 s) |
| `loot_wave` | 0 | 3 |

- **The deck.** Each of the crate weapons (`Weapons.crate_list()`, 100 today) comes once before any
  comes again. `GameState.crate_seen0..3` (four 32-bit ints; bit k of word k / 32 is
  `crate_list()[k]`) are in `copy_from`, the checksum (after `last_box_weapon`) and the C#
  `GameStateCodec`. A pick is one weighted draw over the weapons whose bit is clear and that aren't
  the last box's, walking in id order, and sets the winner's bit. When nothing is left the four words
  are cleared and the draw is done again, still never the last box's, so a new round never starts
  with the weapon that ended the last. Weights (2, utility rows 1) only change the order now.
- **In the ring.** With a ring, a box (a returning one too) goes only on the parts of platforms
  inside `[-ring_half, ring_half]` at that frame, 0.5 m in from the platform's ends, a platform
  chosen by the width of that part. If no platform reaches into the ring (it has closed to almost
  nothing) it falls anywhere, as before.
- **Loot waves.** On the frame the ring starts to close (`ring_hold_frames`) and the frame it reaches
  its smallest (`ring_hold_frames + ring_close_frames`), up to `loot_wave` boxes drop at once from
  the deck, up to the cap. The box timer is left alone.
- **Cap and slots.** The cap grows with the bonus, but the slots kept for boxes
  (`Weapons.box_slots`, the plain cap + 2) don't: boxes past those take any free slot, as returning
  weapons always could, so in a crowded match with many shots out the cap may not quite fill.
- Rooms get all of it: the relay builds royale rules with `MatchRules.BattleRoyale`, and
  `ArenaRoom.Shortened` (`ARENA_MATCH_SECONDS`) copies the new rules. The rules are not on the wire;
  a room's client only draws. They are in the duel fingerprint (`fingerprint()`; the C# one reads
  every field).
- Tests: `RoyaleLootTests.cs` and `client/tests/test_royale_loot.gd` (twins; the first six picks of
  seed 1 are pinned in both): 100 picks give every weapon once and the 101st starts a new round and
  isn't the 100th; with the deck off the pick is the plain one; royale boxes land inside the ring
  and plain ones can land outside it; the waves and the cap; the item life; rollback from a
  half-used deck through a loot wave. `GameStateCodecTests` round-trips the deck. The royale goldens
  (`royale_bots_teams_8p`, `royale_random_6p`) now play with the royale loot rules.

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

### Built 2026-12-15: rooms, the announcer, the knocked-out screen

Arena protocol 8; the sim, the goldens and the STATE layout did not change. Not deployed.

- **The server** (section 2): `ArenaRoom.Mode`, `Lives`, `Out`; `mode` and `lives` requests; `out`
  sent just before the STATE that shows the knock-out; protocol 7 games kept to timed rooms
  (`ArenaPlayer.Version`). An older game gets `old_client` before `full` is considered, and
  `players_needed` is checked before `teams_needed`. Tests: `ArenaRoyaleTests.cs`.
- **The client's session**: `RoomSession` `mode`, `lives`, `out_order`, `set_mode`, `set_lives`; lives
  from falls after every STATE. The frame that ends a match is shown even when the jitter buffer had
  run dry: nothing follows it, so it used to wait for the lobby (timed rooms too).
- **The lobby**: the two chips and the Lives slider (`RoomScreen`). The host's mode is remembered
  once the room has taken it, not when tapped, so one refused with `update_needed` isn't kept.
- **Placings** follow the server's order (`Standings.watch(state, order)`).
- **Knocked out**, offline and in rooms: "YOU'RE OUT", your place, whether your team is still in, and
  a Leave button 0.9 s later (not under a thumb that was still fighting).
- **The announcer**: `ArenaView.LastFew`, and two synthesized stings.
- **Team royale on screen**: the HUD's white edge goes to the team with the most lives left, then
  KOs (`Standings.leading_team`); the result says who was still standing instead of an MVP.
- **Checked**: `dotnet test Rangbaazi.sln`, the GDScript suite, both scene smokes; against a local
  relay `room_e2e.gd` and `relay_e2e.gd`, and against one with `ARENA_MATCH_SECONDS=40`
  `room_royale_e2e.gd` and `room_teams_e2e.gd`. The real `main.gd` played two royale rooms (two
  teams, free-for-all) against that relay in a 1600 x 720 window, and frames of it were looked at.

### Not built yet

- Someone who joins a room during the 15 s result gets no frame until the lobby returns: the server
  sends no STATE once a match is over (timed rooms too).
- On the web build (no threads) a match's fighters are still decoded as they first show; only the
  weapons and sounds are warmed, in the menus.
- Not yet played on the phone or in the web build, nor a room royale with the full-length ring; the
  two stings have not been listened to.
