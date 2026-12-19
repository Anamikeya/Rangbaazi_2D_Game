# Task: make every hit in RANGBAAZI feel like a hit

RANGBAAZI is a 2D platform brawler with 31 round fighters and 100 weapons. You made its art packs. The game plays them on web and Android at 60 frames per second. I want the weapon impacts and hit animations to be properly juicy: a hammer should flatten the fighter, a bat should crush them sideways and fling them, and every hit should squash, stretch, overshoot and settle.

## Where to work

- **Write everything here, and nowhere else:** `C:\Users\user\Documents\ChatGPT\Rangbaazi\game-art\round-brawler-v8\`
- Read only: `C:\Users\user\Documents\ChatGPT\Rangbaazi\game-art\round-brawler-v6\` (the full pack) and `C:\Users\user\Documents\ChatGPT\Rangbaazi\game-art\round-brawler-v7\` (changes on top of it; where both have a file, v7 is the current one). Don't change either.
- Don't touch the game's code at `D:\AI\Rangbaazi`. Claude puts your files into the game.

v8 is a **delta pack**: only new or changed files, in the same folder layout as v6.

## What is wrong now

Look at `round-brawler-v6/review/shared/hit_impact_heavy.png` first.

1. The heavy hit is **one frozen pose**, with the body squashed only to 1.12 x 0.88. On a phone nobody sees it.
2. Every weapon uses that same pose. A sledgehammer, a katana and a grenade all look like a slap.
3. **Most of the 31 fighters are still smiling while they are being hit.**
4. The extra faces were made by pasting a second pair of eyes and a second mouth over the first, so the game had to switch them off.
5. There is one small hit sprite per fighter, the same for every weapon.

## The animation principles to use

- **Squash and stretch, with volume kept.** If the body gets wide it gets short. Keep scaleX x scaleY between 0.65 and 1.15 at the biggest crush, and 0.85 to 1.15 everywhere else (`blast` may go up to 1.8).
- **Exaggeration.** A fighter is only about 60 to 90 pixels tall on a phone. If a pose looks slightly too much at full size, it is right.
- **Timing.** Fast into the hit (1 to 2 frames), hold, then fast out. No slow, even blends.
- **Overlap and follow-through.** Body first; hands 1 to 2 frames later; feet after that. They never all arrive on the same frame.
- **Overshoot and settle.** Out of the crush, go past the normal shape the other way, then back, each swing smaller than the last.
- **Arcs.** Hands and feet travel on curves, not straight lines.
- **Anticipation**, for the attacker: a clear wind-up against the direction of the swing.
- **Clear silhouette.** Each hit type must be recognisable as a solid black shape.

## Data format (unchanged from v6)

Use the JSON clip format of `round-brawler-v6/shared/anim/hit_impact_heavy.json` exactly, with the rules in `round-brawler-v6/docs/CLAUDE_HANDOFF.md`. The important parts:

- 60 fps. `tracks` for `head` (this is the whole round body), `frontHand`, `backHand`, `frontFoot`, `backFoot`. Each key has `frame, x, y, rotation, scaleX, scaleY, opacity, easing`.
- `"positionMode": "rest_offset"`: x and y are offsets from the part's rest position. Negative y is up. Rotation is in radians.
- Easings: `linear, step, in, out, in_out, out_back, out_elastic`. Nothing else works.
- The easing on a key describes how to arrive **at** that key.
- Body: 144 x 144, its middle 102 above the floor. **Nothing may go below the floor.** When the body is squashed flat, move its middle down so it sits on the floor: at scaleY 0.42 its middle is about 30 above the floor, so y is about +72.
- `"rootMotion": false`. The game moves the fighter; you only move the parts.
- No new body parts, bones or mesh deformation. The game can only move, turn and scale the five pieces and swap pictures.

**One scene for everything:** the fighter being hit faces **right**, the attacker stands on the **right**, and the blow travels to the **left** (or down, or up). The game mirrors it for the other side. Reactions and effects must agree on this.

## Part 1: twelve hit reactions

Files: `shared/anim/react_<type>.json`, each **34 frames**, not looping.

The game freezes both fighters for 4 to 10 frames on a hit, so every reaction has the same timeline:

| Frames | What happens |
|---|---|
| 0 | Contact. Already clearly deformed; never the normal pose |
| 2 | The biggest crush, at the scale in the table below |
| 2 to 9 | **Held** during the freeze, with only a tiny further squeeze. The freeze can end at any frame from 4, and the game then jumps straight to frame 10, so frames 4 to 9 must all look nearly the same (`shock` jitters instead) |
| 10 to 12 | Release: a big stretch along the direction of the launch |
| 13 to 20 | Overshoot the other way, hands and feet trailing |
| 21 to 33 | Two or three smaller wobbles, ending exactly on the first frame of `shared/anim/hitstun.json` |

Small hits are cut off as early as frame 18, so the best poses must come before that.

| Type | Direction of the blow | What the player should see | Body scale at frame 2 | Weapons |
|---|---|---|---|---|
| `crush` | Straight down, from above | The hammer hit. Body flattens into a wide pancake on the floor, eyes squeezed to slits, hands and feet squirt out to the sides. On release it springs up tall and thin, past full height, then wobbles. | X 1.60, Y 0.42 | Belan, Balti, Sil-Batta, Gada, Sledgehammer, Anvil, Thunder Hammer, Tiffin Stack, Gas Cylinder |
| `slam` | Sideways | Crushed against the blow like a ball against a wall: thin across, bulging tall, face pushed in. On release it stretches long the way it is sent, limbs dragging behind. | X 0.55, Y 1.40 | Baseball Bat, Bowling Ball, Boomerang, Boxing Gloves, Plank, Tawa, Chimta, Chakla, Chappal, Jhaadu, Bathroom Mug, Steel Tumbler, Parat, Charpai, Cricket Bat, Hockey Stick, Cricket Ball, Badminton Racket, Rake, Chicken, Trout, Lathi, Wrench, Cannon, Spring Glove Launcher, Rubber Chicken Launcher, Gauntlet punch, Thrown charpai |
| `uppercut` | Up from below | Bottom pushed in, body bulges over the fist, head snaps back. On release, a long vertical stretch with feet trailing. (Up heavy, and any hit that sends a fighter nearly straight up.) | X 1.35, Y 0.60 | up heavy; nearly vertical hits |
| `pop` | Sideways, tiny | A quick dent and flinch. It repeats many times a second, so it must be small, and read even when cut off after 4 frames. | X 0.86, Y 1.10 | Uzi, Slingshot, Tommy Gun, AK-47, Burst Rifle, Minigun |
| `slash` | Along the blade, diagonal | Body shears along the cut, twists, one hand flung high. Never cut the fighter: no wounds and no blood. | X 1.35, Y 0.70, body rotated about 0.5 | Ninja Stars, Thali, Talwar, Chakram, Katana, Broadsword, Cutlass, Chainsaw |
| `pierce` | Sideways, at one point | A narrow hit: body caves in around the point and folds over it, hands and feet thrown towards the attacker. | X 0.62, Y 1.22 | Bow, Pitchfork, Katar, Spear, Trident, Crossbow, Blow Darts, Sniper Rifle, .357 Magnum, Venom Dart Launcher, Thrown spear |
| `blast` | Outwards from below | Puffed up round like a balloon, limbs spread like a star, eyes huge. On release it snaps small, then stretches away from the blast. | X 1.38, Y 1.30 (the one type that may gain volume) | Shotgun, Cherry Bombs, Mines, Homing Missile, Black-Hole Bomb, Stick Grenades, Pressure Cooker, Matka, RPG, Grenade Launcher, Dhol, Confetti Cannon, Decoy Crate, Crate Detonator, Dark Energy, Sonic Speaker, Thrown gas cylinder |
| `shock` | In place | Rigid star pose that jitters between two poses every 2 frames while frozen. On release it drops limp. | X 0.80, Y 1.25, then X 1.18, Y 0.85 | Taser, Ray Gun, Swap Ray, Gauntlet bolt, Thunder wave |
| `burn` | From below | Leaps as if sat on a stove: tall stretch, hands flapping, feet pulled up. | X 0.78, Y 1.28 | Chai Kettle, Flamethrower |
| `freeze` | Inwards | Shrinks and stiffens, arms clamped in. On release it shivers with a fast, small side-to-side. | X 0.82, Y 0.86 | Freeze Ray, Snowballs |
| `splat` | Sideways, wet | Soft and slow: body dents and wobbles like jelly, at least three visible wobbles after release. | X 0.72, Y 1.24 | Lota, Toxic Goo Launcher, Stink Cloud Capsule, Pichkari, Colour Powder Pouch, Banana Peel, Glue Gun |
| `snare` | Inwards, or towards the attacker | Pinched at the waist and dragged: the body leads and the limbs trail. | X 0.68, Y 1.18 | Mouse Trap, Net, Pankha, Magnet Gun, Health Leech, Venom Trap, Gravity Gun, Gauntlet pull |

Bare fists: the jab uses `pop`, neutral and side heavies use `slam`, the up heavy uses `uppercut`, the ground slam uses `crush`.

Face slots, in `textures` for `head`: `crushed` at frame 0, `hurt` at frame 10, `dizzy` at frame 24. For `pop` use `hurt` throughout.

## Part 2: real pain faces

For all 31 fighters, **redraw the whole head picture** three times:

- `hurt`: eyes screwed shut or wincing, gritted or open mouth.
- `crushed`: the moment of impact. Eyes bulging or squeezed to lines, cheeks puffed, mouth squashed.
- `dizzy`: unfocused spiral or crossed eyes, wobbly mouth.

Rules:

- **One pair of eyes and one mouth.** Erase the old face and paint skin, fur or metal under it. Never paste a face on top of a face.
- Nobody smiles.
- Same head, hat, hair, colours, outline, canvas size and position as that fighter's neutral head, so swapping pictures doesn't make it jump.
- Keep each fighter's own features. Masked fighters show it in the eyes; the robot and visor fighters show it on the screen or visor (static, X shapes, a cracked line); the one-eyed robot shows it with its eye.

Files: `characters/<id>/art/head-hurt-v8.webp`, `head-crushed-v8.webp`, `head-dizzy-v8.webp`, transparent WebP, at most 30 KB each. Also deliver each fighter's full `rig.json` (start from v7's if it has one, otherwise v6's) with only these three entries of `parts.head.textures` changed or added, as paths from the pack's root. Keep the ids and folder names exactly.

## Part 3: twelve impact effects

Files: `effects/impact/<type>.webp`. Each is **one row of 8 frames, 256 x 256 each** (2048 x 256 in all), transparent, at most 120 KB.

- Hand-drawn cartoon shapes in the style of the fighters: bold dark outline, flat colour, one highlight. No soft glows, no realistic smoke, no text.
- **Frame 0 is the biggest and brightest.** Impacts start at full strength and then break up; they don't grow slowly.
- The shape must change on every frame. Don't fade or scale one picture.
- The point of contact is at the middle of every frame. Leave 8 empty pixels around the edge.

| File | What it shows |
|---|---|
| `crush.webp` | Flattened dust ring along the floor, cracked-floor star, chunky sparks thrown up and out |
| `slam.webp` | Big spiky star with a hard white core, speed lines shooting away from the hit |
| `uppercut.webp` | Tall upward burst, a curved sweep under it |
| `pop.webp` | Small four-point spark, gone in 5 frames |
| `slash.webp` | One long tapered crescent, with a few slivers flying off its end |
| `pierce.webp` | Thin bright needle flash through the hit, small ring at the entry point |
| `blast.webp` | Cartoon fireball: flash, round puffs, then smoke breaking into curls |
| `shock.webp` | Jagged bolts around the body, crackling between two shapes |
| `burn.webp` | Licks of flame rising, ending in a smoke puff |
| `freeze.webp` | Ice shards closing in, then a frosty burst |
| `splat.webp` | Thick paint splat with drips and round droplets. Draw it white and light grey: the game colours it |
| `snare.webp` | Rings closing in on the body |

Also `effects/impact/impact.json`, with one entry per type: `{"file": "crush.webp", "frames": 8, "cell": 256, "hold": [2,2,2,3,3,3,3,3], "anchor": [0.5, 0.5]}`. `hold` is how many game frames each picture stays up. `pop` should finish in 5 game frames and the rest in 16 to 24.

## Part 4: leftover marks

Small pictures the game sticks on a fighter for a second after a big hit. Files: `effects/marks/<name>.webp`, 128 x 128, transparent, at most 12 KB: `bump` (cartoon lump with a plaster), `stars` (three little stars that the game will circle round the head), `soot` (smudge), `frost`, `splat` (white and light grey, coloured by the game), `sparks`.

## Part 5: ten weapon swings

Today a fighter with a weapon borrows a bare-fist punch. Files: `shared/anim/weapon_<style>.json`, each **40 frames**, not looping, with **the strike on frame 16**. The game stretches the wind-up and the recovery to fit each weapon's own speed, so keep frame 16 exact.

- 0 to 11: anticipation. Lean and squash **against** the swing, weapon drawn right back, and a short hold at the end.
- 12 to 15: fast move into the strike, body stretching along the arc.
- 16 to 19: the strike. Weight thrown into it. It is held during the freeze, so it must look strong as a still.
- 20 to 39: follow-through past the target, then settle to rest.

Add one extra track, `weapon`, with the same keys: rotation about the hand that holds it (0 points forward, negative is up) and scaleX / scaleY for a small stretch on the fast frames.

Styles: `smash` (overhead, two hands: hammers, gada), `swing` (bats, planks), `sweep` (low), `slash` (swords), `thrust` (spears), `punch` (gloves), `shoot` (light guns, small kick), `heavy_shoot` (shotgun, sniper, RPG: the body is shoved back), `throw`, `place` (traps, mines).

## Limits

- Change nothing about gameplay: no damage, reach, hitbox or timing data.
- Original work only: no real film titles, songs, actors' likenesses, deities, or characters and effects copied from other games.
- Cartoon slapstick: no blood, wounds or gore.
- The whole of v8 under 8 MB, not counting `review/`.

## Work in two rounds

**Round 1, then stop and wait for my approval:** reactions, effects and swings for `crush`, `slam`, `slash` and `blast` (swings `smash`, `swing`, `slash`, `heavy_shoot`), and the three faces for `shahn`, `vinayak`, `chandan`, `akmal`, `shubham` and `siraj`.

**Round 2, after I approve:** everything else.

## What to show me

In `review/`:

- `impact-preview.html`: opens by double-clicking, with no server. Pick a type and a fighter; it plays attacker, freeze, reaction and effect together at 60 fps, with slow motion (25%), single-frame stepping, and an option to show the fighter at 80 pixels tall.
- `react_<type>.png`: frames 0, 2, 9, 10, 12, 15, 20 and 33 in a row, on at least 4 fighters, with the same poses as black silhouettes underneath.
- `faces.png`: neutral, hurt, crushed and dizzy side by side for every fighter finished so far.

And `docs/REVIEW_STATUS.md` with two separate columns: what a script counted, and what you actually opened and looked at. Check before you deliver:

- every react clip is 34 frames and every swing is 40, with only the allowed easings;
- frame 2 matches the body scale in the table to within 0.05;
- nothing is below the floor on any frame;
- frames 4 to 9 are nearly the same pose (except `shock`);
- all 12 reactions are clearly different from each other as silhouettes;
- every face has exactly one pair of eyes (or that fighter's usual number) and one mouth, and nobody is smiling.

If something is unfinished or doesn't look good, say so plainly. Don't report it as done.
