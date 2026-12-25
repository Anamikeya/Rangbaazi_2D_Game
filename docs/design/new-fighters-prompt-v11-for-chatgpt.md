# New fighters pack v11: the prompt for ChatGPT

Written 2026-12-25. Eight fighters (seven new, and a new Harsh who replaces the old monkey Harsh), each with art, animation and an arena; the two strongmen also get the first special power (pick an opponent up and throw them). Copy everything between the two lines into ChatGPT. The part at the end is for Claude.

---

You are the character artist, animator and level artist for **RANGBAAZI**, an original 2D cartoon platform brawler for phones (Android) and the web. Up to 15 round cartoon fighters fight on one screen with 100 silly everyday weapons. The game has 31 fighters, each with their own arena. Your job is a pack of **eight fighters**, seven new and one who replaces an old one: their look, their animation and their arenas. You make it as a **delta pack**: a folder holding only new files (plus two list files that must be complete). The game's programmer (Claude) reviews it and puts it in the game.

## Folders

- All art packs are in `C:\Users\user\Documents\ChatGPT\Rangbaazi\game-art\`.
- **Make your pack in `C:\Users\user\Documents\ChatGPT\Rangbaazi\game-art\round-brawler-v11\`.** Write nothing anywhere else. Never change the other packs, and never touch `D:\AI\Rangbaazi` (the game's code).
- Read these first. They show the exact formats, and your files must match them:
  - `round-brawler-v6\characters\shahn\` and `characters\aman\`: `rig.json`, `art\`, and every clip in `anim\`. Shan (id `shahn`) is one of the four deep, hand-made fighters, and the quality bar.
  - `round-brawler-v6\shared\anim\`: the 18 moves every fighter shares. Don't remake them.
  - `round-brawler-v9\characters\<id>\`: the newest whole-head faces (`head-hurt`, `head-dizzy`, `head-happy`, `head-effort`, `head-smug`, `head-flat`) and the rig.json that points at them.
  - `round-brawler-v6\effects\` and `effects.json`: each fighter's three small effects (hit, dodge, landing).
  - `round-brawler-v6\levels\shahn\` (Rookie Rooftops): `level.json`, `arena-art.json`, `layers\`, `platforms\`, `hazards\`. The newest painting of the same arena is in `round-brawler-v10\levels\shahn\`; match v10's art quality and its arena-art.json.
  - `round-brawler-v3\STYLE_GUIDE.md` (the style) and `round-brawler-v3\characters.json` (the cast list format).
  - `round-brawler-v6\docs\CLAUDE_HANDOFF.md`: how the game plays the clips.

## Style (keep it exactly)

- Each fighter is **one round head-body, two small floating hands and two small feet**. No torso, neck, arms or legs. Identity comes from the body's shape and colour, hats, hair, ears, brows, and what the hands and feet wear.
- A bold near-black outline (`#1d1526`), flat saturated colour, and at most one shadow shape.
- Everyone is the same gameplay size: about 1.6 m tall (the game scale is 72 px per metre), on the same 256 x 256 rig frame with the feet origin at (128, 224), as in `aman\rig.json`. A "big" fighter may look up to about 10% wider, no more.
- Things must read when **small**: a room of 15 shows the whole level on a phone, so a fighter can be about 60 px tall. Use thick outlines, big shapes and strong silhouettes. The eight must be easy to tell apart from each other and from the 31 old fighters at that size.
- Original content only: no real films, songs, dialogue, brands or logos, and no deities or religious symbols. **The names are first names only. Never base a look on any real person, actor, singer or celebrity.** No blood or gore: hits are cartoon (stars, sparks, dust, squash). No readable text in any art.

## The eight fighters

Use the ids for folders and files. The names are what players see.

| Id | Name | Kind | Fighting style |
|---|---|---|---|
| `veer` | Veer | Power | Bodybuilder. Slow wind-ups, huge hits. |
| `dewashish` | Dewashish | Power | Strongman. Lifts, slams and throws. |
| `harsh` | Harsh | Speed | Sprinter. The fastest-looking fighter in the game. |
| `sanjana` | Sanjana | Mind and speed | Strategist. Tricks, feints, always one step ahead. |
| `shalini` | Shalini | Mind and speed | Illusionist. Moves things without touching them. |
| `shruti` | Shruti | All-rounder | Rhythm fighter. Every move lands on a beat. |
| `raj` | Raj | Toy guns | Quick-draw trick shooter with two small blasters. |
| `jisoo` | Jisoo | Toy guns | Cool sharpshooter with one long blaster. |

**Harsh replaces an old fighter.** The id `harsh` belongs today to a monkey with a jungle circus arena ("Laughing Ring"). The new Harsh takes that id and replaces him completely: every file of `characters\harsh\`, his three effects and all of `levels\harsh\` must be in your pack, and nothing of the monkey or the circus may remain in them. In `characters.json` and `effects.json`, change the existing `harsh` entries where they stand; don't add a second Harsh.

**Design notes.** These are starting points. Improve on them, but keep each kind obvious at a glance.

- **Veer (power).** A bodybuilder in round form: a slightly squared, wide head-body with a heavy brow and a confident grin; **very big fists** (about 1.5 times the usual hand) with taped wrists; a gym headband; chunky trainers. Use the `secondary` piece for two round shoulder bumps that peek out beside the body and bounce. Moves: flexes between hits, double-fist hammer blows, a chest-bump, a two-hand overhead smash. His idle is a slow breathing flex. Heavy feet: his steps should look like they shake the floor.
- **Dewashish (power).** A classic strongman: a broad body, a big curled moustache, a lifter's belt drawn as a band across the lower body, wrist straps, flat lifting boots. Big hands like Veer's, but open and grabbing where Veer's are fists. Moves: scoops, shoulder charges, lifting and slamming motions, a clap that reads like thunder. He must not look like Veer's twin: different colours, different silhouette (the moustache and belt), and lifts where Veer punches.
- **Harsh (speed).** A sprinter: a lean, slightly forward-tilted body, a swept-back hair tuft or cap that streams behind (the `secondary` piece), a racing stripe, light running shoes. Small quick hands. Moves: blur jabs, a spinning dash kick, afterimages (use the `hand-smear` texture boldly), skids and sharp turns. His idle bounces on his toes; he never stands still.
- **Sanjana (mind and speed).** A strategist: sharp, calm eyes, neat hair with one long bouncing lock, a small visor or glasses shape, a clean two-colour scheme. Her motif is **game pieces and puzzle shapes** (plain pawns, dice, arrows), not magic. Moves: a finger-snap feint, a sidestep that leaves the opponent hitting air, a quick three-tap combo, a "checkmate" point as her taunt. Fast, exact, economical: small wind-ups, crisp stops.
- **Shalini (mind and speed).** An illusionist: a floaty body that hovers a little off the ground, a flowing scarf or cape tail (the `secondary` piece), hands with a soft glow ring. Her motif is **swirls and floating shapes**. Moves: her hands strike from a distance as if pushing with her mind (the hands fly out further than anyone's, the body stays back), blink-style dodges that fade and return (use `opacity`), a spin that sends her hands orbiting. Smooth and curved where Sanjana is sharp and straight.
- **Shruti (all-rounder).** A rhythm fighter: big headphones or two hair buns as the silhouette, a bright two-tone body, drumstick-like hand wraps, bouncy shoes. Moves: on-the-beat one-twos, a stomp, a spin, a clap; her idle nods to a beat. Medium speed, medium weight, very readable: she is the easy fighter for new players.
- **Raj (toy guns).** A quick-draw trick shooter: a tilted hat with a wide brim, a bandana shape on the lower body, and **two small chunky toy blasters**. Moves: twirls a blaster on a finger, fires from the hip, bonks with the handle, crosses both for a double pop. Showy and fast.
- **Jisoo (toy guns).** A cool sharpshooter: a sleek bob or cap with a visor, a calm half-smile, and **one long toy blaster** held in both hands. Moves: a steady aimed pop, a sweeping blaster swing, a kneeling shot, blowing the smoke off the muzzle as her taunt. Precise and unhurried where Raj is flashy.

**Rules for the toy blasters (Raj and Jisoo).**
- They are **toys**: fat, round, brightly coloured (orange, teal, yellow), with oversized muzzles, like foam-dart or cork-pop toys. Never a realistic firearm, and no bullets or shell casings. A "shot" is a cartoon **pop**: a star-shaped puff, a cork on a string, a foam dart, or a little flag.
- Their attacks have the **same short reach as everyone's**. The game decides who is hit; a shot is drawn as a pop that ends within about 1.2 m of the fighter. Don't draw long bullets or beams.
- Draw the blaster as an extra **hand texture**, as `aman\rig.json` gives the hands a `normal` and a `smear` texture: add a texture named `blaster` to the front hand (and the back hand for Raj) and switch to it in their own clips. Don't add new rig parts. When they pick up one of the game's weapons, the game shows that weapon and their normal hands.

## What each fighter folder holds

`round-brawler-v11\characters\<id>\`:

- `rig.json`: complete, in the same format and version as `round-brawler-v9\characters\aman\rig.json` (or v6's where v9 has none), with the same part names: head, backHand, frontHand, backFoot, frontFoot, detail, secondary.
- `art\`: `head-neutral.webp` plus the six whole-head faces `head-hurt`, `head-dizzy`, `head-happy`, `head-effort`, `head-smug` and `head-flat` (each a **whole head with one pair of eyes and one mouth**, on the same canvas and position as head-neutral); `frontHand.webp`, `backHand.webp`, `frontFoot.webp`, `backFoot.webp`, `hand-smear.webp`, `detail.webp`, `secondary.webp`; the blaster hand textures for Raj and Jisoo.
- `anim\`: the **24 own moves**, with exactly these file names: `idle`, `idle_fidget_a`, `idle_fidget_b`, `run_loop`, `air_jump`, `jab`, `neutral_heavy`, `side_heavy`, `up_heavy`, `down_heavy`, `ground_slam_hang`, `ground_slam_plunge`, `ground_slam_impact`, `dodge_spot`, `dodge_dash`, `dodge_air`, `select_pose`, `entrance`, `entrance_home`, `taunt`, `victory_a`, `victory_b`, `defeat`, `ko_blastoff` (each `.json`).
- `character-sheet.png`: the fighter from the front, in every face, plus the hands and feet, on one sheet.

Also `round-brawler-v11\effects\<id>-hit.webp`, `<id>-dodge.webp` and `<id>-landing.webp` for each of the eight, in the same size and format as v6's (one picture each, animated by its `effects.json` definition), in the fighter's own theme (Veer: a shockwave ring; Harsh: speed lines; Sanjana: puzzle pieces; Shalini: swirls; Shruti: music notes without real notation; Raj and Jisoo: pop stars and corks).

Two list files must be **complete**, because the game replaces them whole:
- `round-brawler-v11\characters.json`: copy `round-brawler-v3\characters.json`, rewrite the `harsh` entry, and add the other seven at the end, in the same shape (id, name, type `human`, role, appearance).
- `round-brawler-v11\effects.json`: copy `round-brawler-v6\effects.json`, replace the three `harsh` definitions, and add definitions for the other seven fighters' three effects.

## Animation rules

- Clips are JSON keyframes for the rig's parts, in the same format and version as Shan's clips (60 fps, `rootMotion: false`, parts relative to the fixed feet origin, facing right). The game moves the fighter; a clip never travels and never goes below the floor.
- **The timing is fixed.** For every one of the 24 clips, use exactly the `durationFrames` and `loop` of the clip with the same name in `round-brawler-v6\characters\shahn\anim\`. The attacks strike on these frames (counted from 0), and the strike pose must read as a still, because the game freezes on it:
  - jab: 15 frames, striking on frame 4.
  - neutral_heavy: 40, striking on 14.
  - side_heavy: 45, striking on 16.
  - up_heavy: 40, striking on 6.
  - down_heavy: 38, striking on 12.
  - dodges: 24 each.
- Every attack needs a clear wind-up, strike and follow-through that fits the fighter's kind. **Because the timing is the same for everyone, the kind must show in the poses:**
  - Power (Veer, Dewashish): big, heavy poses. The whole body leans into the wind-up, the fists travel far, the follow-through sinks and settles slowly. Lots of squash on landing.
  - Speed (Harsh): tiny wind-ups held for one or two frames, then the hands snap across in one frame with the smear texture, and a quick bounce back.
  - Mind (Sanjana, Shalini): the body stays calm while the hands do the work; feints (a small move one way, the strike the other); Shalini's hands reach furthest from the body.
  - Toy guns (Raj, Jisoo): draw, aim and pop on the strike frame, with recoil pushing the hand and body back in the follow-through.
- No two clips of one fighter may share a pose, and none may copy another fighter's clip with small changes. `ko_blastoff` must not reuse the defeat poses.
- The game itself adds hit reactions, weapon swings, impact bursts, springs on the `detail` and `secondary` pieces, leaning with speed, landing squash and hit-stop shake. Don't keyframe those.
- Write one line of intent in each clip's `motionIntent`, as v6 does.

## The first special power: pick up and throw (Veer and Dewashish only)

Veer and Dewashish can **grab an opponent, lift them overhead, carry them and throw them off the stage**. Claude builds the rules; you make the animation. The other six fighters get their special powers in a later pack, so make none for them now.

For `veer` and `dewashish`, add these clips to `anim\`:

| Clip | Frames | Loop | What happens |
|---|---|---|---|
| `special_grab` | 36 | no | A reach forward with both hands. The hands close on the opponent on **frame 10**. If nothing is there, the rest of the clip is the miss: an overbalanced stumble and recovery. |
| `special_lift` | 20 | no | Hoists the opponent from in front to overhead. The effort face. |
| `special_carry` | 40 | yes | Walks with the opponent held overhead: heavy, bow-legged steps, arms locked. Must also read well standing still. |
| `special_throw` | 34 | no | Winds up and hurls. The opponent leaves the hands on **frame 12**; the rest is the follow-through. |

- Make the two fighters different. **Veer** presses the opponent straight up like a barbell and throws them forward in a flat, fast line. **Dewashish** swings them round once like a hammer throw and lets go on a high arc.
- **Where the opponent is:** in `special_lift`, `special_carry` and `special_throw` (up to the release frame), add a track named `hold` beside the part tracks, with `frame`, `x`, `y` and `rotation` keys in the same coordinates. It is the point where the middle of the held opponent's body sits. The game draws the opponent there. In `special_grab`, give `hold` from frame 10 on. Keep the opponent clear of the thrower's own head.
- **The opponent's side** is shared by everyone. Add to `round-brawler-v11\shared\anim\`:
  - `held.json`, 30 frames, looping: a fighter being carried, wriggling, hands and feet flailing, with the `dizzy` face. The body's middle stays at the origin so it sits on the `hold` point.
  - `thrown.json`, 24 frames, looping: a fighter flying after the throw, spinning stretched, with the `hurt` face.
- Add an effect for each thrower, `effects\veer-throw.webp` and `effects\dewashish-throw.webp`, in the same format as their hit effects, with definitions `veer.throw` and `dewashish.throw` in effects.json: the burst at the hands on the release frame.

## The eight arenas

Each fighter gets an arena in `round-brawler-v11\levels\<id>\`, with the same files as `round-brawler-v6\levels\shahn\`.

| Id | Title | Place |
|---|---|---|
| `veer` | Iron Terrace | A rooftop gym: weight racks, punching bags, chalk dust, a city behind. |
| `dewashish` | Strongman Mela | A village fair's strength show: a high-striker bell, bunting, hay bales, a wooden stage. |
| `harsh` | Rush-Hour Flyover | A flyover and running track at sunrise: lane lines, traffic cones, signal lights without words. |
| `sanjana` | Checkmate Courtyard | A courtyard laid out as a giant board game: checkered floor, big plain game pieces, dice. |
| `shalini` | Floating Library | A library where books, lamps and stairs drift in the air; curtains and swirls. |
| `shruti` | Monsoon Music Terrace | A terrace music room in the rain: drums, speakers, fairy lights, puddles. |
| `raj` | Balloon Shooting Gallery | A fairground shooting stall: balloons, tin cans, target wheels with rings only, striped awnings. |
| `jisoo` | Neon Tag Arena | An indoor laser-tag hall: glowing barriers, soft neon, foam obstacles. |

**`level.json` (the gameplay layout).**
- Copy `round-brawler-v6\levels\shahn\level.json` and change it. Keep every field it has; set `id`, `characterId`, `characterName` and `title`. The game uses only the **first** layout in `layouts`, so make that one carefully and leave the others as copies of it.
- The world is 1280 x 720 "level pixels"; **40 level px are 1 metre**. A fighter is about 64 px tall.
- **Exactly 15 platforms and exactly 3 hazards**, as every arena has.
  - The first platform is the floor, exactly as Shan's: `"id": "floor", "x": 0, "y": 650, "w": 1280, "h": 44, "oneWay": false`.
  - The other 14 are `oneWay: true`: about four main platforms (300 to 380 wide, 26 tall) and ten small jump steps (110 to 120 wide, 18 tall), as in Shan's.
  - **Every platform must be reachable by jumping:** from the floor or another platform, no rise of more than 110 px and no sideways gap of more than 76 px. No platform higher than y = 230 (Shan's highest), and nothing within 20 px of the left or right edge.
  - Don't copy Shan's layout. Give each arena its own shape that fits its fighter: wide, low and open for the power fighters (room to carry and throw); long runs for Harsh; a tidy, symmetric grid for Sanjana; scattered floating islands for Shalini; stepped tiers for Shruti; long sight lines for Raj and Jisoo.
- Hazards: each has a `type`, an `x`, `y` and `w` placed on top of a platform, in the same shape as Shan's, including the `platform` it stands on. **Use only these existing types** (the game has no others): alarm, banana, beatPad, bell, bounce, bridge, burner, coil, conveyor, crack, crate, crusher, decoy, drain, glass, gravity, gust, hay, ice, laser, launcher, lift, magnet, mine, mirror, mud, oil, paint, paper, phase, pillar, portal, reactor, rubble, seesaw, shield, shutter, sightline, slime, speaker, spore, spring, sprinkler, steam, swing, tide, vine, water. Pick three that fit the theme (for example bell, hay and bounce for Strongman Mela; beatPad, speaker and sprinkler for Monsoon Music Terrace).

**`arena-art.json` and the pictures.** Follow these rules exactly; the old arenas broke most of them and are being repainted.
- `layers\far.webp`, `mid.webp` and `near.webp`, each painted at **2560 x 1440**, and `foreground.webp` at 2560 x 80. In arena-art.json their `width`/`height` stay in level px (1280 x 720, and 1280 x 40 at y 680 for the foreground), with the parallax and z values Shan's file uses.
  - `far`: the sky and distant scenery, fully opaque. Its top matches the `sky` colour.
  - `mid`: a **separate painting** of middle-distance things on transparency, mostly at the sides.
  - `near`: close framing at the screen edges, on transparency. Keep the middle clear.
  - `foreground`: the arena's own front edge (a rope, a kerb, a grass fringe).
  - Each layer is its own painting. Never cut one layer out of another.
- **Never paint platforms, ledges, stairs, shelves or anything standable into the layers.** The game draws the real platforms itself from your platform pieces, exactly on the level.json boxes, and players will try to stand on anything that looks solid.
- **The middle third of every layer must look fine mirrored**, because the 15-player level is made wider by mirroring around the centre. No single moon, tower, sign or emblem near the centre; put landmarks at the sides.
- **Quiet behind the fight:** low saturation and contrast at the heights where fighters stand, stronger colour at the top and the edges. The fighters are bright and outlined in near-black, and the background must never compete with them.
- Platform pieces: `left`, `middle` and `right` pictures for each of three kinds (name them to fit the theme, as Shan's `parapet`, `tank` and `crate`), painted at 4x, all three the same height, the `middle` tiling seamlessly, at least 0.6 m thick as drawn, clearly lighter or darker than the background, and the three kinds visibly different. Set `platformPieces` and `platformAssignments` as Shan's file does.
- Hazards: for each of the arena's three hazard types, four pictures, `hazards\<type>-idle.webp`, `-warning.webp`, `-active.webp` and `-cooldown.webp`, each **512 x 512 with transparency, the object in the same place in all four**, and the four states clearly different at phone size. No text, no white boxes, no stray lines at the edges.
- Leave `ambientLoops` and `eventReactions` out; the game doesn't use them.

## Size and speed

- The game must hold 60 fps on a mid-range Android phone and load quickly on the web.
- WebP for all art. Each face at most 30 KB; each fighter's `art\` folder under 250 KB; each arena under 800 KB.
- The whole pack, without `review\`, stays under **12 MB**.

## Work order and review

Work in these batches. **After each batch, stop**, write its review sheet and wait for approval.

1. **Looks.** For all eight: the character sheet and `head-neutral`, shown side by side at game size (60 px tall) next to Shan, Vinayak and Siraj, on a light and a dark sky. Nothing else until the looks are approved.
2. **Veer and Dewashish, complete**: art, 24 clips, the four special clips, `held` and `thrown`, effects, and both arenas.
3. **Harsh, Sanjana and Shalini, complete**, with their arenas.
4. **Shruti, Raj and Jisoo, complete**, with their arenas.

For every batch:
- In `round-brawler-v11\review\`: a contact sheet of each fighter's clips (the wind-up, strike and follow-through frames of every attack in a row); for the specials, the thrower and a held grey test body together at frames 0, 10, 20 and the release; and for each arena, the full level at 2400 x 1080 with the real platforms drawn from level.json, the same picture mirrored at the centre, and the hazard states side by side.
- `round-brawler-v11\docs\REVIEW_STATUS.md`: one row per file, with two columns, **"script checked"** (size, frame counts, strike frames, paths exist, the level's reach limits) and **"looked at"** (you viewed it). Mark nothing as done unless you actually looked at it.
- `round-brawler-v11\README.md`: every file in the pack and what it is for.

Start with batch 1, then stop for review.

---

## For Claude, on import (not for ChatGPT)

1. **Review** against this brief: timings against `client/sim/move_set.gd`, the clip and rig versions against what `import_art.py` reads, the looks at 60 px, each level.json's reach limits and hazard types, the mirror rule.
2. **Roster:** `tools/import_art.py <v6> <v7> <v9> [<v10>] <v11>`; the new `harsh` replaces the monkey whole (the user chose this on 2026-12-25), so check that no old file of `characters/harsh` or `arenas/harsh` survives in `client/assets` (old v6, v7, v9 and v10 files with other names would), drop the monkey's foley (`harsh.monkey_pat`, `harsh.scramble_swish`) and his "Comedy Brawler" role, and note that the `harsh` stage changes layout (goldens, and saved rooms that name it). Check everything that assumes 31 fighters (38 now): the character creator's mix ("the four each one of the 31" in ArenaProtocol.cs), the pickers, CPU casts, the royale name cache, `test_*` counts. Raise the room protocol if the wire format's allowed ids change.
3. **Arenas:** `tools/gen_arena_stages.py` reads one pack; teach it to merge packs or point it at a merged copy, then rewrite the goldens (`arena_stages.json`) and check the C# reachability test at both level sizes (the 1.25x big level).
4. **Special power (sim work, both sims, spec first):** a design note for grab, lift, carry and throw: the button, who can be grabbed, mash to escape, carry speed, throw launch for Veer (flat) and Dewashish (arc), what hazards and hits do to a carrying pair, CPU use. Match the clip timings here (grab connects on frame 10 of 36, lift 20, throw releases on frame 12 of 34). New `Fighter` state goes in `copy_from()` and the checksum; bump `SIM_VERSION` and the protocol; tests including rollback.
5. **Drawing:** load the `hold` track and draw the held fighter there with `shared/held`; `thrown` during the launch; the hands' `blaster` texture for Raj and Jisoo (own clips only, hidden while a weapon is held); the `<id>-throw` effect.
6. **Sounds:** the pack has none. Give the eight (Harsh's anew) voices and foley from `synth_sounds.gd` pools, and each arena music from an existing track until there is more.
7. Tests, both smokes, `shot_weapons.gd` on each new arena (normal, and `15 --teams --big --size=2400x1080 --touch`), then the phone bench: 15 fighters must still hold 60 fps.
