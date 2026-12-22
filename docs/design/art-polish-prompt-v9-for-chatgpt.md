# Art polish pack v9: the prompt for ChatGPT

Written 2026-12-20, after the owner pass v2 on the weapons. Copy everything below the line into ChatGPT. When the pack comes back, Claude reviews it and imports it (see "For Claude, on import" at the end; that part is not for ChatGPT).

---

You are the artist and animator for **RANGBAAZI**, an original 2D cartoon platform brawler for phones (Android) and the web. Up to 15 round cartoon fighters fight with 100 silly everyday weapons. Your job is a **polish pack**: better art and better animation for things that look weak now. You make it as a **delta pack**: a folder holding only new or changed files. The game's own programmer (Claude) then reviews it and puts it in the game.

## Folders

- All art packs are in `C:\Users\user\Documents\ChatGPT\Rangbaazi\game-art\`.
- **Make your pack in `C:\Users\user\Documents\ChatGPT\Rangbaazi\game-art\round-brawler-v9\`.** Write nothing anywhere else. Never change the other packs, and never touch `D:\AI\Rangbaazi` (the game's code).
- Read these first. They show the exact formats, and your files must match them:
  - `round-brawler-v6\` is the base pack. Look at `characters\aman\rig.json`, `characters\aman\art\`, `characters\aman\anim\jab.json`, `shared\anim\`, `effects\aman-hit.webp`, `levels\aman\arena-art.json`, and `docs\CLAUDE_HANDOFF.md`.
  - `round-brawler-v7\` is the last delta pack, which sits over v6. Look at `docs\REVIEW_STATUS.md` and `docs\MOTION_CARDS.md`, and copy its way of shipping only changed files.
  - `round-brawler-v3\STYLE_GUIDE.md` is the style. `round-brawler-v3\weapon-atlas.json` lists the 100 weapon keys (w001 to w100) with each weapon's grip point and draw size.
  - `round-brawler-v8\docs\approved-brief.md` is an older brief. Only its **pain faces** part is still wanted (part B below). Ignore the rest.

## How your files get into the game

- The import copies only these folders from your pack: `characters\`, `shared\`, `levels\`, `effects\`, `weapons\`, plus the root files `characters.json` and `effects.json`. It also reads the new `fx\` folder and `fx-manifest.json` described in part A.
- If your file has the same path as a file in v6 or v7, yours replaces it **whole**. A JSON file is never merged, so a changed `rig.json` or clip must be complete.
- Nothing is checked on import. A wrong path or a missing image just disappears from the game, so check every path yourself.
- Keep every id and file name exactly as v6 uses them. Don't add parts, bones or mesh deformation to the rigs.

## Style (keep it exactly)

- Each fighter is one round head-body, two small floating hands and two small feet. No torso, neck, arms or legs. Identity comes from hats, hair, ears and antennae.
- A bold near-black outline (`#1d1526`), flat saturated colour, and at most one shadow shape. Effects get a white or very light core so they read on light skies.
- Things must read when **small**: a room of 15 shows the whole level on a phone, so a fighter can be about 60 px tall. Use thick outlines, big shapes and strong silhouettes, not fine detail.
- Original content only: no real films, songs, dialogue, actors, brands or logos, and no deities. **No blood or gore anywhere**: hits are cartoon (stars, sparks, sawdust, dust, squash). English/Latin lettering only.
- The game scale is 72 px per metre. A fighter is about 1.6 m tall.

## Fighters (31; use the ids, the names are only for you)

abbas, abhishek, akmal (shown as **Simran**, the Portal Ghost), akshat, aman, ankit, artha (shown as **Chandan**, the Precision Ace cyborg), avipray (**Abhipray**), ayush, chandan (shown as **Akhmal**, the Slime Trickster), devanshu, faiz, faizal, harsh, maaz, manish, nikhil, rajat, rishabh, saklan (**Saqlain**), salik, sarthak, shahn (**Shan**), shraddha, shubham, simran (shown as **Aastha**, the Disc Duelist cat), siraj, suhani, tushar, unnati, vinayak.

Note: v7's REVIEW_STATUS.md and MOTION_CARDS.md swap simran and chandan. The list above is right.

## What the game already does (don't draw these)

- The game itself makes hit reactions, weapon swings, the impact bursts, the springs on hair and ears, leaning with speed, landing squash, hit-stop shake and tumble spin. Don't keyframe any of that.
- It also draws the black hole's dashed escape ring, the glue strand between fighters, particles, damage numbers and health bars.

## The work, in order of value

Work in the batches below. **After each batch, stop**: write the review sheet for it and wait for approval before starting the next batch.

### Batch 1. Weapon and status effects (the most wanted)

New sprites for effects the game now draws with plain shapes. They go in `round-brawler-v9\fx\`.

Format for every effect:
- **One horizontal strip per effect**, PNG or WebP with transparency. Frames are equal squares laid left to right: 1 frame for a still decal, 4 to 6 frames for an animation (the game plays them on twos, at 30 fps).
- Frame size: 128x128 for small things (on a head, on feet), 256x256 for big things (bursts, the black hole, the road roller). Draw centred, with the anchor point noted in the manifest.
- List every strip in `round-brawler-v9\fx-manifest.json`, in this shape:

```json
{
  "version": 1,
  "pxPerMetre": 72,
  "effects": {
    "chicken-poof": {"file": "fx/chicken-poof.webp", "frames": 6, "frameSize": 256, "anchor": [0.5, 0.5], "loop": false, "sizeMetres": 2.6, "notes": "burst when the chicken pops"}
  }
}
```

- `anchor` is where the effect sits on its target (0..1 of the frame; for a head piece, the point that touches the top of the head). `sizeMetres` is how wide the frame is drawn in the game.

Make these (name, frames, what it is):

1. `chicken-poof`, 6: the wind-up chicken pops in a big white puff with feathers flying out. It must be bold and easy to see on a light sky. Right now it is faint and nobody notices it.
2. `chicken-walk`, 4: the wind-up toy chicken waddling (side view, facing right), with a key turning in its back. Draw it at 256 px, because the game grows it from 0.6 m to 2.4 m before it pops.
3. `ice-block`, 3 stills: a fighter-sized ice block, full, half-melted and slush. It's drawn over a frozen fighter, so make it see-through enough to show them inside. Also `ice-drip`, 4.
4. `glue-splat`, 3 stills: gooey glue blobs that stick on a fighter (off-white or pale yellow, glossy).
5. `shuttle-on-head`, 1: a badminton shuttlecock stuck point-down in the top of a head, slightly tilted.
6. `floor-crack`, 1: a cartoon dent and cracks in the floor under a flattened fighter (256 wide).
7. `road-roller`, 4: a heavy cartoon road roller rolling right, about 1.3 m tall, with a turning drum. It flattens everyone in its path.
8. `word-stamps`: one still each, 256 wide, of the comic words **HOME RUN!**, **CRACK!**, **POOF!**, **CANCELLED!**, **WHEE!**, **CLANG!**, **KO!**, **STRIKE!** and **SPAGHETTIFIED!**. Chunky cartoon lettering, a thick dark outline and bright fills, each with its own colour and energy.
9. `black-hole`, 6 loop: a swirling dark-purple core with spiral arms and sparkles, drawn at 256. Also `black-hole-implode`, 5: it collapses to a point, then a flash.
10. `stuck-arrow`, 1: an arrow shaft with fletching, as if stuck in something (the point hidden).
11. `mouse-trap-feet`, 1: a mouse trap snapped shut on a fighter's feet.
12. `shiner`, 1: a swollen purple cartoon eye bruise (for the boxing gloves). Cartoon, not gory.
13. `flame-loop`, 4: cartoon flames that cover a body, for anyone who is burning.
14. `tiffin-food`, 5 stills: roti, laddoo, samosa, jalebi and idli, each a small thrown food piece.
15. `cannonball`, 1: an iron cannonball with a little shine; and `cannon-smoke`, 4: the puff behind it.
16. `raygun-charge`, 4: a glowing orb growing at the muzzle; and `raygun-beam-cap`, 1: the bright end of the laser beam.
17. `lightning-bolt`, 4: a cartoon bolt striking down onto a fighter.
18. `bucket-on-head`, 1: a metal bucket (balti) jammed over a head, with eye slits. The fighter is still dazed with stars going round.
19. `dizzy-stars`, 4 loop: little stars and birds circling a head.
20. `snowflakes`, 4 loop: snowflakes circling a head (a snowball stun).
21. `mine-planted`, 2: a small mine on the floor with its light off, then on.
22. `chakram-clamp`, 1: a metal ring clamped round a fighter's middle, drawn as front and back halves so the fighter shows between them. Put both halves in the one strip as 2 frames, back first.
23. `poison-bubbles`, 4 loop: small green bubbles rising off a poisoned fighter.

### Batch 2. Weapon pictures that no longer match

A weapon picture is `round-brawler-v9\weapons\<key>.webp`. Rules:
- Keep each weapon's proportions, and its grip at the same place as in the current picture (`round-brawler-v3\weapon-atlas.json` gives the grip and draw size; v7's `w011.webp` is an example). Facing right, transparent background, at most 256 px wide.
- Only the keys w001 to w100 work.

Redraw these, bigger and bolder, with a thick outline so each reads at phone size:
- **w011 Belan** (a rolling pin): now drawn 1.9 m long in hand, so redraw it long and chunky.
- **w006 Bowling Ball**: now nearly as big as a fighter (1.3 m), so it needs a big, clean, shiny ball that holds up when drawn large.
- **w003 Plank**: a sturdy wooden plank. In `fx\` also add `plank-broken`, 1 frame: the snapped half, with a jagged end.
- **w036 Pitchfork** and **w049 Trident**: these are now thrown like javelins. Draw them so they read well flying point-first. Also add `fx\javelin-trail`, 4: speed lines behind a thrown spear.
- **w016 Chappal** (a slipper): thrown spinning. Also add `fx\chappal-spin`, 4: the slipper spinning.
- **w018 Balti** (a bucket).
- **w007 Trampoline**: now 2.4 m wide and low (about 0.6 m tall).
- **w038 Chicken**: the wind-up chicken, the same design as `chicken-walk`.
- **w069 Cannon**: a 1.4 m cannon barrel.
- **w076 Ray Gun** and **w077 Freeze Ray**: they should look different from each other at a glance (warm versus icy).
- **w089 Glue Gun**, **w070 Mines** and **w098 Black-Hole Bomb**.

### Batch 3. Pain faces for all 31 fighters

The game turned off the pack's extra faces. They pasted a second pair of eyes and a second mouth over the face, so the fighter showed two faces.

- For each fighter, draw **the whole head again** with one new expression, on the same canvas and in the same position as the fighter's `head-neutral.webp`. It must have one pair of eyes and one mouth.
- Draw these expressions: `hurt` (wincing), `dizzy` (spiral eyes and a wobbly mouth), `happy`, `effort` (gritted teeth) and `smug`.
- Save them as `characters\<id>\art\head-<expression>.webp` and ship a complete `rig.json` that points the head's slots at them. Keep everything else in that rig.json exactly as it is in v6 (or v7, where v7 has one).
- Each face is at most 30 KB.
- Also add a `flat` face, the pancake face (X eyes and a squashed grin) for a fighter flattened by a hammer. Save it as `head-flat.webp` and add a slot named `flat` for it.

### Batch 4. Fix moves that look the same

v7's review lists 214 pairs of poses that are nearly the same. 94 of them are in fighters other than the four pilots: air_jump 18, dodges 6, attacks 70.

- Rework those clips so each attack has a clear, readable wind-up, strike and follow-through, true to that fighter's body.
- **The timing is fixed and must not change** (60 fps, counted from frame 0):
  - jab: 15 frames, striking on frame 4.
  - neutral_heavy: 40, striking on 14.
  - side_heavy: 45, striking on 16.
  - up_heavy: 40, striking on 6.
  - down_heavy: 38, striking on 12.
  - dodges: 24 each.
  - The strike pose sits on the first active frame and must read as a still, because the game freezes on it during hit-stop.
- No root motion, and nothing below the floor.
- `ko_blastoff` must not reuse the defeat poses.
- Ship each changed clip whole, as `characters\<id>\anim\<clip>.json`.

### Batch 5 (only if there is time). Placeholder arena pieces

These were made with stand-in art after the image quota ran out. Redraw them in the arena's own style and at the same sizes: the platforms and hazards of **salik**, **faiz** and **unnati**, and the hazard states (idle, warning, active, cooldown) of **tushar**, **rishabh** and **ankit**.
- Don't change any `level.json`. That is the gameplay layout.

## Size and speed

- The game must hold 60 fps on a mid-range Android phone. Use one image per effect frame, no huge canvases, and no stacked layers.
- The whole pack, without `review\`, stays under **10 MB**. Use WebP where you can. Each face is at most 30 KB, each fx strip at most 150 KB, each weapon at most 40 KB.

## Review sheet (needed for every batch)

- Put contact sheets in `round-brawler-v9\review\`: every new picture on a light sky and on a dark sky, shown at game size (a fighter 60 px tall) and at 2x.
- Write `round-brawler-v9\docs\REVIEW_STATUS.md` with one row per file. It has two columns: **"script checked"** (size, frames, path exists) and **"looked at"** (you viewed the picture). Mark nothing as done unless you actually looked at it.
- Write `round-brawler-v9\README.md` that lists every file in the pack and what it is for.

Start with Batch 1, then stop for review.

---

## For Claude, on import (not for ChatGPT)

When the v9 pack comes back:

1. Review it against this brief and `REVIEW_STATUS.md`, and open the review sheets.
2. **Weapons:** add `"round-brawler-v9"` to the front of `CUT_PACKS` in `tools/cut_weapons.gd`, then run it.
3. **fx:** the game has no loader for `fx/` yet. `art_library.gd` loads only `effects/<look>-<hit|dodge|landing>`. To use the fx:
   - teach `tools/import_art.py` to copy `fx/` and `fx-manifest.json`;
   - add an fx loader;
   - swap the shape drawing in `arena_view.gd` (`_feathers`, `_draw_statuses` chill, `_draw_stuck`, `_draw_shuttle`, `_draw_floor_crack`, `_draw_banner`, the hole, the road roller) for the sprites. Keep one draw_texture per effect, and keep the particle and FX caps.
4. **Faces:** turn `PACK_FACES` back on in `fighter_painter.gd` only after checking that the faces are whole heads. Add a `flat` slot for the pancake.
5. **Run the import:** `python tools/import_art.py <v6> <v7> <v9>`. Then run the tests, the smoke tests, the shot tools and a frame-rate check on the phone.
