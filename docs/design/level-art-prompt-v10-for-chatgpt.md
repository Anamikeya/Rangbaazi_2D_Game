# Level art pack v10: the prompt for ChatGPT

Written 2026-12-21. It comes from looking at every arena's current art: all 31 merged from v6 and v7, with each layer, platform piece and hazard state checked against the collision platforms. The contact sheets from that check are in the session scratchpad `arena_audit/`. Copy everything between the two lines into ChatGPT. The part at the end is for Claude.

---

You are the background and level artist for **RANGBAAZI**, an original 2D cartoon platform brawler for phones (Android) and the web. Up to 15 round cartoon fighters fight on one screen. There are 31 arenas, and many of them look unfinished: blurry, too busy behind the fighters, or full of stand-in pieces. Your job is to **repaint the level art** as a **delta pack**: a folder holding only new or changed files. The game's programmer (Claude) reviews it and puts it in the game.

## Folders

- All art packs are in `C:\Users\user\Documents\ChatGPT\Rangbaazi\game-art\`.
- **Make your pack in `C:\Users\user\Documents\ChatGPT\Rangbaazi\game-art\round-brawler-v10\`.** Write nothing anywhere else. Never change the other packs, and never touch `D:\AI\Rangbaazi`.
- The current arenas are in `round-brawler-v6\levels\<id>\`. Where `round-brawler-v7\levels\<id>\` has the same file, v7's version is the one in the game. Each arena folder holds:
  - `arena-art.json`, `level.json` (the gameplay layout);
  - `layers\` (far, mid, near, foreground);
  - `platforms\` (left, middle and right pieces for three kinds);
  - `hazards\` (each hazard in several states).
- Read `round-brawler-v6\levels\shahn\` (Rookie Rooftops, one of the best now) and `round-brawler-v6\levels\aman\arena-art.json` to see the exact format. The style guide is `round-brawler-v3\STYLE_GUIDE.md`.

## How the game draws a level (follow this exactly)

- **The level** is 1280 x 720 "level pixels", and **40 level pixels are 1 metre**. A fighter is about 1.6 m, or 64 level px, tall. Each level's floor top is at y = 650.
- **`level.json` is gameplay. Never change it.** Copy it into your arena folder unchanged, because the game only takes an arena that has both files.
  - The platforms' positions come from its first layout. The game draws each platform itself, from your platform pieces, exactly on its collision box.
  - **So never paint platforms, ledges, stairs, balconies, walkways or anything standable into the background layers.** Players will try to stand on them. That is the biggest problem now: 25 arenas have painted ledges that don't match the real platforms.
- **Layers** are drawn in `arena-art.json` order, sized by their `width`/`height` in level px. The texture can be any resolution with the same shape, so **paint them at 2560 x 1440** (twice the level size) to keep them sharp on phones, where they now look soft.
  - `far` (parallax about 0.16, z -30): the sky and distant scenery. Fully opaque, no holes.
  - `mid` (about 0.38, z -20): a **separate painting** of things at middle distance, on transparency, mostly at the sides.
  - `near` (about 0.68, z -10): close framing at the screen edges, on transparency. Keep the middle of the fighting area clear.
  - `foreground` (z 20, parallax 1.08): a strip in front of the fighters at the bottom, width 1280 and height 40 at y 680. Paint it at 2560 x 80. It's the arena's own edge: a grass fringe, dock planks, a carpet edge, a rope barrier.
  - **Each layer must be its own painting.** Right now in 24 arenas, mid and near are just pieces cut out of the far picture with slanted edges, so when the camera moves the same building shows twice and the cut lines show. Never do that.
- **The sky** (`"sky"` hex in arena-art.json) fills everything above the far layer, and the top of the far layer fades into it over 1.5 m. Make the top of `far` match that colour, and give it clouds, stars or distant detail, not a flat empty band.
- **The big level for 15 players** is wider. The game widens each layer by cutting it at the middle (x = 640 in level px) and mirroring the area around the middle outward. On wide phone screens the outer edges are mirrored too.
  - **So the middle third of every layer must look fine mirrored.** Put nothing lopsided near the centre: no single moon, tower, statue, scoreboard or emblem there. Either make the centre symmetric (a gate, an arch, a curtain) or keep it plain.
  - Put big landmarks out at the sides, and let the outer edges continue naturally.
- **Platform pieces**, for each of `primary`, `secondary` and `steps`:
  - Make `left`, `middle` and `right` pictures. The top row of the art is the walking surface, and the art hangs below it.
  - In `platformPieces`, `capWidth` and `tileWidth` give the drawn widths in level px, and the drawn height follows the left cap's shape. Keep all three pictures the same height, and paint them at 4x (for example a 20 x 24 level-px cap is 80 x 96 px).
  - **`middle` must tile seamlessly left to right.** The caps must butt cleanly against it, with no slivers of neighbouring pieces, no white fill and no gaps.
  - Make them thick and readable (at least 0.6 m drawn), clearly darker or lighter than the background behind them, and in the arena's theme. Make the three kinds visibly different.
  - `platformAssignments` says which platform id uses which kind. Keep it, or set it sensibly.
- **Hazards** are drawn at the `width`/`height` in `hazardArt`. The game uses **four states: `idle`, `warning`, `active` and `cooldown`.**
  - Draw every state of a hazard **on the same canvas size, with the object in the same place**, so it doesn't jump between states. Use 512 x 512 with transparency.
  - The four states must be clearly different at phone size:
    - idle: calm;
    - warning: a glow, flashing or a tell that it's about to fire;
    - active: the effect happening;
    - cooldown: spent, smoking or recharging, and different from idle.
  - No text or labels in the art. No crop bleed from neighbouring sprites, no white boxes, no stray lines at the frame edges.
  - Other state names may stay, but they aren't drawn.
- **Read at phone size.** A room of 15 shows the whole level on a 2400 x 1080 phone, so fighters are small and the background must stay **quiet behind the fighting area**: lower saturation and contrast at the middle heights where people fight, with stronger colour at the top and the edges.
  - The fighters are bright, saturated and outlined in near-black (`#1d1526`), so the background must never compete with them. Platforms and hazards may be bolder than the background.
- `ambientLoops` and `eventReactions` aren't used by the game. Leave them out.

## Rules for content

- Everything original: no real brands, logos, films, sports teams, signs with real words, or deities, temples or religious statues. No blood.
- No readable text anywhere in the art. Signboards and scoreboards may have shapes or symbols only.
- Indian everyday settings in a bright cartoon style, as in Rookie Rooftops: rooftops, kitchens, mohallas, markets, terminals.
- Keep each arena's theme and title. Two exceptions: if a title doesn't fit, say so in the review notes. And "Steel Courtyard" (simran) has no steel in it, so add steel gates and grilles.

## Each arena: what is wrong now and what to do

The ids are folder names. Do them in the batch order below, weakest first.

**Batch 1 (the weakest eight)**
1. **artha, "Sightline City"** (neon rooftop transit deck). Hazards: sightline, glass, conveyor.
   - The hazards are all the same flat blue square. Paint them:
     - sightline: a scope beacon whose active state shows its laser line;
     - glass: a pane going intact, then cracked, then shattered;
     - conveyor: a belt with direction arrows.
   - Make separate layers, shrink the huge purple floor, and keep the ring tower off-centre.
2. **vinayak, "Water-Tank Terrace"** (city rooftop with water tanks).
   - The layers are faint, see-through haze with no sky.
   - Paint an opaque sky and skyline (`far`), and tanks and stairwell huts on **both** sides (`mid`). Take the haze out of `near`.
   - Make the platforms rooftop parapets and tank catwalks.
3. **faizal, "Neon Greenhouse"** (alien greenhouse lab).
   - Its glass and gust hazards have wrong text labels baked in ("Disabled", "Diluted", ...). Redraw every state without text.
   - Spore frames are cut off at the base.
   - Make matching caps and middles for each platform kind; the steps middle is now a blurry smear.
   - Remove the huge pink flower at the centre and tone down the purple and pink behind the fighters.
4. **simran, "Steel Courtyard"** (a pale palace courtyard).
   - Everything is washed-out grey and see-through, with no sky.
   - Repaint it opaque, with a real sky, warm sandstone and steel gates and grilles.
   - Make the platforms thick sandstone and jali ledges, with steel for one kind.
5. **saklan, "Tiffin Terminal"** (rail and bus terminal hall).
   - The centre is flat empty sky.
   - Paint the hall's back wall: a departure board with symbols only, windows and a train. Also a real `far` (the station outside, tracks).
   - Thicken the thin platforms.
   - Give it its own alarm hazard (a station bell); it now shares salik's.
6. **ankit, "Toybox Trouble"** (circus toy room).
   - The most oversaturated arena: tone it down about 40%.
   - Make the centre symmetric (a curtain or proscenium) instead of the gears and seesaw.
   - Paint the decoy (a pop-up cardboard fighter) and the seesaw (a wooden toy plank) in all states; they are flat shapes now.
   - Re-cut the steps pieces.
7. **faiz, "Tracking Yard"** (rail and radar yard).
   - Paint the mine (a rail-yard proximity mine) and sightline (a scanner turret) properly; they are flat stand-ins.
   - The magnet states change size between frames.
   - Remove the painted magnets from the background, and move the radar dish off the centre.
   - Give the platforms container or rail texture.
8. **aman, "Blast Quarry"** (purple moon quarry).
   - Re-cut all nine platform pieces: the caps are tiny separate blocks, and the middles carry slivers.
   - Repaint the layers as separate depths in a calmer purple-grey.
   - Remove the painted cliff ledges, and add a rubble foreground.

**Batch 2**
9. **tushar, "Frost Factory"**.
   - The ice hazard is a flat stand-in, the same in every state. Paint an ice floor with clearly different states.
   - Add the missing `conveyor` overdrive art.
   - Remove the white bars in steps-middle, and make secondary frosted steel, not red brick.
   - Move the yeti-face furnace off the centre.
10. **shraddha, "Mohalla Mayhem"** (courtyard with an alien gravity globe).
    - Too washed out, and near is nearly empty.
    - Add rooftops, laundry lines and alien lights in `far`, and balcony railings and laundry at the edges in `near`.
    - Make the platforms thicker, and balance the globe machine.
11. **devanshu, "Dockside Dash"** (harbour).
    - A loud harbour full of boats sits right behind the fight, and the crane and lighthouse are near the centre.
    - Paint a calm horizon with side props.
    - Clean the slivers off the platform caps.
    - Add a dock-plank foreground.
12. **unnati, "Colour Carnival"**.
    - The paint hazard is a flat pill: paint splat pads with clear states.
    - The bounce is a copy of the cricket net: make a carnival trampoline or drum.
    - Make the platforms wooden fair stalls, and tone the background down 20 to 30%. The centre arch is too busy.
13. **salik, "Action Backlot"** (film-set backlot, nothing from real films).
    - The painted camera walkway looks like a long platform: break it up or push it back.
    - Make three different platform kinds (scaffold plank, prop-crate top, truss).
    - Take the text off the paper ream.
    - Give it its own alarm (a clapperboard or siren).
14. **sarthak, "Scrapyard Showdown"**.
    - The painted crane magnet and crusher look like the real hazards: remove them.
    - The orange is too close to the fighters' skin: cool the sky.
    - Clean the white fill and specks from the crusher and magnet sprites.
15. **siraj, "Akhara Arena"** (wrestling pit under a banyan).
    - **Replace the stone guardian-lion statue at the centre.** It reads as a temple guardian. Use a mace rack, a dhol on a stand or a clay-pit scoreboard.
    - Recut every mud sprite cleanly, and make crack idle and warning different.
16. **abbas, "Farmyard Frenzy"**.
    - `far` should be sky, fields and a distant village only. Put the barn (left) and coop (right) in `mid` as separate paintings.
    - Move the waterwheel off the centre.
    - Add a grass or crop foreground. Calm the orange ground.

**Batch 3**
17. **abhishek, "Overtime Office"**: the desks painted at platform height read as platforms. Desaturate the magenta carpet, and remove the "PRINTER" text on the paper hazard.
18. **nikhil, "Blade Circuit"** (night dojo courtyard).
    - The shutter states have a white box; give them transparency.
    - Remove the frame lines at the edges of every hazard sprite.
    - Remove the two painted red "laser eyes" on the roof.
    - Move the moon off the centre.
    - Make its laser different from rishabh's.
19. **avipray, "World Duel Dome"** (castle courtyard): re-export the shutter with clean transparency (no white fill, no stray dashes). Tone down the banners behind the play area, and add a rope or stone-lip foreground.
20. **manish, "Skyline Soundstage"** (rooftop DJ stage at night): remove the white fill inside the truss pieces and the slivers. Dim the booth and the light cones behind the fight, keeping the neon at the edges.
21. **maaz, "Rangbaazi Grand Finale"** (royal finale hall): re-cut the oil and water hazards at one size with no bleed. Darken the floor and lower wall so the fighters read, and make the middle tiles seamless.
22. **harsh, "Laughing Ring"** (jungle circus): seamless middle tiles. Take the banana emblem and the hanging rings off `far` (they look like the swing hazard).
23. **rishabh, "Gadget Laboratory"**: dim the glowing centre door about 40%, remove the painted gatling turret, and give it its own laser emitter.
24. **rajat, "Sports Rooftops"**: remove the emblem on the banner, calm the green ramps behind the fight, and make court-line decking and bleacher-plank platforms.
25. **suhani, "Archer's Ascent"**: move the watchtower away from the centre. Draw every gust state with the horn pointing the same way, and recut vine-active.
26. **shubham, "Gully Stadium"**: no scoreboard or emblem at the centre. Make the two stands match for the mirror, and make the steps concrete stand tiers.

**Batch 4 (good now; light polish and the 2560 x 1440 repaint)**
27. **shahn, "Rookie Rooftops"**: the best set now, and the reference. Add clouds, kites and wires to the empty top, and keep the chhatri (a pavilion) away from the centre.
28. **akshat, "Kitchen Clash"**: fill the empty centre wall with a mirror-safe tile or window pattern. Move the steel shelves away from platform heights, and run the layers to the frame edges.
29. **akmal, "Portal Playground"**: add a deeper night-sky gradient and stars up top. Give the platforms a darker top edge so they stand out, and fix the tile seams.
30. **ayush, "Jugaad Garage"**: add pale distant detail (chains, a pegboard, skylights) to the empty upper middle, and match the platforms' painted texture.
31. **chandan, "Slimeworks"**: add a richer pale far wall (tanks, gauges, catwalks) and a grated or goo-drip foreground.

## What each arena folder holds

`round-brawler-v10\levels\<id>\`:
- `arena-art.json`: complete, in the v6 format, version 6, with `sky`, `layers`, `platformPieces`, `platformAssignments` and `hazardArt`. Every `file` path is relative to the pack root (for example `levels/vinayak/layers/far.webp`).
- `level.json`: copied **unchanged** from v6.
- `layers\far.webp`, `mid.webp` and `near.webp` (2560 x 1440), and `foreground.webp` (2560 x 80).
- `platforms\<name>-left.webp`, `<name>-middle.webp` and `<name>-right.webp` for each of the three kinds. The name is anything that fits the theme, as v6 names Rookie Rooftops' `crate`, `parapet` and `tank`, as long as `platformPieces` points at the files.
- `hazards\<type>-<state>.webp` for every hazard type in level.json and all four drawn states (512 x 512).

## Size and speed

- It must hold 60 fps on a mid-range Android phone and load quickly on the web.
- WebP for everything, and each arena under **800 KB**: about 250 KB for far, 150 KB each for mid and near, small pieces.
- Only three layers and one foreground per arena. No extra layers.

## Review sheet (for every batch)

- After each batch, stop and wait for approval.
- In `round-brawler-v10\review\`, make one picture per arena:
  - the full level at 2400 x 1080 with the real platforms drawn from level.json, so ledges and platforms can be checked against each other;
  - the same picture with the layers mirrored at the centre, as the big level does it;
  - a sheet of every hazard state side by side.
- In `round-brawler-v10\docs\REVIEW_STATUS.md`, one row per arena with two columns: **"script checked"** (sizes, paths, level.json unchanged) and **"looked at"** (you viewed the review picture). Mark nothing as done unless you looked at it.
- In `round-brawler-v10\README.md`, list what changed in each arena.

Start with Batch 1, then stop for review.

---

## For Claude, on import (not for ChatGPT)

1. Check that each `level.json` matches v6 byte for byte. If one doesn't, stop: the sim stages and goldens come from it.
2. Run `python tools/import_art.py <v6> <v7> <v10>`. It copies `levels/` whole files, newest pack wins. Arena colours (`skyTop`, `ground`) are recomputed from the layers by `tools/arena_colours.gd`.
3. 2560 x 1440 layers need no code change, because `_draw_layers` scales by the texture's width over the json `width`. Check that the hazards' 512 px canvases with the json `width`/`height` look right, and that the platform piece height (it follows the left cap's shape) is what was meant.
4. Look at each arena with `tools/shot_weapons.gd` (normal, and `15 --teams --big --size=2400x1080 --touch`). Check the web download size, and measure the frame rate on the phone (the `[perf]` lines; arena drawing must stay at about 2.6 ms or less).
