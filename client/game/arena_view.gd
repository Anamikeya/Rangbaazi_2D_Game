class_name ArenaView
extends Node2D
## Draws a match with placeholder shapes: stage, fighters, hitboxes, labels, the HUD and text
## overlays (port of the drawing in Graybox/GrayboxMatch.cs). It only READS the GameState and
## MatchRules it is given; gameplay lives in client/sim alone. The scene sets the fields below
## and calls queue_redraw() once per tick.
##
## Combat states are drawn from the state alone: hitboxes in red, a dodging fighter faded (with a
## white outline while a hit would be parried), a parried fighter tagged STUN, a fighter frozen by
## a hit it took (knocked back or soaked by armor) shaking, a pending Guts as a gold bar under the
## feet that fills over 3 s, and Guts armor as a gold outline tagged GUTS!. A fighter outside the
## screen or under the stats bar (launched, or recovering from far out: the view is zoomed in, so
## the blast zone is wider and taller than the screen) shows as a marker at the nearest edge,
## pointing at it.

const PLAYER_COLORS := [
	Color("f2a900"), # marigold
	Color("1f9bb0"), # peacock blue
	Color("e0218a"), # rani pink
	Color("7cb518"), # leaf green
	Color("ff7a3d"), # saffron
	Color("8e6cf0"), # lilac
	Color("2ec4a6"), # mint
	Color("e8e05a"), # lemon
	Color("d84a4a"), # brick
	Color("5aa9e6"), # sky
	Color("c779d0"), # orchid
	Color("a0c24a"), # lime
	Color("f29ec8"), # rose
	Color("997a54"), # cocoa (was sand, too close to marigold and rose)
	Color("f224f2"), # magenta (was ice, too close to sky: CIE76 23.4, now at least 48.0 from the rest)
	Color("ffffff"), # white
]
const PLATFORM_COLOR := Color("3a3a48")
const PLATFORM_EDGE := Color("e8e6f0")
const HITBOX_COLOR := Color(1, 0.2, 0.2, 0.55)
const GOLD := Color("ffd23f")
const OUTLINE := Color(0, 0, 0, 0.75)

## The C# graybox drew 50 px per metre at 1920 x 1080; this fits the arena to the screen under the
## stats bar instead, at least that size, so fighters stay readable on phones.
const VIEW_METRES := Vector2(22, 15)
const GROUND_Y := 0.6 # where y = 0 sits, as a fraction of the height under the stats bar
## With the touch controls on, the arena sits higher and a little smaller, so the move pad and the
## buttons in the bottom corners cover less of the stage edges.
const TOUCH_VIEW_METRES := Vector2(26, 16)
const TOUCH_GROUND_Y := 0.47
const STATUS_Y := 0.18
## "P1 WINS!" / "DRAW" sits at this fraction of the screen height.
const WINNER_Y := 0.34
## Off-screen markers stay this far inside the screen edges, under the stats bar and above the
## touch controls at the bottom.
const MARKER_MARGIN := 60.0
const MARKER_BOTTOM := 190.0
const MARKER_RADIUS := 30.0

## The stats bar along the top: one box per player, left to right, then how many are still in.
## Boxes share the width (less hud_right_inset) and shrink, type and all, as players are added.
const BAR_MARGIN := 20.0
const BOX_GAP := 14.0
const BOX_MAX_WIDTH := 470.0
const BOX_HEIGHT := 108.0 # at full width; scaled with the box
const BOX_MIN_SCALE := 0.5
## The "ALIVE n/m" box, as a fraction of a player box's width.
const ALIVE_WIDTH := 0.42
const BOX_FILL := Color(0.05, 0.045, 0.07, 0.88)
## Under touch the stats boxes are this much bigger, and their type TOUCH_TEXT bigger, never under
## MIN_TEXT px (rooms v1, fix 16).
const TOUCH_BOX := 1.4
const TOUCH_TEXT := 1.5
const MIN_TEXT := 24
const DIM := Color(1, 1, 1, 0.6)

## The room HUD strip (rooms v1, 3.1): the clock plate, one total plate per team and one chip per
## fighter, in the band along the top.
const CLOCK_SIZE := Vector2(170, 62)
const CHIP_H := 58.0
const CHIP_MIN := 54.0   # narrower than this and the strip collapses (see hud_strip)
const CHIP_MAX := 150.0
const YOU_MIN := 170.0   # your own chip is 1.5 times as wide, and at least this
const PLATE_W := 84.0
const STRIP_GAP := 4.0
const GROUP_GAP := 12.0
const HEAD_PX := 40.0
const STILL_IN_FIRST := 100000 # more than anyone's KOs (_draw_room_hud)
## Chips narrower than this put their KOs at the foot, beside the Josh bar, not on the face.
const NARROW_CHIP := 80.0
const PLUS_ONE_FRAMES := 45
const DANGER := Color("ff5a4f") # Josh % turns towards this as it climbs
const DANGER_JOSH := 150.0

## The match to draw; null draws just the stage (menu, waiting for an online match).
var state: GameState
var rules: MatchRules = MatchRules.new()
## Per fighter: the HUD name ("P1", "P2 CPU", "P1 YOU") and the tag over its head ("CPU", "YOU"
## or "") unless a combat tag (GUTS!, STUN) takes its place.
var names: PackedStringArray = []
var tags: PackedStringArray = []
## Shown under "P1 WINS!" / "DRAW" when the match is over.
var over_hint := ""
## Connection status over the arena: one big line, then smaller ones.
var status_big := ""
var status_small: PackedStringArray = []
## Dim line at the bottom of the screen.
var debug_text := ""
## True while the touch controls are on screen (see TOUCH_VIEW_METRES).
var touch_layout := false
## True on a touch device even when the layout has no controls (a watcher on a phone): text in the
## arena (tags, labels) keeps the touch sizes. touch_layout implies it.
var touch_text := false
## Pixels the stats bar leaves free at the right end of the screen (the scene's menu button, and in
## a room Chat too).
var hud_right_inset := 0.0
## The y under the scene's top-right buttons: the KO feed starts here, and markers and effects stay
## below it (rooms v1, fix 1 and fix 30).
var hud_top_inset := 0.0
## Auto play is on: an AUTO badge on your HUD chip (rooms) or player box.
var auto_on := false
## While the result panel is up: no name tags (they showed through the panel; the winners' poses
## and rings carry on).
var hide_tags := false
## Whether "P1 WINS!" is drawn over the arena when a match is over. Off in rooms and practice,
## where the result panel (ResultScreen) says it.
var show_banner := true
## Rooms of up to 15 (RoomSession): names over heads, a clock and a KO scoreboard instead of the
## stats boxes. time_left_frames is the clock; you_index is the local player's fighter or -1.
var room_mode := false
var time_left_frames := 0
var you_index := -1
## Quick-chat bubbles over fighters: [{fighter, text, alpha}].
var bubbles: Array = []
## Graphics settings (GameSettings): shake on hits, and the red hitboxes.
var shake_enabled := true:
	set(on):
		shake_enabled = on
		if not _flash_set:
			_flash_on = on
var show_hitboxes := true
## Whether anything flashes (the screen on a heavy hit or a KO, FIGHT!, a struck fighter's white
## silhouette, a blast's light). Until something sets it, it follows shake_enabled, as the one
## "hit shake" setting always switched both; set it to give flashes a setting of their own.
var flash_enabled: bool:
	get:
		return _flash_on
	set(on):
		_flash_on = on
		_flash_set = true
var _flash_on := true
var _flash_set := false
## The drifting motes, leaves, embers or fireflies behind the fight (by the arena's mood).
var ambient_enabled := true
## Which fighter (one of the 38 art ids) each fighter index is drawn as; empty draws the graybox shapes.
var fighter_characters: PackedStringArray = []

## The art: one FighterPainter per fighter index (rebuilt when the cast changes), and the arena's
## painted layers and platforms when the stage has them (ArtLibrary).
var _painters: Array = []
var _plans_ahead := PlanWarmer.new() # makes the painters' plans on a worker, before they are drawn
var _painter_ids := PackedStringArray()
## Logical art pixels per metre. The round fighters are drawn a little bigger than their 1.8 m
## hurtbox (head, hat and hands stick out), so they read well in a room of fifteen.
const ART_PX_PER_M := 72.0
## The arena art's level pixels: 40 per metre, x from 640, the floor's top at y = 650.
const LEVEL_PX_PER_M := 40.0
const LEVEL_CENTRE_X := 640.0
const LEVEL_FLOOR_Y := 650.0

## How many times a match (not just the stage) was drawn. For the scene smoke test only.
var match_draws := 0

## Outside rooms, the camera follows the fight on arena stages (zooming in on it, out as fighters
## spread), the way party brawlers do; off, and always in a room, the whole level is shown
## (rooms v1, 2.4: see fit_ppm).
var dynamic_camera := true
const CAMERA_MAX_ZOOM := 1.4   # times the full-width view
const CAMERA_MIN_WIDTH := 17.0 # metres across, at the closest
const CAMERA_MIN_HEIGHT := 8.5
const CAMERA_NEAR := 10.0      # in a crowd, the view frames you and fighters this close (metres)
const ARENA_HALF_WIDTH := 16.0 # the normal level's half width (the big one is 1.25 times it: _half_w)
const ART_BOTTOM := -1.5       # metres: the lowest the follow camera goes (the art ends 1.75 m under the floor)
const ART_TOP := 16.0          # and the highest (the art ends 16.25 m above it)
## The whole-level view: from FIT_BOTTOM (0, the floor, under touch) to FIT_TOP (the top platform at
## 10.5 m, a fighter and its tag) fits between the HUD band and the screen's bottom (or, under touch,
## the line above the move pad and Kick / Jump: TouchControls.floor_clear_y). A fighter's head above
## the view's top pulls it back, to PULL_BACK of the fit at most; it never zooms in past the fit.
const FIT_TOP := 14.0
## Under touch the thumbs take the bottom third of the screen, so the view stops lower to draw
## everyone bigger: PULL_BACK of this fit is the old 14 m, seen whenever a head is up there.
const FIT_TOP_TOUCH := 12.0
const FIT_BOTTOM := -1.5
## Metres kept beside each end of the level in the whole-level view, so a fighter on an outer ledge,
## or knocked just past the edge and recovering, is seen whole (final round). The mirrored, dimmed
## out-zone art fills it.
const EDGE_MARGIN := 1.8
## How far past a side the follow camera may look once a match is over (_move_camera).
const RESULT_REACH := 1.5
const PULL_BACK := 0.85
const HEAD_ABOVE := 2.8        # metres from a fighter's feet to the top of its head and tag
## The art's level frame: 1280 x 720 level pixels; the big level is (k - 1) * 1280 wider (_level_k).
const LEVEL_WIDTH := 1280.0
const LEVEL_HEIGHT := 720.0
## Past the painted sides: the "out" zone, dimmed into this over OUT_FADE metres.
const OUT_DIM := Color(0.05, 0.045, 0.07, 0.62)
const OUT_FADE := 1.2
## Above the painting (_draw_beyond_art): its top fades into the sky over SKY_FADE metres, in
## SKY_FADE_STEPS eased bands, and the sky deepens over SKY_GRADIENT metres above it.
const SKY_FADE := 1.5
## The KO feed's type, and the smallest it shrinks to between the touch buttons (fit_feed_line).
const FEED_FONT := 24
const FEED_MIN_FONT := 20
const SKY_FADE_STEPS := 6
const SKY_GRADIENT := 9.0
## Name tags (rooms v1, 2.6): a dark pill edged in the fighter's colour.
const TAG_FILL := Color(0.05, 0.045, 0.07, 0.88)
const TAG_EDGE_MARGIN := 6.0
## The held weapon is never drawn shorter than this, however far out the camera is.
const HELD_MIN_PX := 40.0

var _origin := Vector2.ZERO
var _ppm := 50.0 # pixels per metre
# The camera: the point (metres) at the middle of the view, the zoom, and the last frame drawn.
var _cam := Vector2.ZERO
var _cam_ppm := 0.0
var _cam_frame := -2
var _shake := 0.0 # pixels, fading
# Effects (sparks, dust, KO bursts, pop-up words): presentation only, made by watching the state.
# Each: {kind, x, y (metres), age, life, who (art id), text, color, size}.
var _fx: Array = []
# Health shown (polish v1): per fighter, the Josh the health bar's pale "just lost" part reaches
# down to, and how many frames it holds there before draining to the real health.
var _hp_lag := {}
var _hp_hold := {}
# Per fighter, the frame its latest hit landed (the white flash), and the pose it was last drawn in
# ([clip, frame, facing]) for its knocked-out ghost.
var _hit_at := {}
var _poses := {}
## Special powers v1: for a held fighter, the sim frame they were first seen held, and (for anyone
## not held) where the sim last had them, so a caught fighter slides into the hands; where a held
## fighter's feet would be on this drawn frame ([_draws, point]: what is stuck to them follows);
## and the MASH! prompts queued this frame.
var _held_since := {}
var _held_from := {}
var _held_feet := {}
var _mash: Array = []
# The kind of each fighter's last hit (HitReact.TYPES) and the way it was sent (1 right, -1 left).
var _hit_kind := {}
var _hit_side := {}
var _flash := 0.0 # a heavy hit's whole-screen flash, fading
var _blast_flash := 0.0 # a burst's flash: twice as bright as a hit's, fading faster
var _soot := {} # fighter index -> the draw (_draws) until which its face is black from a blast
# Owner pass v2 (combat spec v0.4, section 14), drawing only: what a weapon leaves on a fighter for a
# while, by fighter index. Written on a hit (rare), so the dictionaries never grow per frame.
var _arrows := {}     # i -> [until draw, seed, side, ...]: up to 3 arrows sticking out of them (the Bow)
var _eye := {}        # i -> the draw until which a swollen eye shows (Boxing Gloves)
var _saw := {}        # i -> the draw until which the body shakes (the Chainsaw)
var _leech_gain := {} # i -> health drained by a Health Leech not yet shown as "+N"
var _leech_at := {}   # i -> the frame the last "+N" showed
var _tri := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]) # reused for flames: no array a flame
var _zig := PackedVector2Array() # reused for a lightning bolt's and a broken plank's jagged lines
const ARROW_DRAWS := 180   # 3 s
const EYE_DRAWS := 240     # 4 s
const SAW_DRAWS := 10
const MOST_ARROWS := 3
const SPLINTER := Color("c8955a")
const SAWDUST := Color("e2c48e")
const SWOLLEN := Color("9a4fb8")
const SNOW := Color(0.96, 0.98, 1.0)
const ORB_GREEN := Color("7dffb0")
const ORB_PINK := Color("ff8fd8")
const IRON := Color("2b2d33")
# The strongest black hole pulling now (from _watch_holes): how far into its pull (0 to 1, 0 for
# none), its middle (metres), its reach (metres), and whose it is (they and their side aren't pulled).
var _hole_pull := 0.0
var _hole_at := Vector2.ZERO
var _hole_reach := 0.0
# The specks (dust, sparks, debris, confetti): one pool, made once (Particles).
var _specks := Particles.new()
const FX_CAP := 96
# The way the shake goes (screen space, a unit vector along the blow; zero: every way), a brief
# zoom-in on a heavy hit (a fraction of the zoom, fading), and the red edges when you are KO'd.
var _shake_dir := Vector2.ZERO
var _punch := 0.0
var _edge_red := 0.0
# Draw counts (_draws): until when the YOU arrow bounces; per fighter, when its HUD box was last
# hit, when it lost a stock and when it scored a KO.
var _you_until := 0
var _hud_hit := {}
var _stock_lost := {}
var _ko_scored := {}
# The final KO's beat was played for this match (final_ko_beat), and where the last KO was (metres).
var _beat_done := false
var _last_ko := Vector2.ZERO
var _last_ko_set := false
var _last_ko_frame := 0
# A match that ends within this many frames of a KO ended on that KO (not on the clock).
const FINAL_KO_WITHIN := 30
# The arena's mood, read once per stage: the dust's colour and what drifts in the air.
var _mood_for := "?"
var _dust_c := Color(0.86, 0.82, 0.74)
var _ambient := 0
var _ambient_c := Color.WHITE
# Crates seen last frame: [x, y, grounded] each, in two buffers swapped every frame.
const CRATE_SLOTS := 24
var _crates_a := PackedFloat32Array()
var _crates_b := PackedFloat32Array()
var _crates_n := 0
# Two layers drawn over this one: fighters' white hit silhouettes (a shader that paints every
# texel white), and lights (added to what is under them). Filled while drawing, drawn by the
# child nodes straight after.
var _white: Node2D
# The children behind this node that draw the scenery (see _draw), what they draw from, and the
# camera the platforms were last drawn at. _ci is where the scenery helpers draw.
var _backdrop: Node2D
var _stage: Node2D
var _scenery_on := false
var _scenery_arena: Dictionary = {}
var _scenery_size := Vector2.ZERO
var _stage_key: Array = []
var _stage_origin := Vector2.ZERO
var _stage_ppm := 1.0
var _ci: CanvasItem = self
## The platforms are drawn afresh when the zoom has moved this far from the one they were drawn at
## (a punch-in, the follow camera); below it they are only scaled, by under a pixel at their edges.
const STAGE_REDRAW_ZOOM := 0.04
var _glow: Node2D
var _white_jobs: Array = []
var _glow_jobs: Array = []
var _layers_drawn := false
var _layer_shift := 0.0 # screen px a painted layer is moved by (parallax), while it is drawn
var _quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _quad_c := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
var _quad_uv := PackedVector2Array()
# Per fighter, what the last frame showed: [josh, grounded, falls, active, x, y, action, weapon, kos].
var _seen: Array = []
var _seen_frame := -2
# Where the shots that burst (bombs, mines, missiles, black holes) were last frame: [x, y, big].
var _bursting: Array = []
# The KO feed: [{text, color, age}], newest last.
var _feed: Array = []
var _bar_bottom := 0.0 # the y under the stats bar; the arena is drawn below it
var _box_styles := {} # colour (html) -> StyleBoxFlat, built on first use
var _tag_styles := {} # edge Color -> the same tag StyleBoxFlats, without building a key
var _tag_styles_mine := {}
# Name tags queued while the fighters are drawn ({i, x, y, word, you}), drawn by _draw_tags; and
# the top of each fighter's placed tag this frame (fighter -> y), for its chat bubble.
var _tags: Array = []
var _tag_tops := {}
# One head texture per fighter, built when the cast changes (rooms v1, 3.2): the HUD chips and the
# off-screen markers draw it with one draw_texture_rect.
var _heads: Array = []
var _heads_for := PackedStringArray()
# Each team's KO total last frame and the frame it last rose, for the "+1" on its plate.
var _team_kos := {}
var _team_rose := {}
var _team_frame := -1 # the match frame they were last updated at: a new match starts them afresh
var _draws := 0       # every match draw, so the "+1" runs for its time even once the state stops
# Draws since the match ended, and the match frame it ended at: the winners keep celebrating (and
# the camera keeps easing) while the state stands still (anim_frame).
var _over_draws := 0
var _over_from := -1
## The frame fighters are drawn (and the camera eased) at: the match frame, and while the result is
## up one more every draw, but never two a tick. A practice match stands still once it is over, so
## the draws carry the celebration on; a duel's state goes on counting behind its result, and adding
## the draws to it played the winners' poses at double speed (final round).
static func anim_frame(frame: int, over_from: int, over_draws: int) -> int:
	if over_draws <= 0:
		return frame
	return maxi(frame, over_from + over_draws - 1)


func _anim_frame() -> int:
	return anim_frame(state.frame, _over_from, _over_draws)


## How long the last _draw took (microseconds), for FrameMeter's log line.
var last_draw_usec := 0
## Match steps since the last draw (the scene counts them); and all drawing since the scene last
## read them: time and number of draws.
var ticks_pending := 0
var draw_usec_total := 0
var draw_count := 0
## Where the drawing time went, by part of the picture: usec since profile was last cleared (the
## [perf] line and tools read it). Costs a clock read per part.
var profile := {}
var _lap_from := 0


## Whether fighters' plans are being made on the worker (the [perf] line).
func plans_busy() -> bool:
	return _plans_ahead.busy()


func _lap(part: String) -> void:
	var now := Time.get_ticks_usec()
	profile[part] = int(profile.get(part, 0)) + now - _lap_from
	_lap_from = now


## Motion (rooms v1, polish 1): what eases in does so over EASE_FRAMES (0.15 s at 60 a second). At a
## match's start the HUD strip's plates and chips drop in one after another, STRIP_STAGGER frames
## apart; a team's plate bumps when its total rises; a KO feed line slides in from the right; the
## status plate fades in when its words change.
const EASE_FRAMES := 9
const STRIP_STAGGER := 1.0
const PLATE_BUMP := 0.14
## Spawn-in (polish 3): a SPAWN_FRAMES (0.3 s) flash ring in the fighter's colour on spawn and
## respawn, at least SPAWN_MIN_PX across however far out the camera is.
const SPAWN_FRAMES := 18
const SPAWN_MIN_PX := 64.0
var _status_key := ""
var _status_msec := 0


## The y just below the status lines, for placing a button under them.
func status_bottom() -> float:
	var h := get_viewport_rect().size.y
	return h * STATUS_Y + 30.0 + 40.0 * status_small.size()


## The plate behind the status lines: as wide as the widest line, padded, centred.
func status_plate(font: Font, size: Vector2) -> Rect2:
	var w := font.get_string_size(status_big, HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x if status_big != "" else 0.0
	for line in status_small:
		w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x)
	var top := size.y * STATUS_Y - (46.0 if status_big != "" else -14.0) - 18.0
	var bottom := size.y * STATUS_Y + (50.0 + 40.0 * status_small.size() - 18.0 if not status_small.is_empty() else 14.0) + 18.0
	w = minf(w + 72.0, size.x - 40.0)
	return Rect2((size.x - w) / 2.0, top, w, bottom - top)


## Where player i's stats box is in the bar along the top (not in a room, which has no boxes).
func player_box(i: int) -> Rect2:
	var k := _box_scale(get_viewport_rect().size, state.fighters.size() if state != null else 2) * _box_unit()
	var box_size := Vector2(BOX_MAX_WIDTH * k, BOX_HEIGHT * k)
	return Rect2(Vector2(BAR_MARGIN + (box_size.x + BOX_GAP) * i, BAR_MARGIN), box_size)


## How much bigger the stats boxes are drawn: TOUCH_BOX under touch, else 1.
func _box_unit() -> float:
	return TOUCH_BOX if touch_layout else 1.0


## Places the camera for a screen of this size (logical pixels): the HUD band, the zoom and where
## the world's origin is. _draw calls it every frame; the scene smoke test calls it directly to check
## that a room always shows the whole level. Easing is by state.frame, so calling it twice for one
## frame changes nothing.
func place_camera(size: Vector2) -> void:
	# The arena fits in the strip under the stats bar, so the bar never hides a fighter. The bar's
	# room is kept even before a match starts (2 players), so the stage doesn't jump when it does.
	_bar_bottom = BAR_MARGIN + BOX_HEIGHT * _box_scale(size, state.fighters.size() if state != null else 2) * _box_unit()
	if room_mode:
		_bar_bottom = BAR_MARGIN + 70.0
	var strip := size.y - _bar_bottom
	var metres := TOUCH_VIEW_METRES if touch_layout else VIEW_METRES
	var ground := TOUCH_GROUND_Y if touch_layout else GROUND_Y
	_ppm = maxf(50.0, minf(size.x / metres.x, strip / metres.y))
	_origin = Vector2(size.x * 0.5, _bar_bottom + strip * ground)
	if not _arena_stage():
		return
	if room_mode or not dynamic_camera:
		_fit_camera(size)
	else:
		_move_camera(size, dynamic_camera)


## The camera as it is now, for tests: [pixels per metre, the screen point of the world's origin, the
## y under the HUD band]; and a stage rectangle's place on the screen.
func camera() -> Array:
	return [_ppm, _origin, _bar_bottom]


func screen_rect_of(r: FxRect) -> Rect2:
	return _screen_rect(r)


func _arena_stage() -> bool:
	return rules.stage.id != "graybox" and not rules.stage.id.begins_with("test")


func _draw() -> void:
	var drawing_from := Time.get_ticks_usec()
	# How many match steps this picture covers: what eases a little each draw eases that many times.
	_any_hiding = false
	_plans_ahead.step()
	if state != null:
		for p in state.props:
			if p.kind == Weapons.PROP_SHOT and p.shot == Weapons.SHOT_ZONE and WeaponTable.ROWS[Weapons.shot_row(p)][WeaponTable.C_HIDES] != 0:
				_any_hiding = true
				break
	var steps := maxi(1, ticks_pending)
	ticks_pending = 0
	_lap_from = drawing_from
	var font := ThemeDB.fallback_font
	var size := get_viewport_rect().size
	var arena_stage := _arena_stage()
	place_camera(size)
	_read_mood()
	_start_layers()
	if state != null:
		_watch_fx()
		if state.match_over:
			if _over_draws == 0:
				_over_from = state.frame
				# The last KO of the match: its beat, unless the scene already asked for it.
				# Where that KO was if it has only just happened; a match that ended on the clock has
				# its beat on the winner, and a draw on the clock has none.
				var w := state.winner_index
				if _last_ko_set and state.frame >= _last_ko_frame and state.frame - _last_ko_frame <= FINAL_KO_WITHIN:
					final_ko_beat(_last_ko, w)
				elif w >= 0 and w < state.fighters.size():
					final_ko_beat(Vector2(Fx.to_float(state.fighters[w].pos_x), Fx.to_float(state.fighters[w].pos_y) + 1.0), w)
				else:
					_beat_done = true
			_over_draws += steps
		else:
			if _over_draws > 0:
				_beat_done = false
				_last_ko_set = false
			_over_draws = 0
		_draws += steps
		if state.frame < _team_frame:
			_team_kos.clear()
			_team_rose.clear()
		_team_frame = state.frame
	if _shake > 0.2 and shake_enabled:
		if arena_stage and (room_mode or not dynamic_camera):
			# The whole level stays on screen: the jolt is upwards only (there is sky to spare above
			# the top platform), never sideways or down onto the thumbs.
			_origin.y -= absf(cos(_shake * 5.1)) * _shake
		elif _shake_dir != Vector2.ZERO:
			# Along the blow, with a little across it.
			_origin += _shake_dir * (sin(_shake * 7.3) * _shake) + Vector2(-_shake_dir.y, _shake_dir.x) * (cos(_shake * 5.1) * _shake * 0.3)
		else:
			_origin += Vector2(sin(_shake * 7.3), cos(_shake * 5.1)) * _shake
	_shake *= pow(0.86, steps)
	if _shake <= 0.2:
		_shake_dir = Vector2.ZERO
	if _punch > 0.002 and shake_enabled:
		# A heavy hit's punch-in: the view grows about its middle for a few frames (half as much
		# where the whole level has to stay on screen).
		var grow := 1.0 + _punch * (0.5 if room_mode or not dynamic_camera else 1.0)
		var mid := Vector2(size.x * 0.5, (_bar_bottom + _floor_line(size)) * 0.5)
		_origin = mid + (_origin - mid) * grow
		_ppm *= grow
	_punch *= pow(0.8, steps)
	_tags.clear()

	var arena := ArtLibrary.arena(rules.stage.id) if arena_stage else {}
	# An arena's backdrop and its platforms are drawn by two children behind this node: the
	# backdrop every frame, the platforms only when the level or the zoom changes (the camera moves
	# them the rest of the time). Without the children (not in a tree) all is drawn here as before.
	var scenery := not arena.is_empty() and _backdrop != null
	if scenery != _scenery_on:
		_scenery_on = scenery
		_stage_key = []
		if _backdrop != null:
			_backdrop.queue_redraw()
			_stage.queue_redraw()
	if arena.is_empty():
		_draw_edge(_screen_rect(rules.stage.blast_zone), Color(1, 1, 1, 0.08), 2.0)
	elif scenery:
		_scenery_arena = arena
		_scenery_size = size
		_backdrop.queue_redraw()
	else:
		_draw_backdrop(arena, size)
	_lap("sky and layers")
	if scenery:
		var key := [rules.stage, size]
		if key != _stage_key or absf(_ppm / _stage_ppm - 1.0) > STAGE_REDRAW_ZOOM:
			_stage_key = key
			_stage_origin = _origin
			_stage_ppm = _ppm
			_stage.queue_redraw()
		var k := _ppm / _stage_ppm
		_stage.scale = Vector2(k, k)
		_stage.position = _origin - _stage_origin * k
	else:
		_draw_stage(arena)
	_draw_hazards(font, arena)
	_lap("platforms")

	if state != null:
		if not arena.is_empty():
			_draw_danger(size)
		_draw_props(false)
		_draw_impacts_behind()
		_lap("props behind")
		for i in state.fighters.size():
			var f := state.fighters[i]
			if not f.is_active():
				continue
			# Hidden in a cloud: not drawn, except faintly for the viewer's own side.
			var seen := _seen_alpha(i)
			if seen <= 0.0:
				continue
			# In a strongman's hands: drawn with them, just after, so they sit in the hands in front.
			if held_with(i) >= 0:
				continue
			_draw_whole_fighter(font, f, i, seen)
			# (Not one hidden in a cloud from this screen: no body, tag, disc or ring gives them away.)
			var carried := f.holding - 1
			if carried >= 0 and held_with(carried) == i and _seen_alpha(carried) > 0.0:
				_draw_whole_fighter(font, state.fighters[carried], carried, _seen_alpha(carried))
		_lap("fighters")
		_draw_props(true)
		_draw_locks()
		_draw_blasts()
		_draw_sprays()
		_draw_fx(font)
		_lap("props, blasts, fx")
		if _hole_pull > 0.0:
			_draw_vignette(size, 0.25 * _hole_pull)
		var flash_a := maxf(0.16 * _flash, 0.32 * _blast_flash)
		if flash_a > 0.003 and flash_enabled:
			draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.97, 0.9, flash_a))
		_flash *= pow(0.72, steps)
		_blast_flash *= pow(0.75, steps)
		if _edge_red > 0.02 and flash_enabled:
			_draw_edge_red(size, _edge_red)
		_edge_red *= pow(0.9, steps)
		# Hitboxes after every body, so a fighter drawn later doesn't hide the hit landing on it.
		for f in state.fighters:
			if not f.is_active() or not show_hitboxes:
				continue
			var hitbox := Simulation.active_hitbox(f, rules.tuning)
			if hitbox != null:
				draw_rect(_screen_rect(hitbox), HITBOX_COLOR)
		if not arena.is_empty():
			_draw_layers(arena, true)
		_draw_ring(font, size)
		_lap("front layers, ring")
		_draw_tags(font, size)
		_draw_mash(font)
		_draw_numbers(font)
		_draw_ko_words(font, size)
		_draw_you_marker(size)
		_draw_bubbles(font)
		_draw_offscreen_markers(size)
		_draw_offscreen_crates(size)
		_lap("tags, numbers, markers")
		if room_mode:
			_draw_room_hud(font, size)
		else:
			_draw_hud(font, size)
		_draw_feed(font, size)
		_draw_start_banner(font, size)
		_draw_last_few(font, size)
		_lap("hud")
		match_draws += 1
	else:
		_last_few.step(null, null) # no match: the next one counts from its own first frame
		_last_few_line = ""

	var status_fade := _status_ease()
	var status_drop := (1.0 - status_fade) * -10.0
	if status_big != "" or not status_small.is_empty():
		# A dark rounded plate behind the lines, so they read over any sky (rooms v1, fix 23); it fades
		# in when the words change (polish 1).
		var plate := status_plate(font, size)
		plate.position.y += status_drop
		var box := StyleBoxFlat.new()
		box.bg_color = Color(UiTheme.PANEL, UiTheme.PANEL.a * status_fade)
		box.border_color = Color(UiTheme.ACCENT, 0.5 * status_fade)
		box.set_border_width_all(2)
		box.set_corner_radius_all(18)
		draw_style_box(box, plate)
	if status_big != "":
		_text(font, status_big, size.x / 2, size.y * STATUS_Y + status_drop, 46, Color(1, 1, 1, status_fade))
	for i in status_small.size():
		_text(font, status_small[i], size.x / 2, size.y * STATUS_Y + 50.0 + 40.0 * i + status_drop, 28, Color(1, 1, 1, 0.85 * status_fade))

	if debug_text != "":
		_text(font, debug_text, size.x / 2, size.y - 18.0, 16, Color(1, 1, 1, 0.5), false)
	_end_layers()
	_lap("status")
	last_draw_usec = Time.get_ticks_usec() - drawing_from
	draw_usec_total += last_draw_usec
	draw_count += 1


## Fighter i's colour: its team's (TeamStyle) in a team match, else its own from PLAYER_COLORS.
func _color_of(i: int) -> Color:
	if rules.has_teams():
		return TeamStyle.color_of(rules.team_of(i))
	return PLAYER_COLORS[posmod(i, PLAYER_COLORS.size())]


## How a fighter is drawn on this screen: 1 seen, 0 hidden in a cloud (Simulation.is_hidden), or
## faintly when it is the viewer's own fighter or a teammate, who always see each other.
# Whether any hiding cloud is out this frame (worked out once a draw, not per fighter).
var _any_hiding := false


func _seen_alpha(i: int) -> float:
	if not _any_hiding:
		return 1.0
	if not Simulation.is_hidden(state, rules, i):
		return 1.0
	return HIDDEN_OWN_ALPHA if _own_side(i) else 0.0


## One fighter and everything on them: the body, the white of a fresh hit, the weapon in the hand,
## what is stuck to them.
func _draw_whole_fighter(font: Font, f: Fighter, i: int, seen: float) -> void:
	_draw_fighter(font, f, i, seen)
	_white_hit(f, i, seen)
	_draw_held_weapon(font, f, i, seen)
	if seen >= 1.0:
		_draw_statuses(f, i)


## The strongman whose hands fighter i is drawn in (special powers v1), or -1: i is held, its
## holder is in the match, holds i and is drawn (not hidden in a cloud from this screen). A held
## fighter whose holder isn't drawn is drawn on their own, where the sim has them.
func held_with(i: int) -> int:
	var f := state.fighters[i]
	if f.action != Fighter.Action.HELD or f.held_by <= 0 or f.held_by > state.fighters.size():
		return -1
	var h := f.held_by - 1
	var holder := state.fighters[h]
	if h == i or not holder.is_active() or holder.holding != i + 1 or _seen_alpha(h) <= 0.0:
		return -1
	return h


## Where the middle of held fighter i's body is drawn, and its turn (clockwise on screen): at the
## hold point of the clip its holder `h` was just drawn in (FighterPainter.hold_point), following
## their place, facing and squash, so they sit in the hands on every frame. Over the first
## HELD_SLIDE frames (the connect's freeze and a moment more) they slide there from where they
## stood. With a holder whose clip has no hold point (a fighter without the moves), where the sim
## has them. Drawing only.
func _held_place(f: Fighter, i: int, h: int, px: float) -> Array:
	var at := _screen_point(f.pos_x, f.pos_y) + Vector2(0.0, -FighterPainter.BODY_ORIGIN * px)
	var turn := 0.0
	var painter := _painter(h)
	if painter != null and _poses.has(h):
		var pose: Array = _poses[h]
		var hold := painter.hold_point(str(pose[0]), int(pose[1]))
		if not hold.is_empty():
			var placed := FighterPainter.held_place(pose[6], px, int(pose[2]), pose[3], hold)
			at = placed[0]
			turn = placed[1]
	var since := state.frame - int(_held_since.get(i, state.frame))
	if since < HELD_SLIDE and _held_from.has(i):
		var from: Vector2i = _held_from[i]
		var start := _screen_point(from.x, from.y) + Vector2(0.0, -FighterPainter.BODY_ORIGIN * px)
		var t := ease_in(float(since + 1) / (HELD_SLIDE + 1))
		at = start.lerp(at, t)
		turn *= t
	return [at, turn]


const HELD_SLIDE := 6 # frames a caught fighter takes to slide into the hands
## A held fighter's tag sits this many art pixels above where their feet are drawn: clear of the
## grip ring round them (MASH_RING_PX about the body's middle, BODY_ORIGIN up). Their carrier's tag
## goes over it, always in that order (_draw_tags), and comes up with it through the lift.
const HELD_TAG_PX := FighterPainter.BODY_ORIGIN + MASH_RING_PX + 22.0
const MASH_RING_PX := 100.0


## Whether fighter i is on the side of whoever watches this screen: you (a room's you_index, or the
## fighter tagged YOU), and your teammates. With nobody tagged (two people at one keyboard) every
## fighter that isn't a CPU is someone's own.
func _own_side(i: int) -> bool:
	var mine := you_index
	if mine < 0:
		for k in tags.size():
			if tags[k] == "YOU" or tags[k] == "AUTO":
				mine = k
	if mine >= 0:
		return Simulation.allies(rules, mine, i)
	return i >= tags.size() or tags[i] != "CPU"


func _draw_fighter(font: Font, f: Fighter, i: int, seen := 1.0) -> void:
	var painter := _painter(i)
	if painter != null:
		_draw_fighter_art(font, painter, f, i, seen)
		return
	var t := rules.tuning
	var k := _ppm / 50.0 # line widths and offsets grow with the arena
	var c: Color = _color_of(i)
	if f.action == Fighter.Action.HITSTUN or f.action == Fighter.Action.STUNNED:
		c = c.lightened(0.5)
	if Simulation.is_intangible(f, t):
		c.a = 0.35
	c.a *= seen

	var body := _screen_rect(Simulation.hurtbox(f, t))
	# Shake while frozen by a hit it took (knocked back or soaked by Guts armor); not when frozen
	# because its own attack landed or it parried.
	if f.hit_stop > 0 and f.frozen_by_hit and shake_enabled:
		body.position.x += (3.0 if state.frame % 2 == 0 else -3.0) * k
	draw_rect(body, c)
	if Simulation.in_parry_window(f, t):
		_draw_edge(body.grow(3.0 * k), Color.WHITE, 3.0 * k)
	if f.armor_frames > 0:
		_draw_edge(body.grow(5.0 * k), GOLD, 4.0 * k)

	var eye := body.position + Vector2(body.size.x * (0.75 if f.facing > 0 else 0.25), body.size.y * 0.2)
	DiscArt.fill(self, eye, 5.0 * k, Color.BLACK)

	# Pending Guts: a bar under the feet that fills over the 3 s it takes to pay out.
	if f.guts_timer > 0:
		var filled := 1.0 - float(f.guts_timer) / rules.guts_delay_frames
		var bar := Rect2(body.position.x - 6 * k, body.end.y + 6 * k, body.size.x + 12 * k, 6 * k)
		draw_rect(bar, Color(GOLD, 0.3))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * filled, bar.size.y)), GOLD)

	# Centred over the body, with the tag on its own line, so labels of fighters standing next to
	# each other don't run together.
	var label_y := body.position.y - 10.0
	_queue_tag(f, i, body.get_center().x, label_y)


## The box markers keep inside: below the HUD band and the scene's top-right buttons, inside the
## sides, and under touch above the thumbs (TouchControls.floor_clear_y), so no marker sits under a
## button. `room` is how far from the edges (a marker's radius, a crate's half).
func _marker_bounds(size: Vector2, room: float) -> Rect2:
	var top := maxf(_bar_bottom, hud_top_inset) + room + 24.0
	var bottom := (TouchControls.floor_clear_y(size) if touch_layout else size.y - MARKER_MARGIN + 10.0) - room - 4.0
	var inner_min := Vector2(MARKER_MARGIN, top)
	var inner_max := Vector2(size.x - MARKER_MARGIN, maxf(top, bottom))
	return Rect2(inner_min, inner_max - inner_min)


## Moves a marker at `at` (inside `bounds`) along its edge until it is 2 radii from every marker
## already placed: along the top and bottom sideways, along the sides up and down.
static func _spread_marker(at: Vector2, placed: Array[Vector2], bounds: Rect2, radius: float) -> Vector2:
	var along := Vector2(1, 0) if is_equal_approx(at.y, bounds.position.y) or is_equal_approx(at.y, bounds.end.y) else Vector2(0, 1)
	var step := 2.0 * radius + 4.0
	for tries in 16:
		var clash := false
		for q in placed:
			if q.distance_to(at) < 2.0 * radius:
				clash = true
				break
		if not clash:
			return at
		# Try the next free place on either side, nearest first.
		var k := (tries / 2 + 1) * (1 if tries % 2 == 0 else -1)
		var moved := (at + along * step * k).clamp(bounds.position, bounds.end)
		var free := true
		for q in placed:
			if q.distance_to(moved) < 2.0 * radius:
				free = false
				break
		if free:
			return moved
	return at


## Fighters wholly outside the view (launched above the top, or past the sides): each one's cached
## head in a disc with a rim in its colour (and its team's symbol), at the nearest point inside the
## edges, with a pointer towards where it is. Markers that would touch spread along their edge.
func _draw_offscreen_markers(size: Vector2) -> void:
	var view := Rect2(0, maxf(_bar_bottom, 0.0), size.x, size.y - _bar_bottom)
	if not _anyone_near_edge(view):
		return
	var bounds := _marker_bounds(size, MARKER_RADIUS)
	var placed: Array[Vector2] = []
	var order: Array[int] = []
	if you_index >= 0 and you_index < state.fighters.size():
		order.append(you_index) # yours is placed first, so it never moves
	for i in state.fighters.size():
		if i != you_index:
			order.append(i)
	for i in order:
		var f := state.fighters[i]
		if not f.is_active() or _seen_alpha(i) <= 0.0:
			continue
		var body := _screen_rect(Simulation.hurtbox(f, rules.tuning))
		if view.intersects(body): # under the HUD band counts as off screen too
			continue
		var target := body.get_center()
		var at := _spread_marker(target.clamp(bounds.position, bounds.end), placed, bounds, MARKER_RADIUS)
		placed.append(at)
		_draw_marker(at, target, i)


## Whether any active fighter may be outside the view: a quick look (a body's whole width and height
## inside each edge) that spares the usual frame, with everyone in sight, the rest of the work.
func _anyone_near_edge(view: Rect2) -> bool:
	var tall := Fx.to_float(rules.tuning.height)
	var wide := Fx.to_float(rules.tuning.half_width) * 2.0
	# The view in metres (y up), shrunk by a body.
	var left := (view.position.x - _origin.x) / _ppm + wide
	var right := (view.end.x - _origin.x) / _ppm - wide
	var low := (_origin.y - view.end.y) / _ppm + 0.1
	var high := (_origin.y - view.position.y) / _ppm - tall
	for f in state.fighters:
		var x := Fx.to_float(f.pos_x)
		var y := Fx.to_float(f.pos_y)
		if (x < left or x > right or y < low or y > high) and f.is_active():
			return true
	return false


func _draw_marker(at: Vector2, target: Vector2, i: int) -> void:
	var c: Color = _color_of(i)
	var dir := (target - at).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.UP
	var side := Vector2(-dir.y, dir.x) * 14.0
	var base := at + dir * (MARKER_RADIUS - 2.0)
	draw_colored_polygon(PackedVector2Array([at + dir * (MARKER_RADIUS + 20.0), base + side, base - side]), c)
	DiscArt.fill(self, at, MARKER_RADIUS, Color(0.05, 0.045, 0.07, 0.9))
	_draw_head(i, Rect2(at - Vector2(MARKER_RADIUS, MARKER_RADIUS) * 0.82, Vector2(MARKER_RADIUS, MARKER_RADIUS) * 1.64))
	draw_circle(at, MARKER_RADIUS, c, false, 3.0, true)
	if rules.has_teams() and rules.team_of(i) > 0:
		TeamStyle.draw_glyph(self, at + Vector2(MARKER_RADIUS * 0.72, MARKER_RADIUS * 0.72), 9.0, rules.team_of(i))
	if _is_you(i):
		# Yours: a white ring that pulses, and a second pointer, so you find yourself at once.
		var beat := 0.5 + 0.5 * sin(_draws * 0.2)
		draw_circle(at, MARKER_RADIUS + 3.0, Color.WHITE, false, 3.0, true)
		draw_circle(at, MARKER_RADIUS + 7.0 + 6.0 * beat, Color(1, 1, 1, 0.6 * (1.0 - beat)), false, 3.0, true)
		var far := at + dir * (MARKER_RADIUS + 22.0 + 6.0 * beat)
		draw_colored_polygon(PackedVector2Array([far + dir * 16.0, far + side * 0.8, far - side * 0.8]), Color.WHITE)


# ---- the head cache (rooms v1, 3.2) ----

## Fighter i's head picture: the head part of its rig, loaded once per cast. Null without art.
func _head_texture(i: int) -> Texture2D:
	if _heads_for != fighter_characters:
		_heads.clear()
		for id in fighter_characters:
			_heads.append(head_texture_for(id))
		_heads_for = fighter_characters.duplicate()
	return _heads[i] if i >= 0 and i < _heads.size() else null


## The art hold is over (main.gd): what was painted or remembered while pictures were still missing
## (the platforms as plain slabs, the HUD's heads as discs) is made again.
func forget_missing_art() -> void:
	_stage_key = []
	_heads_for = PackedStringArray()


static func head_texture_for(id: String) -> Texture2D:
	var rig := ArtLibrary.character(id)
	if rig.is_empty():
		rig = ArtLibrary.character("shahn")
		id = "shahn"
	var head: Dictionary = rig.get("parts", {}).get("head", {})
	var textures: Dictionary = head.get("textures", {})
	var file: Variant = textures.get(str(head.get("texture", "neutral")), null)
	if file == null and not textures.is_empty():
		file = textures.values()[0]
	return ArtLibrary.character_texture(id, str(file)) if file != null else null


## Fighter i's head fitted into r (its shape kept); a disc in its colour where there is no art.
func _draw_head(i: int, r: Rect2, alpha := 1.0) -> void:
	var tex := _head_texture(i)
	if tex == null:
		DiscArt.fill(_ci, r.get_center(), minf(r.size.x, r.size.y) * 0.4, Color(_color_of(i), alpha))
		return
	var k := minf(r.size.x / tex.get_width(), r.size.y / tex.get_height())
	var s := Vector2(tex.get_width(), tex.get_height()) * k
	_ci.draw_texture_rect(tex, Rect2(r.get_center() - s / 2.0, s), false, Color(1, 1, 1, alpha))


## Weapon crates and loose weapons outside the view (the camera is zoomed in on the fight): a small
## crate with the weapon on it at the nearest edge, and a pointer towards it. Kept below the HUD and
## the top-right buttons, and under touch above the thumbs.
func _draw_offscreen_crates(size: Vector2) -> void:
	var view := Rect2(0, _bar_bottom, size.x, size.y - _bar_bottom)
	for p in state.props:
		if p.kind == Weapons.PROP_NONE:
			continue
		var decoy := p.kind == Weapons.PROP_SHOT and p.shot == Weapons.SHOT_DECOY
		if p.kind != Weapons.PROP_BOX and p.kind != Weapons.PROP_ITEM and not decoy:
			continue
		var r := _screen_rect(Simulation.prop_box(p))
		if view.intersects(r):
			continue
		var bounds := _marker_bounds(size, 20.0)
		var target := r.get_center()
		var at := target.clamp(bounds.position, bounds.end)
		var dir := (target - at).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.UP
		var side := Vector2(-dir.y, dir.x) * 10.0
		var base := at + dir * 22.0
		draw_colored_polygon(PackedVector2Array([at + dir * 36.0, base + side, base - side]), GOLD)
		var box := Rect2(at - Vector2(20, 20), Vector2(40, 40))
		draw_rect(box, CRATE)
		_draw_edge(box, CRATE_EDGE, 3.0)
		var tex := ArtLibrary.weapon_texture(p.supply if decoy else p.weapon) # a decoy shows what it pretends to hold
		if tex != null:
			var w := 34.0
			var h := minf(34.0, w * tex.get_height() / maxf(1.0, tex.get_width()))
			draw_texture_rect(tex, Rect2(at - Vector2(w, h) / 2.0, Vector2(w, h)), false)


## The stats bar along the top (see BAR_MARGIN): a box per player, then with more than two the
## ALIVE box; and "P1 WINS!" / "DRAW" once the match is over where show_banner asks for it (a duel:
## practice and rooms have the result panel).
func _draw_hud(font: Font, size: Vector2) -> void:
	var n := state.fighters.size()
	var k := _box_scale(size, n) * _box_unit()
	var box_size := Vector2(BOX_MAX_WIDTH * k, BOX_HEIGHT * k)
	var kills := _kills()
	var alive := 0
	for i in n:
		var f := state.fighters[i]
		if f.action != Fighter.Action.ELIMINATED:
			alive += 1
		var box := Rect2(Vector2(BAR_MARGIN + (box_size.x + BOX_GAP) * i, BAR_MARGIN), box_size)
		_draw_player_box(font, box, k, i, f, kills[i] if i < kills.size() else -1)

	# How many are still in: "ALIVE 3/4". Not in a 1v1, where it says nothing.
	if n > 2:
		var alive_box := Rect2(Vector2(BAR_MARGIN + (box_size.x + BOX_GAP) * n, BAR_MARGIN), Vector2(box_size.x * ALIVE_WIDTH, box_size.y))
		draw_style_box(_box_style(-1), alive_box)
		var mid_x := alive_box.get_center().x
		_text(font, "ALIVE", mid_x, alive_box.position.y + 34.0 * k, _hud_font(22, k), DIM, false)
		_text(font, "%d/%d" % [alive, n], mid_x, alive_box.position.y + 84.0 * k, _hud_font(42, k), Color.WHITE, false)

	if state.match_over and show_banner:
		var w := state.winner_index
		var text := "%s WINS!" % (names[w] if w < names.size() else "P%d" % (w + 1)) if w >= 0 else "DRAW"
		var e := ease_in(_over_draws / float(EASE_FRAMES)) # eases in (polish 1)
		var c: Color = _color_of(w) if w >= 0 else Color.WHITE
		_banner(font, text, size, size.y * WINNER_Y, int(84 * (0.8 + 0.2 * e)), Color(c, e), e)
		if over_hint != "":
			_text(font, over_hint, size.x / 2, size.y * WINNER_Y + 62.0, 28, Color(1, 1, 1, 0.9 * e))


## A stats-box font size: `base` at full size, scaled with the box (k includes TOUCH_BOX); under
## touch TOUCH_TEXT times that (so the type grows more than the box), and never under MIN_TEXT.
func _hud_font(base: float, k: float) -> int:
	var text := k / _box_unit() * (TOUCH_TEXT if touch_layout else 1.0)
	return maxi(MIN_TEXT if touch_layout else 12, int(base * text))


## One player's box: face, name (and an AUTO badge) and Josh % on top; stocks, KOs and the weapon
## in hand (its icon, name and ammo) or Guts underneath. kills < 0: unknown.
func _draw_player_box(font: Font, box: Rect2, k: float, i: int, f: Fighter, kills: int) -> void:
	var c: Color = _color_of(i)
	# The box feels what its fighter does: it jolts when they are hit, and goes see-through while
	# a fighter or a crate is behind it (the follow camera can put the top platform there).
	var since_hit := _draws - int(_hud_hit.get(i, -1000))
	if since_hit < 8 and shake_enabled:
		box.position.x += (4.0 if since_hit % 2 == 0 else -4.0) * k * (1.0 - since_hit / 8.0)
	draw_style_box(_box_style(i, _box_covered(box)), box)
	if rules.health > 0 and f.is_active() and health_left(f) * 4 <= rules.health:
		var warn := _warn_style()
		warn.border_color = Color(DANGER, 0.3 + 0.5 * (0.5 + 0.5 * sin(_draws * 0.35)))
		draw_style_box(warn, box)
	var left := box.position.x + 24.0 * k
	var right := box.end.x - 18.0 * k
	# The fighter's face at the left of the box, so you know which box is whose at a glance.
	var painter := _painter(i)
	if painter != null:
		var out_now := f.action == Fighter.Action.ELIMINATED
		painter.draw(self, Vector2(box.position.x + 62.0 * k, box.end.y - 12.0 * k), 0.36 * k, 1, "idle", 30, 0.35 if out_now else 1.0)
		left = box.position.x + 118.0 * k
	var top_line := box.position.y + 46.0 * k
	var low_line := box.position.y + 92.0 * k

	var out := f.action == Fighter.Action.ELIMINATED
	var josh := "OUT" if out else vital_text(f)
	var josh_color := DIM if out else vital_color(f)
	var josh_size := _hud_font(46, k)
	if since_hit < 8 and not out:
		# The number jumps, white for a moment. Sizes go in steps, so few font sizes are made.
		josh_size = int(josh_size * (1.0 + 0.25 * (1.0 - (since_hit / 2) / 4.0)))
		if since_hit < 3 and flash_enabled:
			josh_color = Color.WHITE
	var josh_width := font.get_string_size(josh, HORIZONTAL_ALIGNMENT_LEFT, -1, josh_size).x
	draw_string(font, Vector2(right - josh_width, top_line + 4.0 * k), josh, HORIZONTAL_ALIGNMENT_LEFT, -1, josh_size, josh_color)

	var who := names[i] if i < names.size() else "P%d" % (i + 1)
	var name_size := _hud_font(32, k)
	var name_room := right - josh_width - 16.0 * k - left
	var badge := auto_on and _is_you(i)
	if badge:
		name_room -= 84.0 * k
	while who.length() > 3 and font.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x > name_room:
		who = who.left(who.length() - 1)
	draw_string(font, Vector2(left, top_line), who, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, c)
	if badge:
		var x0 := left + font.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x + 10.0 * k
		_auto_badge(font, Vector2(x0, top_line - name_size * 0.78), maxi(18, int(name_size * 0.6)))

	# Stocks as dots, then KOs, then the weapon or Guts at the right.
	var x := left + 8.0 * k
	for s in rules.stocks:
		var dot := Vector2(x + 24.0 * k * s, low_line - 9.0 * k)
		if s < f.stocks:
			DiscArt.fill(self, dot, 8.0 * k, c)
		else:
			draw_circle(dot, 8.0 * k, Color(c, 0.35), false, 2.0 * k, true)
			# The stock just lost pops: it swells and fades out of its ring.
			var lost := _draws - int(_stock_lost.get(i, -1000))
			if s == f.stocks and lost < 24:
				var gone := lost / 24.0
				DiscArt.fill(self, dot, 8.0 * k * (1.0 + 1.4 * ease_out(gone)), Color(c.lightened(0.4), 0.9 * (1.0 - gone)))
				draw_circle(dot, 8.0 * k * (1.0 + 2.2 * ease_out(gone)), Color(1, 1, 1, 0.8 * (1.0 - gone)), false, 2.0 * k, true)
	x += 24.0 * k * rules.stocks + 12.0 * k
	if kills >= 0:
		var ko_text := "KO %d" % kills
		var ko_size := _hud_font(26, k)
		var scored := _draws - int(_ko_scored.get(i, -1000))
		if scored < 12:
			ko_size = int(ko_size * 1.4)
		draw_string(font, Vector2(x, low_line), ko_text, HORIZONTAL_ALIGNMENT_LEFT, -1, ko_size, GOLD if scored < 30 else Color.WHITE)
		x += font.get_string_size(ko_text, HORIZONTAL_ALIGNMENT_LEFT, -1, ko_size).x + 14.0 * k
	if f.weapon != Weapons.NONE and f.is_active():
		# Armed: the weapon, its name and what is left in it, where Guts would be. The name only
		# where it fits, cut short before it would run into the KOs.
		var tex := ArtLibrary.weapon_texture(f.weapon)
		var supply := "" if _never_runs_out(f.weapon) else str(f.weapon_supply)
		var supply_size := _hud_font(28, k)
		var supply_width := font.get_string_size(supply, HORIZONTAL_ALIGNMENT_LEFT, -1, supply_size).x
		draw_string(font, Vector2(right - supply_width, low_line), supply, HORIZONTAL_ALIGNMENT_LEFT, -1, supply_size, GOLD)
		var icon_left := right - supply_width
		if tex != null:
			var icon_h := 34.0 * k
			var icon_w := minf(64.0 * k, icon_h * tex.get_width() / maxf(1.0, tex.get_height()))
			icon_h = icon_w * tex.get_height() / maxf(1.0, tex.get_width())
			icon_left = right - supply_width - icon_w - 8.0 * k
			draw_texture_rect(tex, Rect2(icon_left, low_line - icon_h + 4.0 * k, icon_w, icon_h), false)
		var weapon_name := WeaponInfo.name(f.weapon)
		var name_px := _hud_font(20, k)
		var room := icon_left - 8.0 * k - x
		while weapon_name.length() > 3 and font.get_string_size(weapon_name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_px).x > room:
			weapon_name = weapon_name.left(weapon_name.length() - 1)
		if font.get_string_size(weapon_name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_px).x <= room:
			var name_w := font.get_string_size(weapon_name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_px).x
			draw_string(font, Vector2(icon_left - 8.0 * k - name_w, low_line), weapon_name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_px, GOLD)
	elif rules.guts:
		var guts := "GUTS..." if f.guts_timer > 0 else "GUTS used" if f.guts_used else "GUTS"
		var guts_color := DIM if f.guts_used and f.guts_timer == 0 else GOLD
		var guts_size := _hud_font(20, k)
		var guts_width := font.get_string_size(guts, HORIZONTAL_ALIGNMENT_LEFT, -1, guts_size).x
		draw_string(font, Vector2(right - guts_width, low_line), guts, HORIZONTAL_ALIGNMENT_LEFT, -1, guts_size, guts_color)
	# The health bar along the box's foot.
	if rules.health > 0:
		var hbar := Rect2(box.position.x + 14.0 * k, box.end.y - 13.0 * k, box.size.x - 28.0 * k, 7.0 * k)
		_draw_health_bar(hbar, i, f, 1.0 if not out else 0.4)


## A small gold "AUTO" pill with its top-left at `at`: the CPU is playing your fighter.
func _auto_badge(font: Font, at: Vector2, font_size: int) -> void:
	var w := font.get_string_size("AUTO", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 14.0
	var r := Rect2(at, Vector2(w, font_size + 8.0))
	_draw_box(_pill(GOLD), r)
	_ci.draw_string(font, Vector2(at.x + 7.0, at.y + 4.0 + font_size * 0.86), "AUTO", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("1b1a22"))


## A rounded box, from the shared atlas where BoxArt can (a fraction of draw_style_box's cost).
func _draw_box(box: StyleBoxFlat, r: Rect2) -> void:
	if not BoxArt.draw(_ci, box, r):
		_ci.draw_style_box(box, r)


## A rectangle's outline, `width` wide and centred on its edge: four plain rectangles, where
## draw_rect(filled false) is a polygon with GPU buffers of its own (DiscArt says why that matters).
func _draw_edge(r: Rect2, colour: Color, width: float) -> void:
	var h := width * 0.5
	_ci.draw_rect(Rect2(r.position.x - h, r.position.y - h, r.size.x + width, width), colour)
	_ci.draw_rect(Rect2(r.position.x - h, r.end.y - h, r.size.x + width, width), colour)
	_ci.draw_rect(Rect2(r.position.x - h, r.position.y + h, width, r.size.y - width), colour)
	_ci.draw_rect(Rect2(r.end.x - h, r.position.y + h, width, r.size.y - width), colour)


## A filled rounded pill in one colour (cached).
func _pill(fill: Color) -> StyleBoxFlat:
	var key := "pill" + fill.to_html()
	if not _box_styles.has(key):
		var box := StyleBoxFlat.new()
		box.bg_color = fill
		box.set_corner_radius_all(10)
		box.anti_aliasing = true
		_box_styles[key] = box
	return _box_styles[key]


## How big the stats boxes are (1 = BOX_MAX_WIDTH wide, before _box_unit) for n players on this
## screen: they share the bar (with the ALIVE box when there are more than two), and shrink as
## players are added.
func _box_scale(size: Vector2, n: int) -> float:
	var free := size.x - 2.0 * BAR_MARGIN - hud_right_inset - BOX_GAP * n
	var width := free / (maxi(n, 1) + (ALIVE_WIDTH if n > 2 else 0.0)) / _box_unit()
	return clampf(width / BOX_MAX_WIDTH, BOX_MIN_SCALE, 1.0)


## KOs per player, read from the state: in a 1v1 every stock one player loses is the other's KO.
## With more players the state doesn't record who knocked whom out, so they show as unknown (-1).
func _kills() -> PackedInt32Array:
	var n := state.fighters.size()
	var kills := PackedInt32Array()
	kills.resize(n)
	kills.fill(-1)
	if n == 2:
		for i in 2:
			kills[i] = maxi(0, rules.stocks - maxi(0, state.fighters[1 - i].stocks))
	return kills


## The box behind a player's stats, edged in their colour (-1: the neutral ALIVE box).
func _box_style(i: int, faint := false) -> StyleBoxFlat:
	var c := Color(1, 1, 1, 0.25) if i < 0 else _color_of(i)
	var key := c.to_html() + ("f" if faint else "")
	if not _box_styles.has(key):
		var box := StyleBoxFlat.new()
		box.bg_color = Color(BOX_FILL, 0.4) if faint else BOX_FILL
		box.border_color = c
		box.set_border_width_all(3)
		box.border_width_left = 3 if i < 0 else 10
		box.set_corner_radius_all(14)
		box.anti_aliasing = true
		_box_styles[key] = box
	return _box_styles[key]


## A red edge and no fill, for a box whose fighter is nearly out (its colour is set as it is drawn).
func _warn_style() -> StyleBoxFlat:
	if not _box_styles.has("warn"):
		var box := StyleBoxFlat.new()
		box.draw_center = false
		box.border_color = DANGER
		box.set_border_width_all(4)
		box.set_corner_radius_all(14)
		box.anti_aliasing = true
		_box_styles["warn"] = box
	return _box_styles["warn"]


## Whether a fighter or a crate is behind this stats box.
func _box_covered(box: Rect2) -> bool:
	for f in state.fighters:
		if not f.is_active():
			continue
		var feet := _screen_point(f.pos_x, f.pos_y)
		if box.intersects(Rect2(feet.x - 0.6 * _ppm, feet.y - 2.2 * _ppm, 1.2 * _ppm, 2.2 * _ppm)):
			return true
	for p in state.props:
		if (p.kind == Weapons.PROP_BOX or p.kind == Weapons.PROP_ITEM) and box.intersects(_screen_rect(Simulation.prop_box(p))):
			return true
	return false


# How wide each text drawn lately is, by font size: measuring one shapes it afresh, and the tags and
# the HUD draw the same few dozen every frame.
static var _widths: Dictionary = {}
static var _widths_font: Font
static var _widths_kept := 0
const WIDTHS_LIMIT := 2000


static func text_width(font: Font, text: String, font_size: int) -> float:
	if font != _widths_font or _widths_kept >= WIDTHS_LIMIT:
		_widths.clear()
		_widths_kept = 0
		_widths_font = font
	var of_size: Variant = _widths.get(font_size)
	if of_size == null:
		of_size = {}
		_widths[font_size] = of_size
	var known: Variant = (of_size as Dictionary).get(text)
	if known != null:
		return known
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	of_size[text] = width
	_widths_kept += 1
	return width


## Text centred on centre_x in one colour with an outline in another (a number edged in its
## fighter's colour, "KO!" in white edged in the victim's), over a thin dark edge.
func _text_edged(font: Font, text: String, centre_x: float, baseline_y: float, font_size: int, color: Color, edge: Color) -> void:
	var width := text_width(font, text, font_size)
	var pos := Vector2(centre_x - width / 2, baseline_y)
	var px := maxi(4, font_size / 7)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, px + 4, Color(0, 0, 0, 0.8 * color.a))
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, px, Color(edge, color.a))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## Text centred on centre_x. Measured rather than given a layout width, because draw_string clips
## text wider than the width it is given. An outline keeps it readable over the fighters.
func _text(font: Font, text: String, centre_x: float, baseline_y: float, font_size: int, color: Color, outline := true) -> void:
	var width := text_width(font, text, font_size)
	var pos := Vector2(centre_x - width / 2, baseline_y)
	if outline:
		_ci.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, maxi(4, font_size / 8), Color(OUTLINE, OUTLINE.a * minf(1.0, color.a * 1.25)))
	_ci.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## 0 to 1 over EASE_FRAMES, eased out (fast, then settling): the motion curve of polish 1.
static func ease_in(t: float) -> float:
	var k := clampf(t, 0.0, 1.0)
	return 1.0 - (1.0 - k) * (1.0 - k) * (1.0 - k)


## The status plate's fade: 0 when its words have just changed, 1 after 0.15 s. Moving dots at the
## end of a line don't count as a change.
func _status_ease() -> float:
	var key := status_big.rstrip(". ") + "|" + "|".join(Array(status_small).map(func(s: String) -> String: return s.rstrip(". ")))
	var now := Time.get_ticks_msec()
	if key != _status_key:
		_status_key = key
		_status_msec = now
	return ease_in((now - _status_msec) / (EASE_FRAMES * 1000.0 / 60.0))


## How long the weapon on a crate is drawn, in metres (three times the 0.55 it started at).
const CRATE_WEAPON := 1.65
const CRATE := Color("a0672c")
const CRATE_EDGE := Color("5a3512")
const DECOY_MARK := Color("ff3b30")  # the mark only a decoy's owner's side sees
const PULSE := Color("8fe3ff")       # a speaker's rings
const PULSE_FRAMES := 15             # how long a pulse's rings spread
const GATE_COLOURS := [Color("b85cff"), Color("3fd0ff"), Color("ff9f1c"), Color("7dff5a"), Color("ff3fa4"), Color("ffd23f")]
const BULLET := Color("ffe27a")
const ARROW := Color("6b4a2a")
const PEBBLE := Color("8d8678")
const BOLT := Color("5dffb0")
const FLASH := Color("ffd166")
const AIM := Color("ff3b30")
## A blast that hits only the nearest fighter and takes at least this long to fire (the Sniper
## Rifle) shows the line it will fire along while it winds up.
const AIM_STARTUP := 30
## A blast's flash lingers this many frames after its last active one.
const FLASH_FRAMES := 5
# Statuses on a fighter and sprays (combat spec v0.4, section 5).
const SLOWED := Color(0.35, 0.6, 1.0, 0.24)
const SLOWED_TINT := Color(0.62, 0.78, 1.0)
const NET := Color("c9b58a")
# Stuck (owner pass v2, batch 4): glue, and the Badminton shuttle.
const GLUE_GOO := Color(0.95, 0.85, 0.55, 0.92)
const GLUE_EDGE := Color(0.5, 0.38, 0.12, 0.9)
const SHUTTLE := Color(0.98, 0.98, 0.96)
const SHUTTLE_BAND := Color("2e86de")
const SHUTTLE_CORK := Color("c0392b")
const STRAND_POINTS := 9
const BALL_ART_FILL := 1.3 # a rolling ball's sprite has a margin: drawn this much bigger, the ball fills its box
var _strand := PackedVector2Array()
const TRAP_JAW := Color("b8bcc4") # a trap's steel jaws
const ICE := Color(0.7, 0.92, 1.0, 0.5)
const SPARK := Color("fff36b")
const POISON := Color("6ee05a")
const FLAME := Color("ff8a1f")
const MARK_COLOURS := [Color("ff3fa4"), Color("ffd23f"), Color("3fd0ff"), Color("7dff5a"), Color("b85cff")]
const STEAM := Color(0.95, 0.95, 1.0)
const WIND := Color(0.85, 0.95, 1.0)
const WATER := Color("4aa8ff")
const PULL := Color("ff4f6a")
const GUARD := Color("fff3c4")      # the arc a guard covers
const CLOUD := Color("8e9a6e")      # a stink cloud
const PUDDLE := Color("4aa3e8")     # a puddle that slips
const GOO := Color("6fd63a")        # a poison patch
const GLUE := Color("e0c068")       # a sticky patch
const CLAY := Color("b5652e")       # a clay wall
const HIDDEN_OWN_ALPHA := 0.35      # your own fighter, and teammates, hidden in a cloud
const LIFT := Color("b48cff")
const LEECH := Color("ff5fb8") # pink, never blood red (owner pass v2): the stream and the orbs


## The weapon a row is drawn as: itself, or for a hidden row (a part of a weapon) that weapon.
## 0 for an id that is no row.
static func _art_of(weapon: int) -> int:
	if weapon <= 0 or weapon >= WeaponTable.COUNT:
		return 0
	return WeaponTable.ROWS[weapon][WeaponTable.C_CREDIT]


## How long a weapon is drawn in the hand, in metres.
static func _length_of(weapon: int) -> float:
	var length := WeaponInfo.length(_art_of(weapon))
	return length if length > 0.0 else 0.8


## A weapon with no count to show: it never runs out (the Bowling Ball). The Belan never wears out
## either, but its count is its throws (owner pass v2), so it is shown.
static func _never_runs_out(weapon: int) -> bool:
	return weapon > 0 and weapon < WeaponTable.COUNT and WeaponTable.ROWS[weapon][WeaponTable.C_SPEND] == WeaponTable.SPEND_NEVER \
			and WeaponTable.ROWS[weapon][WeaponTable.C_RETHROW] == 0


## Effect strips (FxSprites, art pack v9): one draw each. Pixels across for an effect at its own
## size; or sized to a fighter's painted body (170 art px across: BODY_ART_M metres), so an effect
## on a fighter drawn as plain shapes (no art) fits its smaller hurtbox too.
const BODY_ART_M := 170.0 / ART_PX_PER_M
const ROLLER_ART_TALL := 0.69 # the road roller's drum is 0.69 of its frame tall
const HOLE_ART_CORE := 0.36   # the black hole's dark middle is 0.36 of its frame across
const HOLE_ART_ALPHA := 0.6   # drawn over the fighters: see-through, so whoever is caught shows


func _fx_px(key: String) -> float:
	return FxSprites.metres(key) * _ppm


func _fx_on_body(key: String, body: Rect2) -> float:
	return body.size.x * FxSprites.metres(key) / BODY_ART_M


func _fx_sprite(key: String, frame: int, at: Vector2, width: float, flip := 1.0, angle := 0.0, alpha := 1.0, stretch := Vector2.ONE) -> bool:
	return FxSprites.draw(self, key, frame, at, width, flip, angle, alpha, stretch)


## A weapon sprite with its grip at `at`, `length` metres long, turned by `angle` (radians; positive
## turns the tip down, mirrored when facing left).
## `turn` is added to that as it is (the body it is held by leaning or tumbling).
func _draw_weapon_sprite(weapon: int, at: Vector2, length: float, angle: float, facing: int, alpha := 1.0, turn := 0.0) -> void:
	var art := _art_of(weapon)
	var tex := ArtLibrary.weapon_texture(art)
	if tex == null:
		DiscArt.fill(self, at, length * _ppm * 0.3, Color(GOLD, alpha))
		return
	var k := length * _ppm / tex.get_width()
	var grip := ArtLibrary.weapon_grip(art) * Vector2(tex.get_size())
	draw_set_transform(at, angle * facing + turn, Vector2(k * facing, k))
	draw_texture(tex, -grip, Color(1, 1, 1, alpha))
	draw_set_transform_matrix(Transform2D.IDENTITY)


## The weapon in a fighter's hand, swung through its attack, and its ammo under the feet. A guard
## holds it up in front, with a pale arc over the side it covers. It moves with the painted hand
## and the body's lean, tumble and turn; a swing leaves a fading arc, a shot kicks back, and at
## rest it trails the fighter's motion a little.
func _draw_held_weapon(_font: Font, f: Fighter, i: int, seen := 1.0) -> void:
	if f.weapon == Weapons.NONE:
		return
	var hand := _screen_point(f.pos_x + Fx.ratio(45, 100) * f.facing, f.pos_y + Fx.ONE)
	var painter := _painter(i)
	var facing := f.facing
	var turn := 0.0
	var loose := 0.0 # how far it trails the fighter's motion, when nothing else moves it
	if painter != null and painter.hand_valid:
		hand = painter.hand_position # the painted front hand, so the weapon moves with the pose
		facing = painter.fx_facing
		turn = painter.fx_spin + painter.fx_lean
		seen *= painter.fx_alpha
		loose = painter.sway(f.facing, _anim_frame()) * 0.5
	if seen <= 0.01:
		return
	var angle := -0.5 # held up and forward
	var m := Simulation.current_move(f, rules.tuning)
	var length := maxf(_length_of(f.weapon), HELD_MIN_PX / maxf(1.0, _ppm))
	var grow := 1.0
	# A swing comes round over the shoulder. A poke (a swing that borrows the jab) and everything
	# that shoots or blasts points ahead, and moves with the painted hand.
	var held := WeaponTable.ROWS[f.weapon if f.weapon < WeaponTable.COUNT else 0]
	var use: int = held[WeaponTable.C_USE]
	if use == WeaponTable.USE_SWING and WeaponInfo.clip(f.weapon) != "jab":
		if m != null:
			# Drawn back and held, round in a frame or two, a little past the end, and back.
			var style := HitReact.style(Weapons.row_of_move(f.move))
			var arc: Array = HitReact.ARCS.get(style, HitReact.ARCS["swing"])
			var connected := f.hit_stop > 0 and not f.frozen_by_hit and f.attack_connected
			angle = HitReact.swing_angle(style, f.action_frame, m.startup, m.active, m.recovery, connected, -0.5)
			# The arc it cuts: from the top of the swing to the blade while it is out, then
			# closing up behind it for a few frames.
			var cut := f.action_frame - m.startup
			if cut >= 0 and cut < m.active:
				grow = 1.14 # pulled long by its own speed
				_draw_smear(hand, length * _ppm, arc[0], angle, facing, turn, _color_of(i), 0.85 * seen)
			elif cut >= m.active and cut < m.active + SMEAR_TAIL:
				var gone := float(cut - m.active + 1) / (SMEAR_TAIL + 1)
				_draw_smear(hand, length * _ppm, lerpf(arc[0], arc[1], gone), arc[1], facing, turn, _color_of(i), 0.85 * seen * (1.0 - gone))
		else:
			angle += loose
	elif m != null and f.move == MoveData.Id.WEAPON_THROW:
		angle = -1.6
	else:
		angle = 0.0 # guns, the bow, the ball and the bombs point ahead
		if m == null:
			angle += loose
		elif use == WeaponTable.USE_SHOOT or use == WeaponTable.USE_SPRAY or use == WeaponTable.USE_BLAST:
			# The shot kicks the weapon up and back, and it settles.
			var since := f.action_frame - m.startup
			if since >= 0 and since < RECOIL_FRAMES:
				var kick := recoil(since)
				angle -= 0.35 * kick
				hand.x -= facing * 10.0 * kick * _ppm / 50.0
				if since == 0:
					grow = 1.15
	if Simulation.guarding(f):
		# Brought up in front over a few frames, covering the face and body.
		var up := clampf((f.action_frame - Weapons.GUARD_FROM + 1) / 4.0, 0.0, 1.0)
		angle = lerpf(angle, -1.45, up)
		hand = hand.lerp(_screen_point(f.pos_x + Fx.ratio(55, 100) * f.facing, f.pos_y + Fx.ratio(3, 5)), up)
		var front := _screen_point(f.pos_x, f.pos_y + Fx.ratio(9, 10))
		var from := -PI / 2.0 + 0.2 if f.facing > 0 else PI / 2.0 + 0.2
		var to := PI / 2.0 - 0.2 if f.facing > 0 else 1.5 * PI - 0.2
		draw_arc(front, _ppm * 0.85, from, to, 16, Color(GUARD, 0.55 * seen * up), maxf(3.0, _ppm * 0.07), true)
	# Never shorter than HELD_MIN_PX, so a weapon reads on the whole-level view of a big room.
	# The weapon's name and ammo are in the player box, or in a room on your HUD chip (rooms v1, 2.6
	# and 3.1), never under the feet.
	if f.weapon == WeaponTable.PLANK and f.weapon_supply <= 0:
		_draw_broken_plank(hand, length * grow, angle, facing, seen, turn) # snapped on its last swing
		return
	_draw_weapon_sprite(f.weapon, hand, length * grow, angle, facing, seen, turn)


const SMEAR_TAIL := 4    # frames a swing's arc takes to close up after the blade
const SMEAR_STEPS := 8
const RECOIL_FRAMES := 12
var _smear_points := PackedVector2Array()
var _smear_colours := PackedColorArray()
var _smear_index := PackedInt32Array()


## How far a shot's kick is still out, `since` frames after it (1 at the shot).
static func recoil(since: int) -> float:
	return pow(0.75, since) if since >= 0 else 0.0


## The corners of a swing's arc into `out` (two per step: inner, outer), about `at`, from angle
## `from` to `to` (as _draw_weapon_sprite turns a weapon: positive is tip down, mirrored when facing
## left), `turn` added as it is. Returns nothing; `out` must be (steps + 1) * 2 long.
static func smear_corners(out: PackedVector2Array, at: Vector2, reach: float, from: float, to: float, facing: int, turn: float, steps: int) -> void:
	var c := cos(turn)
	var sn := sin(turn)
	for j in steps + 1:
		var a := lerpf(from, to, float(j) / steps)
		var dx := cos(a) * facing
		var dy := sin(a)
		var dir := Vector2(dx * c - dy * sn, dx * sn + dy * c)
		out[j * 2] = at + dir * (reach * 0.35)
		out[j * 2 + 1] = at + dir * (reach * 0.97)


## A swing's arc: a crescent from where the blade was to where it is, bright at the blade and
## fading back along the cut, pale with a little of the fighter's colour. One mesh, arrays kept.
func _draw_smear(at: Vector2, reach: float, from: float, to: float, facing: int, turn: float, c: Color, alpha: float) -> void:
	if alpha <= 0.01 or absf(to - from) < 0.05:
		return
	if _smear_points.is_empty():
		_smear_points.resize((SMEAR_STEPS + 1) * 2)
		_smear_colours.resize((SMEAR_STEPS + 1) * 2)
		for j in SMEAR_STEPS:
			var q := j * 2
			_smear_index.append_array(PackedInt32Array([q, q + 1, q + 3, q, q + 3, q + 2]))
	smear_corners(_smear_points, at, reach, from, to, facing, turn, SMEAR_STEPS)
	var pale := Color.WHITE.lerp(c, 0.2)
	for j in SMEAR_STEPS + 1:
		var along := float(j) / SMEAR_STEPS
		_smear_colours[j * 2] = Color(pale, alpha * 0.3 * along)
		_smear_colours[j * 2 + 1] = Color(pale, alpha * along)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _smear_index, _smear_points, _smear_colours)


## Boxes, loose weapons and flat patches on the ground (behind the fighters), or projectiles,
## walls and clouds (in front of them: a cloud hides whoever is in it).
func _draw_props(shots: bool) -> void:
	var tick := float(state.frame)
	for slot in state.props.size():
		var p := state.props[slot]
		if p.kind == Weapons.PROP_NONE or p.kind == Weapons.PROP_PENDING_BOX:
			continue
		var behind := p.kind != Weapons.PROP_SHOT or p.shot == Weapons.SHOT_DECOY \
				or (p.shot == Weapons.SHOT_ZONE and WeaponTable.ROWS[Weapons.shot_row(p)][WeaponTable.C_HIDES] == 0)
		if behind == shots:
			continue
		var r := _screen_rect(Simulation.prop_box(p))
		var centre := r.get_center()
		var dir := -1 if p.vel_x < 0 else 1
		match p.kind:
			Weapons.PROP_BOX:
				_draw_crate_fall(p, r)
				_draw_crate(r, p.weapon)
			Weapons.PROP_ITEM:
				var bob := sin(tick * 0.12) * _ppm * 0.06
				# About to go (its last 2 s): it blinks.
				var going := p.timer > rules.item_life_frames - 120
				var shown := (0.35 + 0.65 * absf(sin(tick * 0.35))) if going else 1.0
				draw_set_transform(Vector2(centre.x, r.end.y), 0.0, Vector2(1.0, 0.3))
				DiscArt.fill(self, Vector2.ZERO, _ppm * 0.5, Color(GOLD, 0.35 * shown))
				draw_set_transform_matrix(Transform2D.IDENTITY)
				_draw_weapon_sprite(p.weapon, centre + Vector2(0, bob), _length_of(p.weapon) * 0.8, 0.0, 1, shown)
			Weapons.PROP_SHOT:
				if p.shot == Weapons.SHOT_LOB and p.weapon == WeaponTable.TIFFIN_STACK:
					_draw_food(centre, slot, tick, dir) # a different food for each piece
				elif p.shot == Weapons.SHOT_LOB and p.weapon == WeaponTable.CANNON:
					_draw_cannonball(p, r, centre, dir)
				else:
					_draw_shot(p, r, centre, dir, tick)


## A Prop Box: a wooden crate with the weapon inside, big enough to tell which it is from across the
## arena. A decoy is drawn with this too, holding the weapon it pretends to.
func _draw_crate(r: Rect2, weapon: int) -> void:
	# It breathes a little, and a glint crosses it every second and a half, so it reads as
	# something to grab and not as scenery. (A decoy does exactly the same.)
	var beat := _draws % 96
	r = r.grow(r.size.x * 0.02 * (0.5 + 0.5 * sin(_draws * 0.13)))
	var centre := r.get_center()
	draw_rect(r, CRATE)
	if beat < 14:
		var gx := r.position.x + r.size.x * (beat / 14.0)
		var gw := minf(r.size.x * 0.2, r.end.x - gx)
		draw_rect(Rect2(gx, r.position.y, gw, r.size.y), Color(1, 1, 1, 0.38 * sin(beat / 14.0 * PI)))
	_draw_edge(r, CRATE_EDGE, maxf(2.0, _ppm * 0.05))
	draw_line(r.position, r.end, CRATE_EDGE, maxf(1.5, _ppm * 0.03))
	draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), CRATE_EDGE, maxf(1.5, _ppm * 0.03))
	var tex := ArtLibrary.weapon_texture(weapon)
	if tex == null:
		_draw_weapon_sprite(weapon, centre, CRATE_WEAPON, 0.0, 1)
		return
	var w := CRATE_WEAPON * _ppm
	var h := w * tex.get_height() / maxf(1.0, tex.get_width())
	if h > w: # a tall sprite: its height is the limit
		w *= w / h
		h = CRATE_WEAPON * _ppm
	draw_texture_rect(tex, Rect2(Vector2(centre.x - w / 2.0, r.position.y + r.size.y * 0.35 - h / 2.0), Vector2(w, h)), false)


## A crate in the air: a faint shaft of light down to where it will land, and its shadow there,
## so everyone sees a weapon arriving and where. (A decoy in the air gets the same.)
func _draw_crate_fall(p: Prop, r: Rect2) -> void:
	if p.grounded:
		return
	var top := _surface_below(p.pos_x, p.pos_y)
	if top == NO_SURFACE:
		return
	var floor_y := _origin.y - Fx.to_float(top) * _ppm
	if floor_y <= r.end.y + 2.0:
		return
	var x := r.get_center().x
	var half := r.size.x * 0.45
	var shaft := Color(GOLD, 0.2 + 0.06 * sin(_draws * 0.3))
	_grad_quad(Vector2(x - half, r.end.y), Vector2(x + half, r.end.y), Vector2(x + half * 1.5, floor_y), Vector2(x - half * 1.5, floor_y),
		Color(shaft, 0.0), Color(shaft, 0.0), shaft, shaft)
	var near := clampf(1.0 - (floor_y - r.end.y) / (6.0 * _ppm), 0.0, 1.0)
	draw_set_transform(Vector2(x, floor_y), 0.0, Vector2(1.0, 0.28))
	DiscArt.fill(self, Vector2.ZERO, r.size.x * (0.5 + 0.3 * near), Color(0, 0, 0, 0.18 + 0.25 * near))
	draw_set_transform_matrix(Transform2D.IDENTITY)


## A decoy (a Decoy Crate or a rigged crate): exactly a Prop Box with the weapon it pretends to hold
## (its supply). Only its owner's side sees the small mark on its corner that gives it away.
func _draw_decoy(p: Prop, r: Rect2) -> void:
	var looks := p.supply if p.supply > 0 and p.supply < WeaponTable.COUNT else Weapons.BELAN
	_draw_crate_fall(p, r)
	_draw_crate(r, looks)
	if p.owner < 0 or not _own_side(p.owner):
		return
	var at := Vector2(r.end.x, r.position.y - _ppm * 0.05) # above the corner, clear of the sprite
	DiscArt.fill(self, at, _ppm * 0.14, DECOY_MARK)
	draw_circle(at, _ppm * 0.14, OUTLINE, false, maxf(1.5, _ppm * 0.025), true)
	if WeaponTable.ROWS[Weapons.shot_row(p)][WeaponTable.C_TOUCH] == 0: # rigged: a fuse spark
		DiscArt.fill(self, at, _ppm * 0.04, Color.WHITE)


## A speaker: its sprite, and on every pulse (the match clock: frame % its rehit) rings that spread
## out in front of it for a quarter of a second, as far as the pulse reaches.
func _draw_speaker(p: Prop, r: Rect2, tick: float) -> void:
	var row := WeaponTable.ROWS[Weapons.shot_row(p)]
	var facing := -1 if p.supply < 0 else 1
	_draw_weapon_sprite(p.weapon, Vector2(r.get_center().x, r.end.y - r.size.y * 0.5), maxf(0.7, _length_of(p.weapon)), 0.0, facing)
	var every: int = maxi(1, row[WeaponTable.C_REHIT])
	var since := int(tick) % every
	var reach := Fx.to_float(row[WeaponTable.C_REACH]) * _ppm
	var mouth := Vector2(r.get_center().x + facing * r.size.x * 0.45, r.end.y - _ppm * 1.0)
	if since < PULSE_FRAMES:
		var t := float(since) / PULSE_FRAMES
		for k in 3:
			var rad := maxf(4.0, reach * clampf(t + k * 0.12, 0.0, 1.0))
			var from := -PI / 3.0 if facing > 0 else PI - PI / 3.0
			draw_arc(mouth, rad, from, from + PI * 2.0 / 3.0, 18, Color(PULSE, 0.75 * (1.0 - t)), maxf(2.0, _ppm * 0.07), true)
	else: # a faint hint of where it will pulse, so nobody is caught by surprise
		draw_arc(mouth, _ppm * 0.35, -PI / 4.0 if facing > 0 else PI - PI / 4.0, (PI / 4.0) if facing > 0 else PI + PI / 4.0, 8,
			Color(PULSE, 0.35), maxf(1.5, _ppm * 0.04), true)


## A gate: a swirl the size of its box, turning; a pair (the same owner) shares a colour, and one with
## no partner yet is drawn faint.
func _draw_gate(p: Prop, r: Rect2, tick: float) -> void:
	var colour: Color = GATE_COLOURS[maxi(0, p.owner) % GATE_COLOURS.size()]
	var paired := false
	for q in state.props:
		if q != p and q.kind == Weapons.PROP_SHOT and q.shot == Weapons.SHOT_GATE and q.owner == p.owner:
			paired = true
	var fade := clampf(p.timer / 60.0, 0.0, 1.0) * (1.0 if paired else 0.45)
	var centre := r.get_center()
	var rad := r.size.y * 0.5
	DiscArt.fill(self, centre, rad, Color(colour, 0.22 * fade))
	for k in 3:
		var turn := tick * 0.12 + k * TAU / 3.0
		draw_arc(centre, rad * (0.35 + 0.22 * k), turn, turn + PI * 1.1, 14, Color(colour, 0.9 * fade), maxf(2.0, _ppm * 0.06), true)
	draw_circle(centre, rad, Color(colour.lightened(0.3), 0.8 * fade), false, maxf(2.0, _ppm * 0.05), true)


## The anvil: its sprite where it hangs or falls, and its shadow on the first platform under it,
## darker and smaller the nearer it comes, so everyone can see where it will land.
func _draw_drop(p: Prop, r: Rect2) -> void:
	var top := Simulation.top_below(rules.stage, p.pos_x, p.pos_y)
	if not top.is_empty():
		var floor_at := _screen_point(p.pos_x, top[0])
		var height := Fx.to_float(p.pos_y - top[0])
		var near := clampf(1.0 - height / 9.0, 0.0, 1.0)
		var w := r.size.x * (0.9 - 0.25 * near)
		draw_set_transform(floor_at, 0.0, Vector2(1.0, 0.28))
		DiscArt.fill(self, Vector2.ZERO, w, Color(0, 0, 0, 0.25 + 0.35 * near))
		draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_weapon_sprite(p.weapon, r.get_center(), maxf(0.8, _length_of(p.weapon)), 0.0, 1)


## A shot, with its weapon's sprite: by the look its row asks for (WeaponInfo.shot), else by its
## flight. A flight with no drawing of its own here is the weapon's sprite at the prop's box, so no
## prop a later weapon adds can be on the stage unseen.
func _draw_shot(p: Prop, r: Rect2, centre: Vector2, dir: int, tick: float) -> void:
	var length := _length_of(p.weapon)
	match WeaponInfo.shot(p.weapon):
		"spin": # the thing itself, spinning (a thrown star); the Chappal has its own four quarter turns
			if p.weapon == WeaponTable.CHAPPAL and _fx_sprite("chappal-spin", int(tick) / 2 % 4, centre, _fx_px("chappal-spin"), dir):
				return
			_draw_weapon_sprite(p.weapon, centre, maxf(0.5, length * 0.85), tick * 0.6 * dir, 1)
			return
		"pebble":
			DiscArt.fill(self, centre, maxf(5.0, _ppm * 0.13), PEBBLE)
			draw_circle(centre, maxf(5.0, _ppm * 0.13), OUTLINE, false, maxf(1.5, _ppm * 0.03), true)
			return
		"bolt": # a glowing energy bolt
			var tail := centre - Vector2(dir * maxf(18.0, _ppm * 0.55), 0)
			var head := centre + Vector2(dir * _ppm * 0.2, 0)
			draw_line(tail, head, Color(BOLT, 0.35), maxf(6.0, _ppm * 0.22))
			draw_line(tail.lerp(head, 0.3), head, BOLT, maxf(3.0, _ppm * 0.11))
			DiscArt.fill(self, head, _ppm * 0.09, Color.WHITE)
			return
		"rocket":
			_draw_rocket(p, centre, null)
			return
		"orb": # a dark ball with a purple glow, easy to see
			var orb := r.size.x * 0.5 * (1.0 + 0.05 * sin(tick * 0.35))
			DiscArt.fill(self, centre, orb * 1.3, Color(0.55, 0.25, 0.95, 0.25))
			DiscArt.fill(self, centre, orb, Color(0.35, 0.12, 0.6, 0.85))
			DiscArt.fill(self, centre, orb * 0.55, Color("14081f"))
			return
		"wave": # a shockwave running along the ground
			var base := Vector2(centre.x, r.end.y)
			for k in 3:
				var h := r.size.y * (1.1 - 0.3 * k)
				var x := base.x - dir * _ppm * 0.3 * k
				draw_colored_polygon(PackedVector2Array([Vector2(x - dir * _ppm * 0.5, base.y), Vector2(x, base.y - h),
					Vector2(x + dir * _ppm * 0.25, base.y)]), Color(BOLT, 0.7 - 0.2 * k))
			return
	match p.shot:
		Weapons.SHOT_ROLL:
			var row := WeaponTable.ROWS[Weapons.shot_row(p)]
			if row[WeaponTable.C_GROW] != 0:
				# It grows as it goes (the Chicken: shot_half), wobbling, and swells and shakes just before it pops.
				var grown := float(Weapons.shot_half(p)) / maxf(1.0, float(row[WeaponTable.C_SIZE]))
				var life: int = maxi(1, row[WeaponTable.C_LIFE])
				var left := life - p.age
				var shake := (0.18 * sin(tick * 2.1)) if left < 30 else 0.12 * sin(tick * 0.5)
				var swell := 1.0 + (0.12 * (1.0 - left / 30.0) if left < 30 else 0.0)
				# The clockwork hen (fx strip): walking on twos, pinned to the ground, tipping as it shakes.
				if not _fx_sprite("chicken-walk", int(tick) / 2 % 4, Vector2(centre.x, r.end.y), length * grown * swell * 1.05 * _ppm, dir, shake * 0.5 * dir):
					_draw_weapon_sprite(p.weapon, Vector2(centre.x, r.end.y - r.size.y * 0.45), length * grown * swell, shake, dir)
			elif row[WeaponTable.C_EFFECT] == WeaponTable.EFFECT_FLATTEN and FxSprites.has("road-roller"):
				# The road roller (thrown, owner pass v2; fx strip): its drum on the floor, as tall as
				# its box, spokes turning on twos, with speed streaks behind it.
				_fx_sprite("road-roller", int(tick) / 2 % 4, Vector2(centre.x, r.end.y), r.size.y / ROLLER_ART_TALL, dir)
				_draw_speed_streaks(r, centre, dir, r.size.y / ROLLER_ART_TALL * 0.45)
			else:
				# Drawn as wide as its box (the Bowling Ball: 1.3 m since owner pass v2), turning as it rolls.
				var across := maxf(length, r.size.x / _ppm * BALL_ART_FILL)
				_draw_weapon_sprite(p.weapon, centre, across, Fx.to_float(p.pos_x) / maxf(0.15, across * 0.5), 1)
				if row[WeaponTable.C_EFFECT] == WeaponTable.EFFECT_FLATTEN:
					_draw_speed_streaks(r, centre, dir, r.size.x * 0.55) # the road roller without its strip
		Weapons.SHOT_BULLET: # a trail at least 18 px long and 3 px thick, however far out the camera is
			draw_line(centre, centre - Vector2(dir * maxf(18.0, _ppm * 0.45), 0), BULLET, maxf(3.0, _ppm * 0.06))
		Weapons.SHOT_ARROW when p.weapon >= WeaponTable.THROWN_SPEAR and p.weapon <= WeaponTable.THROWN_TRIDENT:
			# A thrown spear, pitchfork or trident: the weapon itself, flying point first along its path.
			var fly := -atan2(Fx.to_float(p.vel_y), absf(Fx.to_float(p.vel_x)))
			var span := maxf(1.2, length)
			var back := Vector2(cos(fly) * dir, sin(fly)) * span * _ppm * 0.5
			# Its trail (fx strip) streaming from the shaft's back end, under it.
			var grip_x := ArtLibrary.weapon_grip(_art_of(p.weapon)).x
			var unit := Vector2(cos(fly) * dir, sin(fly))
			_fx_sprite("javelin-trail", int(tick) / 2 % 4, centre - back - unit * grip_x * span * _ppm, _fx_px("javelin-trail"), dir, fly * dir)
			_draw_weapon_sprite(p.weapon, centre - back, span, fly, dir)
		Weapons.SHOT_ARROW:
			var tip := centre + Vector2(dir * _ppm * 0.35, 0)
			draw_line(tip, tip - Vector2(dir * maxf(18.0, _ppm * 0.75), 0), ARROW, maxf(3.0, _ppm * 0.05))
			draw_colored_polygon(PackedVector2Array([tip + Vector2(dir * _ppm * 0.12, 0),
				tip + Vector2(0, -_ppm * 0.07), tip + Vector2(0, _ppm * 0.07)]), Color("d8d8e0"))
		Weapons.SHOT_BOMB:
			_draw_weapon_sprite(p.weapon, centre, length * 0.82, 0.0, dir)
			if int(tick) % 6 < 3:
				DiscArt.fill(self, centre + Vector2(0, -_ppm * 0.3), _ppm * 0.08, Color("ffb020"))
		Weapons.SHOT_PAD:
			# The trampoline lies flat on the ground, as wide as its box.
			var bed := ArtLibrary.weapon_texture(_art_of(p.weapon))
			var squash := 1.0 + 0.06 * sin(tick * 0.3)
			if bed == null:
				draw_rect(Rect2(r.position.x, r.end.y - _ppm * 0.25, r.size.x, _ppm * 0.25), Color("3aa0e8"))
			else:
				# Only the painted part of the picture (the v9 one has blank rows round the pad), as wide
				# as the pad (2.4 m since owner pass v2), its own shape, its bottom on the floor.
				var used := ArtLibrary.weapon_used_rect(_art_of(p.weapon))
				var w := r.size.x * 1.1
				var h := minf(w * used.size.y / maxf(1.0, used.size.x), _ppm * 0.9) * squash
				draw_texture_rect_region(bed, Rect2(Vector2(centre.x - w / 2.0, r.end.y - h), Vector2(w, h)), used)
		Weapons.SHOT_MINE:
			# A mine has a light: dim while it arms, then blinking red. A trap (a mine with no blast)
			# is just its sprite, faded while it arms.
			var armed := p.timer <= 0
			var trap: bool = WeaponTable.ROWS[Weapons.shot_row(p)][WeaponTable.C_BLAST] == 0
			# Its light blinks faster as its own timer runs out (owner pass v2: 5 s, then it bursts).
			var life: int = WeaponTable.ROWS[Weapons.shot_row(p)][WeaponTable.C_LIFE]
			var period := 20
			if life > 0:
				var left := life - p.age
				period = 4 if left < 60 else (10 if left < 150 else 20)
			var lit := armed and int(tick) % period < period / 2
			# A real mine (fx strip): unlit, or armed with its red light on. The trap keeps its sprite.
			var sprite := not trap and _fx_sprite("mine-planted", 1 if lit else 0, Vector2(centre.x, r.end.y), _fx_px("mine-planted"))
			if not sprite:
				_draw_weapon_sprite(p.weapon, Vector2(centre.x, r.end.y - _ppm * 0.18), length, 0.0, 1, 0.55 if trap and not armed else 1.0)
			if not trap and not sprite and (not armed or lit):
				DiscArt.fill(self, Vector2(centre.x, r.end.y - _ppm * 0.42), _ppm * (0.09 if period == 4 else 0.07), Color("ff3b30") if armed else Color("7a6a60"))
		Weapons.SHOT_ZONE:
			_draw_zone(p, r, tick)
		Weapons.SHOT_WALL:
			_draw_wall(p, r)
		Weapons.SHOT_MISSILE:
			_draw_rocket(p, centre, ArtLibrary.weapon_texture(_art_of(p.weapon)))
		Weapons.SHOT_HOLE:
			_draw_hole(p, r, centre, tick)
		Weapons.SHOT_THROWN, Weapons.SHOT_BOOMERANG, Weapons.SHOT_LOB:
			_draw_weapon_sprite(p.weapon, centre, length * 0.9, tick * 0.45 * dir, 1)
		Weapons.SHOT_DECOY:
			_draw_decoy(p, r)
		Weapons.SHOT_SPEAKER:
			_draw_speaker(p, r, tick)
		Weapons.SHOT_GATE:
			_draw_gate(p, r, tick)
		Weapons.SHOT_DROP:
			_draw_drop(p, r)
		_:
			_draw_sprite_in_box(p.weapon, r)


## The road roller's speed streaks: three white lines trailing from `back` pixels behind its middle.
func _draw_speed_streaks(r: Rect2, centre: Vector2, dir: int, back: float) -> void:
	for n in 3:
		var y := r.position.y + r.size.y * (0.25 + 0.25 * n)
		var x := centre.x - dir * back
		draw_line(Vector2(x, y), Vector2(x - dir * _ppm * (0.7 + 0.25 * n), y), Color(1, 1, 1, 0.65 - 0.15 * n), maxf(2.0, _ppm * 0.05))


## A black hole (owner pass v2, batch 3). Flying: a dark ball with a purple rim, spinning. Open: it
## rises and grows (its box: Weapons.shot_half), so its inside, the part that bites, is drawn as big
## as its box: a see-through dark disc (whoever is caught in it stays visible) round a black middle,
## a turning ring of glow on its rim that flashes on every bite. Spiral arms turn in from two and a
## half times its size, faster as the pull goes on. A dashed red ring marks the distance a run can no
## longer get away from at its pull now (reach * (1 - run speed / pull): the rule made readable).
## In its last IMPLODE_FRAMES a ring races in before it bursts. With the fx strips, the open hole is
## the vortex strip (its dark middle the size of the box, see-through: HOLE_ART_ALPHA) and the
## collapse strip, with the dashed ring and the bite flash still drawn here; the flying ball stays shapes.
func _draw_hole(p: Prop, r: Rect2, centre: Vector2, tick: float) -> void:
	var hole := WeaponTable.ROWS[Weapons.shot_row(p)]
	var frames: int = maxi(1, hole[WeaponTable.C_PULL_FRAMES])
	if p.timer > frames:
		var ball := _ppm * 0.32
		DiscArt.fill(self, centre, ball * 1.3, Color(0.6, 0.3, 0.95, 0.5))
		DiscArt.fill(self, centre, ball, Color("14081f"))
		draw_arc(centre, ball * 0.75, tick * 0.3, tick * 0.3 + PI, 10, Color(HOLE_GLOW, 0.9), maxf(2.0, _ppm * 0.05), true)
		return
	var open := Weapons.hole_open(p, hole)
	var progress := float(open) / frames
	var appear := minf(1.0, open / 20.0)
	var core := maxf(_ppm * 0.3, r.size.x * 0.5)
	var pull := Fx.to_float(Weapons.hole_pull(p, hole))
	var run := Fx.to_float(rules.tuning.run_speed)
	var escape := Fx.to_float(hole[WeaponTable.C_REACH]) * (1.0 - run / pull) if pull > run else 0.0
	if escape * _ppm > core + _ppm * 0.5:
		# Inside it, a faint red: no running out of this.
		var er := escape * _ppm
		DiscArt.fill(self, centre, er, Color(PULL, 0.06 * appear))
		draw_set_transform(centre, tick * 0.01, Vector2(er, er))
		draw_multiline(_dashed_circle(), Color(0.2, 0.0, 0.05, 0.5 * appear), maxf(9.0, _ppm * 0.22) / er)
		draw_multiline(_dashed_circle(), Color(PULL, 0.95 * appear), maxf(5.0, _ppm * 0.13) / er)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	var bite := state.frame % Weapons.HOLE_BITE_FRAMES < 2
	var implode := p.timer <= IMPLODE_FRAMES
	# The vortex (fx strip), its dark middle as big as the box, see-through over whoever it holds; in
	# its last IMPLODE_FRAMES the collapse. The rim still flashes on each bite.
	var art := 2.0 * core / HOLE_ART_CORE
	if implode:
		var u := 1.0 - float(p.timer) / IMPLODE_FRAMES
		if _fx_sprite("black-hole-implode", mini(4, (IMPLODE_FRAMES - p.timer) * 5 / IMPLODE_FRAMES), centre, art, 1.0, 0.0, lerpf(HOLE_ART_ALPHA, 1.0, u)):
			return
	elif _fx_sprite("black-hole", int(tick) / 2 % 6, centre, art, 1.0, 0.0, HOLE_ART_ALPHA * appear):
		if bite:
			draw_arc(centre, core, -tick * 0.15, -tick * 0.15 + PI * 1.4, 28, Color(HOLE_GLOW.lightened(0.35), 0.95 * appear), maxf(3.0, _ppm * 0.14), true)
		return
	# Four spiral arms from 2.5 times its size in to its rim (the arm is 5 to 2 units: 2 units = its rim).
	var spin := tick * (0.08 + 0.12 * progress)
	var arm_scale := core / 2.0
	for k in 4:
		draw_set_transform(centre, spin + k * TAU / 4.0, Vector2(arm_scale, arm_scale))
		draw_polyline(_spiral_arm(), Color(HOLE_GLOW.lightened(0.2), 0.8 * appear), maxf(4.0, _ppm * 0.1) / arm_scale)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var shrink := 1.0
	if implode:
		# The implosion: a ring racing in from twice its size, the hole shrinking to a bright point.
		var u := 1.0 - float(p.timer) / IMPLODE_FRAMES
		draw_circle(centre, core * lerpf(2.0, 0.1, u * u), Color(1, 1, 1, 0.5 + 0.5 * u), false, maxf(3.0, _ppm * 0.12), true)
		shrink = 1.0 - 0.7 * u
		DiscArt.fill(self, centre, core * shrink * 1.2, Color(HOLE_GLOW, 0.4 + 0.5 * u))
	var c := core * shrink
	DiscArt.fill(self, centre, c * 1.12, Color(0.6, 0.3, 0.95, 0.35 * appear))
	DiscArt.fill(self, centre, c, Color(0.06, 0.02, 0.1, 0.55))
	DiscArt.fill(self, centre, c * 0.32, Color("0a0410"))
	# The rim: a turning ring of glow, brighter on each bite.
	var rim := Color(HOLE_GLOW.lightened(0.35 if bite else 0.0), (0.95 if bite else 0.7) * appear)
	draw_arc(centre, c, -tick * 0.15, -tick * 0.15 + PI * 1.4, 28, rim, maxf(3.0, _ppm * (0.14 if bite else 0.09)), true)
	draw_arc(centre, c * 0.8, tick * 0.22, tick * 0.22 + PI * 0.9, 20, Color(HOLE_GLOW, 0.45 * appear), maxf(2.0, _ppm * 0.05), true)


## A locked missile's mark (owner pass v2, batch 3: the RPG): a red reticle turning on the fighter
## it steers at, so everyone sees who it is after. On its own shooter it is doubled and yellow.
func _draw_locks() -> void:
	var fighters := state.fighters
	for p in state.props:
		if p.kind != Weapons.PROP_SHOT or p.shot != Weapons.SHOT_MISSILE or p.target <= 0 or p.target > fighters.size():
			continue
		var f := fighters[p.target - 1]
		if not f.is_active():
			continue
		var at := _screen_point(f.pos_x, f.pos_y + rules.tuning.height / 2)
		var own := p.target - 1 == p.owner
		var col := Color("ffd23c") if own else Color("ff3b30")
		var rad := _ppm * (0.85 + 0.08 * sin(state.frame * 0.4))
		var w := maxf(2.0, _ppm * 0.06)
		draw_arc(at, rad, 0.0, TAU, 24, Color(col, 0.85), w, true)
		if own:
			draw_arc(at, rad * 1.25, 0.0, TAU, 24, Color(col, 0.6), w, true)
		var turn := state.frame * 0.05
		for k in 4:
			var d := Vector2.from_angle(turn + k * TAU / 4.0)
			draw_line(at + d * rad * 0.55, at + d * rad * 1.2, col, w, true)


static var _dashes := PackedVector2Array()
static var _arm := PackedVector2Array()


## A unit circle in 40 dashes, as pairs for draw_multiline (made once).
static func _dashed_circle() -> PackedVector2Array:
	if _dashes.is_empty():
		for k in 40:
			var a := TAU * k / 40.0
			_dashes.append(Vector2.from_angle(a))
			_dashes.append(Vector2.from_angle(a + TAU / 40.0 * 0.55))
	return _dashes


## One spiral arm, in metres from the middle: from 5 m out curling in to 2 m (made once).
static func _spiral_arm() -> PackedVector2Array:
	if _arm.is_empty():
		for k in 11:
			var u := k / 10.0
			_arm.append(Vector2.from_angle(u * 1.9) * lerpf(5.0, 2.0, u))
	return _arm


## A zone: a flat patch on the ground coloured by what it does (a puddle blue, goo green, glue amber),
## or for a row that hides a soft, nearly opaque cloud over its whole box, drawn in front of the
## fighters. Both fade out over their last second.
func _draw_zone(p: Prop, r: Rect2, tick: float) -> void:
	var row := WeaponTable.ROWS[Weapons.shot_row(p)]
	var fade := clampf(p.timer / 60.0, 0.0, 1.0)
	if row[WeaponTable.C_HIDES] != 0:
		var puffs := 7
		for k in puffs:
			var t := float(k) / (puffs - 1)
			var wobble := sin(tick * 0.05 + k * 1.7) * _ppm * 0.12
			var at := Vector2(r.position.x + r.size.x * (0.1 + 0.8 * t), r.end.y - r.size.y * (0.35 + 0.25 * sin(k * 2.3)) + wobble)
			DiscArt.fill(self, at, r.size.y * 0.42, Color(CLOUD, 0.82 * fade))
		DiscArt.fill(self, r.get_center(), r.size.y * 0.45, Color(CLOUD.darkened(0.15), 0.9 * fade))
		return
	var colour := GLUE
	match row[WeaponTable.C_EFFECT]:
		WeaponTable.EFFECT_SLIP: colour = PUDDLE
		WeaponTable.EFFECT_POISON, WeaponTable.EFFECT_BURN: colour = GOO
	var patch := Rect2(r.position.x, r.end.y - _ppm * 0.2, r.size.x, _ppm * 0.3)
	draw_set_transform(patch.get_center(), 0.0, Vector2(1.0, patch.size.y / maxf(1.0, patch.size.x)))
	DiscArt.fill(self, Vector2.ZERO, patch.size.x * 0.5, Color(colour, 0.85 * fade))
	DiscArt.fill(self, Vector2.ZERO, patch.size.x * 0.32, Color(colour.lightened(0.25), 0.5 * fade))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	for k in 3: # a few bubbles or glints, on the match clock
		var t := fmod(tick / 40.0 + k / 3.0, 1.0)
		draw_circle(Vector2(patch.position.x + patch.size.x * (0.2 + 0.3 * k), patch.position.y - t * _ppm * 0.2), _ppm * 0.05 * (1.0 - t),
			Color(colour.lightened(0.4), 0.8 * fade))


## A wall: a clay block as big as its box, cracking with every swing it has taken (its wear).
func _draw_wall(p: Prop, r: Rect2) -> void:
	var brk: int = maxi(1, WeaponTable.ROWS[Weapons.shot_row(p)][WeaponTable.C_BRK])
	draw_rect(r, CLAY)
	var band := r.size.y / 4.0
	for k in 3:
		draw_line(Vector2(r.position.x, r.position.y + band * (k + 1)), Vector2(r.end.x, r.position.y + band * (k + 1)), CLAY.darkened(0.25), maxf(1.0, _ppm * 0.02))
	_draw_edge(r, CLAY.darkened(0.45), maxf(2.0, _ppm * 0.05))
	var wear := mini(p.ignore_fighter, brk)
	for k in wear * 2: # cracks, more of them as it wears
		var x := r.position.x + r.size.x * (0.2 + 0.6 * fmod(k * 0.37 + 0.1, 1.0))
		var y := r.position.y + r.size.y * (0.15 + 0.7 * fmod(k * 0.53 + 0.2, 1.0))
		draw_polyline(PackedVector2Array([Vector2(x, y), Vector2(x + _ppm * 0.15, y + _ppm * 0.2), Vector2(x + _ppm * 0.05, y + _ppm * 0.4)]),
			Color("2b1a10"), maxf(1.5, _ppm * 0.03))


## A rocket flying the way it is heading, with its smoke: the weapon's own sprite (the Homing
## Missile is its rocket), or with no sprite a plain drawn rocket (the RPG's launcher stays in the
## hand). Flown the other way it is flipped, so it is never upside down.
func _draw_rocket(p: Prop, centre: Vector2, rocket: Texture2D) -> void:
	var heading := Vector2(float(p.vel_x), -float(p.vel_y))
	var turn := heading.angle() if heading.length_squared() > 0.0 else 0.0
	for k in 3: # its smoke
		DiscArt.fill(self, centre - Vector2.from_angle(turn) * _ppm * (0.45 + 0.22 * k), _ppm * (0.12 - 0.025 * k), Color(0.9, 0.9, 0.9, 0.5 - 0.13 * k))
	var flip := -1.0 if absf(turn) > PI / 2.0 else 1.0
	draw_set_transform(centre, turn, Vector2(1.0, flip))
	if rocket == null:
		var body := _ppm * 0.7
		var thick := _ppm * 0.24
		draw_rect(Rect2(-body / 2.0, -thick / 2.0, body, thick), Color("5d7a2e"))
		_draw_edge(Rect2(-body / 2.0, -thick / 2.0, body, thick), OUTLINE, maxf(1.5, _ppm * 0.03))
		draw_colored_polygon(PackedVector2Array([Vector2(body / 2.0, -thick / 2.0), Vector2(body / 2.0 + thick * 1.3, 0.0),
			Vector2(body / 2.0, thick / 2.0)]), Color("e8483c"))
		draw_colored_polygon(PackedVector2Array([Vector2(-body / 2.0, -thick * 0.4), Vector2(-body / 2.0 - thick * 1.2, 0.0),
			Vector2(-body / 2.0, thick * 0.4)]), Color("ffb020"))
	else:
		var w := _ppm * 0.9
		var h := w * rocket.get_height() / maxf(1.0, rocket.get_width())
		draw_texture_rect(rocket, Rect2(Vector2(-w / 2.0, -h / 2.0), Vector2(w, h)), false)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## The fallback for a prop this view has no drawing for: a faint outline of its box, and its
## weapon's sprite standing on the box's floor (as big as fits, and never smaller than 0.6 m).
func _draw_sprite_in_box(weapon: int, r: Rect2) -> void:
	draw_rect(r, Color(1, 1, 1, 0.12))
	_draw_edge(r, Color(1, 1, 1, 0.4), maxf(1.5, _ppm * 0.03))
	var tex := ArtLibrary.weapon_texture(_art_of(weapon))
	if tex == null:
		DiscArt.fill(self, r.get_center(), maxf(_ppm * 0.2, minf(r.size.x, r.size.y) * 0.4), GOLD)
		return
	var size := Vector2(tex.get_size())
	var k := maxf(minf(r.size.x / size.x, r.size.y / size.y), _ppm * 0.6 / maxf(size.x, size.y))
	size *= k
	draw_texture_rect(tex, Rect2(Vector2(r.get_center().x - size.x / 2.0, r.end.y - size.y), size), false)


## A blast, from the fighter's own move and frame (so a room draws it too). On its active frames
## and a few after: a flash the length of its box. A blast on both sides is a dome over the whole
## box; one that hits only the nearest fighter is a tracer that stops in whoever it hit; any
## other is a cone from the muzzle. Before that, a slow blast that hits only the nearest fighter
## (the Sniper Rifle) shows the line it will fire along, for everyone to see.
func _draw_blasts() -> void:
	for i in state.fighters.size():
		var f := state.fighters[i]
		if not f.is_active() or f.action != Fighter.Action.ATTACK:
			continue
		var row := WeaponTable.ROWS[Weapons.row_of_move(f.move)]
		if row[WeaponTable.C_USE] != WeaponTable.USE_BLAST:
			continue
		var m := rules.tuning.moves.get_move(f.move)
		var box := Simulation.move_hitbox(f, m)
		var r := _screen_rect(box)
		var first: bool = row[WeaponTable.C_FIRST] != 0
		var mid_y := r.get_center().y
		var muzzle := Vector2(r.position.x if f.facing > 0 else r.end.x, mid_y)
		var far := Vector2(r.end.x if f.facing > 0 else r.position.x, mid_y)
		if first:
			far.x = _first_on_the_line(i, box, far.x)
		if Weapons.row_of_move(f.move) == WeaponTable.RAY_GUN:
			_draw_ray_gun(f, m, muzzle, far)
			continue
		if f.action_frame < m.startup:
			if first and m.startup >= AIM_STARTUP:
				# The aim line: steadier and brighter as the shot comes, blinking in its last frames.
				var ready := float(f.action_frame) / m.startup
				if ready < 0.8 or f.action_frame % 4 < 2:
					draw_line(muzzle, far, Color(AIM, 0.25 + 0.55 * ready), maxf(1.5, _ppm * 0.03))
					DiscArt.fill(self, far, _ppm * (0.06 + 0.08 * ready), Color(AIM, 0.5 + 0.4 * ready))
			continue
		var age := f.action_frame - m.startup
		if age >= m.active + FLASH_FRAMES:
			continue
		var fade := 1.0 - float(age) / (m.active + FLASH_FRAMES)
		if m.hits_both_sides:
			# As wide as the box from its first frame (a hit freezes the move there), with a ring
			# that keeps racing out on the match clock.
			var reach := r.size.x / 2.0
			var wave := fmod(state.frame / 8.0, 1.0)
			draw_set_transform(Vector2(r.get_center().x, r.end.y), 0.0, Vector2(1.0, r.size.y / maxf(1.0, reach)))
			var dome := PackedVector2Array()
			for k in 25:
				dome.append(Vector2.from_angle(PI + PI * k / 24.0) * reach)
			draw_colored_polygon(dome, Color(1, 1, 1, 0.2 * fade))
			draw_arc(Vector2.ZERO, reach, PI, TAU, 24, Color(FLASH, 0.9 * fade), maxf(3.0, _ppm * 0.1), true)
			draw_arc(Vector2.ZERO, reach * (0.3 + 0.7 * wave), PI, TAU, 24, Color(1, 1, 1, 0.6 * fade * (1.0 - wave)), maxf(2.0, _ppm * 0.06), true)
			draw_set_transform_matrix(Transform2D.IDENTITY)
			continue
		if first:
			draw_line(muzzle, far, Color(FLASH, 0.45 * fade), maxf(5.0, _ppm * 0.16))
			draw_line(muzzle, far, Color(1, 1, 1, 0.95 * fade), maxf(2.0, _ppm * 0.05))
			DiscArt.fill(self, far, _ppm * 0.22 * fade, Color(1, 1, 1, 0.8 * fade))
		else:
			var half := r.size.y / 2.0
			draw_colored_polygon(PackedVector2Array([muzzle + Vector2(0, -half * 0.25), Vector2(far.x, r.position.y),
				Vector2(far.x, r.end.y), muzzle + Vector2(0, half * 0.25)]), Color(FLASH, 0.5 * fade))
		DiscArt.fill(self, muzzle, _ppm * 0.28 * fade, Color(1, 1, 1, 0.9 * fade))


## A spray's stream, from the fighter's own move and frame (so a room draws it too), on every frame
## its box is out: a cone the size of the box, or for a row that touches only the nearest fighter a
## beam that stops in them, coloured by what the stream does.
func _draw_sprays() -> void:
	for i in state.fighters.size():
		var f := state.fighters[i]
		if not f.is_active() or f.action != Fighter.Action.ATTACK:
			continue
		var row := WeaponTable.ROWS[Weapons.row_of_move(f.move)]
		if row[WeaponTable.C_USE] != WeaponTable.USE_SPRAY:
			continue
		var m := rules.tuning.moves.get_move(f.move)
		if not m.is_active_on(f.action_frame):
			continue
		var box := Simulation.move_hitbox(f, m)
		if row[WeaponTable.C_GROW_TICKS] > 0 and row[WeaponTable.C_BOTH] == 0:
			# A stream that grows (the Pichkari): only as far as the sim's own box reaches this tick.
			box = FxRect.new(f.pos_x + row[WeaponTable.C_BOX_NEAR] * f.facing, box.min_y,
					f.pos_x + Weapons.spray_far(row, f.burst_shots) * f.facing, box.max_y)
		var r := _screen_rect(box)
		var colour := _spray_colour(row)
		var mid_y := r.get_center().y
		var muzzle := Vector2(r.position.x if f.facing > 0 else r.end.x, mid_y)
		var far := Vector2(r.end.x if f.facing > 0 else r.position.x, mid_y)
		var flicker := 0.8 + 0.2 * sin(state.frame * 0.9 + i)
		if row[WeaponTable.C_FIRST] != 0:
			far.x = _first_on_the_line(i, box, far.x)
			draw_line(muzzle, far, Color(colour, 0.45 * flicker), maxf(6.0, _ppm * 0.2))
			draw_line(muzzle, far, Color(colour.lightened(0.5), 0.9), maxf(2.0, _ppm * 0.05))
			for k in 3: # pulses running along it
				var t := fmod(state.frame / 10.0 + k / 3.0, 1.0)
				DiscArt.fill(self, muzzle.lerp(far, t), _ppm * 0.08, Color(1, 1, 1, 0.7 * (1.0 - t)))
			continue
		var half := r.size.y / 2.0
		draw_colored_polygon(PackedVector2Array([muzzle + Vector2(0, -half * 0.2), Vector2(far.x, r.position.y),
			Vector2(far.x, r.end.y), muzzle + Vector2(0, half * 0.2)]), Color(colour, 0.42 * flicker))
		for k in 5: # puffs of it, carried out along the cone on the match clock
			var t := fmod(state.frame / 14.0 + k / 5.0, 1.0)
			var at := muzzle.lerp(far, t) + Vector2(0, sin(k * 2.1 + state.frame * 0.3) * half * 0.6 * t)
			DiscArt.fill(self, at, _ppm * (0.08 + 0.22 * t), Color(colour.lightened(0.3), 0.75 * (1.0 - t)))


## What a spray looks like, by what it does: flame, ice, a leech's tether, a magnet's pull, the
## gravity beam, a gust, a water jet, sparks (a saw) or steam.
static func _spray_colour(row: PackedInt64Array) -> Color:
	match row[WeaponTable.C_EFFECT]:
		WeaponTable.EFFECT_BURN: return FLAME
		WeaponTable.EFFECT_CHILL: return ICE
		WeaponTable.EFFECT_LEECH: return LEECH
		WeaponTable.EFFECT_POISON: return POISON
		WeaponTable.EFFECT_SLOW: return SLOWED
	if row[WeaponTable.C_DRIFT] < 0:
		return PULL
	if row[WeaponTable.C_LIFT] > 0:
		return LIFT
	if row[WeaponTable.C_BLOW] != 0:
		return WIND
	if row[WeaponTable.C_DRIFT] > 0:
		return WATER
	if row[WeaponTable.C_CHIP] != 0 and row[WeaponTable.C_WALK] != 0:
		return SPARK
	return STEAM


## A fighter's statuses, over its body: slowed, a blue tint; marked, splats of colour; poisoned,
## green bubbles, or burning, small flames (by the row of the weapon it came from); held, by the
## weapon holding it: an ice block (a freeze), sparks (a shock), a spin (a slip), a trap's jaws (a root
## by a trap) or a net (any other root).
func _draw_statuses(f: Fighter, i: int) -> void:
	if f.mark_frames <= 0 and f.dot_frames <= 0 and f.stun_weapon == 0 and f.slow_frames <= 0 and f.bucket_frames <= 0 \
			and f.stuck_frames <= 0:
		return
	if f.bucket_frames > 0:
		_draw_bucket(f, i)
	var body := _screen_rect(Simulation.hurtbox(f, rules.tuning))
	var painted := _painter(i) != null
	if painted:
		# The painted fighter is rounder and bigger than its hurtbox: cover the art.
		var px := _ppm / ART_PX_PER_M
		var feet := _screen_point(f.pos_x, f.pos_y)
		if _held_feet.has(i) and int(_held_feet[i][0]) == _draws:
			feet = _held_feet[i][1] # in a strongman's hands: where they were just drawn
		body = Rect2(feet.x - 85.0 * px, feet.y - 170.0 * px, 170.0 * px, 170.0 * px)
	var tick := float(state.frame)
	var k := _ppm / 50.0
	if f.stuck_frames > 0 and f.stuck_weapon > 0 and f.stuck_weapon < WeaponTable.COUNT:
		_draw_stuck(f, i, body, tick, k)
	if f.slow_frames > 0 and not painted: # the painted fighter is tinted instead
		draw_rect(body, SLOWED)
	if f.mark_frames > 0:
		for n in 5:
			var at := body.position + body.size * Vector2(fmod(0.17 + n * 0.37, 1.0), fmod(0.23 + n * 0.29, 1.0))
			DiscArt.fill(self, at, (6.0 + 3.0 * (n % 3)) * k, Color(MARK_COLOURS[(n + i) % MARK_COLOURS.size()], 0.8))
	if f.dot_frames > 0 and f.dot_weapon == WeaponTable.FLAMETHROWER:
		_draw_whole_burn(body, tick, k) # the Flamethrower sets the whole body alight (owner pass v2)
	elif f.dot_frames > 0:
		var burn: bool = WeaponTable.ROWS[f.dot_weapon][WeaponTable.C_EFFECT] == WeaponTable.EFFECT_BURN
		var loop := int(tick + i * 3) / 2 % 4
		# fx strips: a small burn, the body's flame ring at about half size and faded (the
		# Flamethrower's is the whole thing); poison, bubbles rising off a shoulder.
		if burn and _fx_sprite("flame-loop", loop, Vector2(body.get_center().x, body.end.y), _fx_on_body("flame-loop", body) * 0.55, 1.0, 0.0, 0.85):
			pass
		elif not burn and _fx_sprite("poison-bubbles", loop, Vector2(body.get_center().x + body.size.x * 0.15, body.position.y + body.size.y * 0.55), _fx_on_body("poison-bubbles", body)):
			pass
		else:
			_draw_dot_shapes(body, burn, tick, k)
	if f.stun_weapon == 0:
		return
	_draw_stun_status(f, i, body, painted, tick, k)


## A damage over time as plain shapes (no fx strip): small flames, or bubbles, rising.
func _draw_dot_shapes(body: Rect2, burn: bool, tick: float, k: float) -> void:
	for n in 3:
		var t := fmod(tick / (24.0 if burn else 40.0) + n / 3.0, 1.0)
		var x := body.position.x + body.size.x * (0.2 + 0.3 * n)
		var y := body.end.y - body.size.y * t
		if burn:
			var h := (10.0 + 4.0 * sin(tick * 0.7 + n)) * k * (1.0 - t)
			if h < 0.5:
				continue # a flame too small to see: its three points would nearly meet, and triangulation fails
			draw_colored_polygon(PackedVector2Array([Vector2(x - h * 0.45, y), Vector2(x, y - h * 1.6), Vector2(x + h * 0.45, y)]), Color(FLAME, 0.9 * (1.0 - t)))
		else:
			DiscArt.fill(self, Vector2(x, y), (4.0 + 3.0 * t) * k, Color(POISON, 0.8 * (1.0 - t)))
			draw_circle(Vector2(x, y), (4.0 + 3.0 * t) * k, Color(1, 1, 1, 0.5 * (1.0 - t)), false, 1.5 * k)


## A held fighter's status, by the weapon holding them: an ice block (a freeze), sparks (a shock), a
## spin (a slip), a trap's jaws (a root by a trap), a chakram's clamp or a net (any other root).
func _draw_stun_status(f: Fighter, i: int, body: Rect2, painted: bool, tick: float, k: float) -> void:
	if WeaponTable.ROWS[f.stun_weapon][WeaponTable.C_MASH] > 0 and f.root_frames == 0 and f.hitstun_frames > 10:
		# A hold that mashing shortens (owner pass v2): two chevrons over the head, pumping, to say "tap!".
		var pump := (state.frame / 6) % 2
		var over := Vector2(body.get_center().x, body.position.y - (10.0 + 4.0 * pump) * k)
		for n in 2:
			var y := over.y - n * 9.0 * k
			_tri[0] = Vector2(over.x - 9.0 * k, y + 6.0 * k) # the reused three points: no array a frame
			_tri[1] = Vector2(over.x, y)
			_tri[2] = Vector2(over.x + 9.0 * k, y + 6.0 * k)
			draw_polyline(_tri, Color(1, 1, 1, 0.95 if n == pump else 0.45), 3.0 * k)
	match WeaponTable.ROWS[f.stun_weapon][WeaponTable.C_EFFECT]:
		WeaponTable.EFFECT_CHILL:
			# The ice melts as the hold runs out (owner pass v2: 2 s, less by mashing): the block
			# sinks from the top, its edge goes soft and drips fall from it.
			var melt := clampf(float(f.hitstun_frames) / Weapons.FREEZE_FRAMES, 0.0, 1.0)
			if _draw_ice_art(body, melt, tick):
				return
			var block := body.grow(6.0 * k)
			var top := block.size.y * (1.0 - (0.35 + 0.65 * melt))
			block = Rect2(block.position.x, block.position.y + top, block.size.x, block.size.y - top)
			draw_rect(block, Color(ICE, ICE.a * (0.6 + 0.4 * melt)))
			_draw_edge(block, Color(1, 1, 1, 0.5 + 0.35 * melt), 3.0 * k)
			draw_line(block.position + Vector2(block.size.x * 0.2, block.size.y * 0.15), block.position + Vector2(block.size.x * 0.45, block.size.y * 0.05), Color.WHITE, 2.0 * k)
			for n in 3:
				var t := fmod(tick / 18.0 + n / 3.0, 1.0)
				DiscArt.fill(self, Vector2(block.position.x + block.size.x * (0.2 + 0.3 * n), block.end.y + t * 14.0 * k), 2.5 * k, Color(ICE.lightened(0.4), 0.9 * (1.0 - t)))
		WeaponTable.EFFECT_STUN when f.stun_weapon == WeaponTable.SNOWBALLS:
			_draw_snowflakes(body, tick, k)
		WeaponTable.EFFECT_STUN:
			for n in 4:
				var a := tick * 0.5 + n * TAU / 4.0
				var from := body.get_center() + Vector2.from_angle(a) * body.size.x * 0.7
				var mid := from + Vector2.from_angle(a + 1.2) * 8.0 * k
				draw_polyline(PackedVector2Array([from, mid, mid + Vector2.from_angle(a - 0.4) * 10.0 * k]), SPARK, 2.5 * k)
		WeaponTable.EFFECT_SLIP:
			draw_arc(Vector2(body.get_center().x, body.position.y), body.size.x * 0.6, tick * 0.4, tick * 0.4 + PI * 1.4, 16, Color.WHITE, 3.0 * k)
		WeaponTable.EFFECT_FLATTEN:
			pass # the painter flattens the body itself (FighterPainter.is_flat), with stars and X eyes
		WeaponTable.EFFECT_BUCKET:
			pass # dazed under the bucket: the stars going round (_draw_emotes) and the bucket itself
		_ when f.stun_weapon == WeaponTable.CHAKRAM:
			_draw_chakram_ring(body, tick, k, painted)
		_ when WeaponTable.ROWS[f.stun_weapon][WeaponTable.C_FLIGHT] == Weapons.SHOT_MINE:
			# Rooted by a trap (the Mouse Trap): its jaws shut on the fighter's feet.
			var bite := 0.85 + 0.15 * sin(tick * 0.6) # the jaws strain shut
			# fx strip: the snapped bar over the shoes, pulsing a little as it bites.
			if _fx_sprite("mouse-trap-feet", 0, Vector2(body.get_center().x, body.end.y), _fx_on_body("mouse-trap-feet", body), 1.0, 0.0, 1.0, Vector2(1.0, 0.94 + 0.06 * bite)):
				return
			var feet := Vector2(body.get_center().x, body.end.y - 10.0 * k)
			var half := body.size.x * 0.4
			for side: float in [-1.0, 1.0]:
				var jaw := PackedVector2Array([Vector2(feet.x - half, feet.y)])
				for n in 9:
					var x := feet.x - half + 2.0 * half * (n + 0.5) / 9.0
					jaw.append(Vector2(x, feet.y - side * (6.0 + (10.0 if n % 2 == 0 else 2.0)) * k * bite))
				jaw.append(Vector2(feet.x + half, feet.y))
				draw_polyline(jaw, OUTLINE, 6.0 * k)
				draw_polyline(jaw, TRAP_JAW, 3.0 * k)
			draw_line(Vector2(feet.x - half - 4.0 * k, feet.y), Vector2(feet.x + half + 4.0 * k, feet.y), OUTLINE, 5.0 * k)
			for end: float in [-1.0, 1.0]:
				DiscArt.fill(self, Vector2(feet.x + end * half, feet.y), 5.0 * k, TRAP_JAW.darkened(0.35))
				draw_circle(Vector2(feet.x + end * half, feet.y), 5.0 * k, OUTLINE, false, 2.0 * k)
		_:
			var net := Rect2(body.position.x - 4.0 * k, body.position.y + body.size.y * 0.45, body.size.x + 8.0 * k, body.size.y * 0.55 + 4.0 * k)
			for n in 5:
				var x := net.position.x + net.size.x * n / 4.0
				draw_line(Vector2(x, net.position.y), Vector2(net.position.x + net.size.x * (4 - n) / 4.0, net.end.y), NET, 2.0 * k)
			for n in 4:
				var y := net.position.y + net.size.y * n / 3.0
				draw_line(Vector2(net.position.x, y), Vector2(net.end.x, y), NET, 2.0 * k)


## Frozen (fx strips): the ice block over the body, solid, thawing, then slush as `melt` (the hold
## left, 1 to 0) runs out, and drops falling from its lower edge, one at a time on each side. False
## when the strips are missing.
func _draw_ice_art(body: Rect2, melt: float, tick: float) -> bool:
	var state_frame := 0 if melt > 0.66 else (1 if melt > 0.33 else 2)
	var feet := Vector2(body.get_center().x, body.end.y)
	if not _fx_sprite("ice-block", state_frame, feet, _fx_on_body("ice-block", body)):
		return false
	var drip := _fx_on_body("ice-drip", body)
	for n in 2:
		var t := fmod(tick / 24.0 + n * 0.5, 1.0)
		var edge := feet + Vector2((n * 2 - 1) * body.size.x * 0.36, -body.size.y * 0.08 + t * body.size.y * 0.12)
		_fx_sprite("ice-drip", mini(3, int(t * 4.0)), edge, drip, 1.0, 0.0, 1.0 - t * 0.5)
	return true


## Stuck (owner pass v2, batch 4), by the row that stuck them: the Badminton shuttle stuck in the
## top of the head, wobbling (hands tied); glue, pale blobs on the body and a sagging strand to the
## one they are glued to (drawn once a pair); riding a bowling ball, "WHEE!" and swirls.
func _draw_stuck(f: Fighter, i: int, body: Rect2, tick: float, k: float) -> void:
	var row := WeaponTable.ROWS[f.stuck_weapon]
	if row[WeaponTable.C_EFFECT] == WeaponTable.EFFECT_TIE:
		_draw_shuttle(f, i, tick, k)
	elif row[WeaponTable.C_EFFECT] == WeaponTable.EFFECT_GLUE:
		var splat := _fx_on_body("glue-splat", body)
		for n in 3:
			var at := body.position + body.size * Vector2(0.25 + 0.25 * n, 0.35 + 0.2 * ((n + i) % 2))
			var pulse := 1.0 + 0.08 * sin(tick * 0.2 + n)
			# fx strip: its three blobs, a round splash, a hanging blob and a double drip.
			if _fx_sprite("glue-splat", n, at, splat * (0.8 + 0.1 * n) * pulse, 1.0 if (n + i) % 2 == 0 else -1.0):
				continue
			var size := (11.0 + 3.0 * n) * k * pulse
			DiscArt.fill(self, at, size, GLUE_GOO)
			draw_circle(at, size, GLUE_EDGE, false, 1.5 * k)
			draw_line(at, at + Vector2(0, size * 1.6), GLUE_GOO, 2.5 * k) # a drip
		if f.stuck_to > 0 and f.stuck_to <= state.fighters.size():
			var j := f.stuck_to - 1
			var g := state.fighters[j]
			if g.is_active() and (g.stuck_to != i + 1 or i < j):
				_draw_strand(body.get_center(), _screen_point(g.pos_x, g.pos_y + rules.tuning.height / 2), tick, k)
	elif row[WeaponTable.C_RIDE] > 0:
		var top := Vector2(body.get_center().x, body.position.y - 8.0 * k)
		for n in 2:
			var a := tick * 0.45 + n * PI
			draw_arc(top, body.size.x * 0.45, a, a + 1.6, 8, Color(1, 1, 1, 0.8), 2.5 * k)
		if (state.frame / 20) % 3 != 2:
			# The comic stamp (fx strip), as wide as the words were (or wider), else the words.
			var font := ThemeDB.fallback_font
			var font_size := maxi(14, int(_ppm * 0.4))
			var wide := maxf(_fx_px("word-whee") * STAMP_SCALE * 0.75, STAMP_MIN_PX * 0.75)
			if not _fx_sprite("word-whee", 0, Vector2(top.x, top.y - 14.0 * k - wide * 0.3), wide):
				_text(font, "WHEE!", top.x, top.y - 14.0 * k, font_size, Color.WHITE)


## How far above the head's centre the shuttle's cork sits, in art px (the crown, not clear of it).
const SHUTTLE_SINK_ART_PX := 30.0

## The Badminton shuttle stuck cork-first in the top of fighter i's head, its feathers wobbling.
func _draw_shuttle(f: Fighter, i: int, tick: float, k: float) -> void:
	var painter := _painter(i)
	var base := _screen_point(f.pos_x, f.pos_y + Fx.ratio(19, 10))
	if painter != null and painter.head_valid:
		# The strip's anchor is the cork's bottom: sink it into the crown (and through a hat brim).
		base = painter.head_position + Vector2(0.0, -SHUTTLE_SINK_ART_PX * _ppm / ART_PX_PER_M)
	var wobble := 0.15 * sin(tick * 0.35)
	# fx strip: the shuttle cork-down on the crown, its feathers wobbling round the cork.
	if _fx_sprite("shuttle-on-head", 0, base, _fx_px("shuttle-on-head"), float(f.facing), wobble):
		return
	var up := Vector2.from_angle(-PI / 2 + wobble)
	var side := Vector2(-up.y, up.x)
	var top := base + up * 0.6 * _ppm
	for pass_n in 2: # the outline, then the feathers
		var colour := OUTLINE if pass_n == 0 else SHUTTLE
		var width := (4.5 if pass_n == 0 else 2.5) * k
		for n in 5:
			var t := n / 4.0 - 0.5
			draw_line(base + side * t * 0.14 * _ppm, top + side * t * 0.56 * _ppm, colour, width)
		draw_line(top - side * 0.28 * _ppm, top + side * 0.28 * _ppm, colour, width)
	var band := base.lerp(top, 0.35)
	draw_line(band - side * 0.13 * _ppm, band + side * 0.13 * _ppm, SHUTTLE_BAND, 3.5 * k)
	DiscArt.fill(self, base, 0.11 * _ppm, SHUTTLE_CORK)
	draw_circle(base, 0.11 * _ppm, OUTLINE, false, 1.5 * k)


## A sagging strand of glue from a to b, swaying; its points reuse one array (no allocation a frame).
func _draw_strand(a: Vector2, b: Vector2, tick: float, k: float) -> void:
	if _strand.size() != STRAND_POINTS:
		_strand.resize(STRAND_POINTS)
	var sag := minf(absf(b.x - a.x) * 0.25, _ppm * 0.6) * (1.0 + 0.12 * sin(tick * 0.25))
	for n in STRAND_POINTS:
		var t := float(n) / (STRAND_POINTS - 1)
		_strand[n] = a.lerp(b, t) + Vector2(0, sag * 4.0 * t * (1.0 - t))
	draw_polyline(_strand, GLUE_EDGE, 9.0 * k)
	draw_polyline(_strand, GLUE_GOO, 5.5 * k)


const BUCKET_CROWN := -62.0 # art px from the head's middle up to where the bucket sits (fx strip)
const STAMP_SCALE := 0.8 # a comic stamp (fx strip) is drawn at this much of its own size,
const STAMP_MIN_PX := 130.0 # and never narrower, so its words read on the whole-level view


## A bucket over fighter i's head (the Balti): its sprite upside down, wobbling on twos, and two
## question marks bobbing over it.
func _draw_bucket(f: Fighter, i: int) -> void:
	var painter := _painter(i)
	var head := _screen_point(f.pos_x, f.pos_y + Fx.ratio(17, 10))
	var px := _ppm / ART_PX_PER_M
	if painter != null and painter.head_valid:
		head = painter.head_position + Vector2(0.0, -40.0 * px) # down over the eyes
	var wobble := 0.1 * (1.0 if (state.frame / 2) % 2 == 0 else -1.0) # 6 degrees, on twos
	var tex := ArtLibrary.weapon_texture(_art_of(WeaponTable.BALTI))
	var w := 1.5 * _ppm
	if painter != null and painter.head_valid and FxSprites.has("bucket-on-head"):
		# fx strip: the balti upside down, pinned inside at the crown, the eyes peering out.
		_fx_sprite("bucket-on-head", 0, painter.head_position + Vector2(0.0, BUCKET_CROWN * px), _fx_px("bucket-on-head"), 1.0, wobble)
	elif tex == null:
		draw_rect(Rect2(head - Vector2(w, w) * 0.4, Vector2(w, w) * 0.8), Color("8fa3b8"))
	else:
		draw_set_transform(head, PI + wobble, Vector2(w, w) / tex.get_width())
		draw_texture(tex, -Vector2(tex.get_size()) * 0.5)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	var font := ThemeDB.fallback_font
	var size := maxi(18, int(_ppm * 0.7 / 4.0) * 4)
	for n in 2:
		var bob := sin(state.frame * 0.15 + n * 2.0) * 6.0 * px
		_text(font, "?", head.x + (n * 2 - 1) * w * 0.5, head.y - w * 0.55 + bob - n * 8.0 * px, size + n * 4, Color.WHITE)


## Where a line from fighter i along its blast's box stops: the screen x of the nearest other
## fighter in the box who isn't on its team (the one a `first` blast hits), or far_x with nobody.
func _first_on_the_line(i: int, box: FxRect, far_x: float) -> float:
	var me := state.fighters[i]
	var best := -1
	var best_dist := 0
	for j in state.fighters.size():
		var other := state.fighters[j]
		if Simulation.allies(rules, i, j) or not other.is_active():
			continue
		if not box.overlaps(Simulation.hurtbox(other, rules.tuning)):
			continue
		var dist := absi(other.pos_x - me.pos_x)
		if best < 0 or dist < best_dist:
			best = j
			best_dist = dist
	return _screen_point(state.fighters[best].pos_x, 0).x if best >= 0 else far_x


## Sim position (Fx, y up) to screen pixels (y down). Floats from here on are for drawing only.
func _screen_point(x: int, y: int) -> Vector2:
	return Vector2(_origin.x + Fx.to_float(x) * _ppm, _origin.y - Fx.to_float(y) * _ppm)


func _screen_rect(r: FxRect) -> Rect2:
	var top_left := _screen_point(r.min_x, r.max_y)
	var bottom_right := _screen_point(r.max_x, r.min_y)
	return Rect2(top_left, bottom_right - top_left)


## The room's HUD (rooms v1, 3.1): one strip along the top, the same for every room, free-for-all
## or teams. The clock plate sits at the strip's centre; in teams each team's group (its total
## plate, then a chip per member) in team order, the first half of the groups left of the clock; in a
## free-for-all a chip per fighter in fighter order, the first half left of the clock. Your chip is
## wider and carries your Josh, KOs and weapon. The result is the result panel's (ResultScreen).
const RING_COLOR := Color("b55cff")
const RING_WARN_FRAMES := 300 # the edges pulse and a countdown shows for the last 5 s before it closes
const RING_NEWS_FRAMES := 150 # "The ring is closing!" stays up this long
const RING_OUTSIDE := "Get inside the ring!"
const RING_GONE := "No ring left: last one in wins!"


## What the ring's banner says on this frame, for the fighter `you` (-1: watching): "" for nothing.
## Static, so tests can check it.
static func ring_banner(match_state: GameState, match_rules: MatchRules, you: int) -> String:
	if match_rules.ring_close_frames <= 0 or match_state.match_over:
		return ""
	var frame := match_state.frame
	if you >= 0 and you < match_state.fighters.size():
		var me := match_state.fighters[you]
		var half := Simulation.ring_half(match_rules, frame)
		if me.is_active() and half <= 0:
			return RING_GONE # closed to nothing: there is no inside to send you to
		if me.is_active() and absi(me.pos_x) > half:
			return RING_OUTSIDE
	var to_close := match_rules.ring_hold_frames - frame
	if to_close > 0 and to_close <= RING_WARN_FRAMES:
		return "The ring closes in %d" % ceili(to_close / 60.0)
	if to_close <= 0 and to_close > -RING_NEWS_FRAMES:
		return "The ring is closing!"
	return ""


## The ring (battle royale v1): the level outside it is tinted and a bright edge marks each side;
## the edges pulse in the last seconds before it starts to close. Then its banner.
func _draw_ring(font: Font, size: Vector2) -> void:
	if rules.ring_close_frames <= 0:
		return
	var frame := state.frame
	var half := Simulation.ring_half(rules, frame)
	var left := _screen_point(-half, 0).x
	var right := _screen_point(half, 0).x
	var to_close := rules.ring_hold_frames - frame
	var pulse := 0.5 + 0.5 * sin(frame * 0.3) if to_close > 0 and to_close <= RING_WARN_FRAMES else 1.0
	var tint := Color(RING_COLOR, 0.3)
	if left > 0.0:
		draw_rect(Rect2(0.0, 0.0, left, size.y), tint)
	if right < size.x:
		draw_rect(Rect2(right, 0.0, size.x - right, size.y), tint)
	var edge := Color(RING_COLOR.lightened(0.3), 0.35 + 0.6 * pulse)
	draw_line(Vector2(left, 0.0), Vector2(left, size.y), edge, 6.0)
	draw_line(Vector2(right, 0.0), Vector2(right, size.y), edge, 6.0)
	var banner := ring_banner(state, rules, you_index)
	if banner != "":
		var outside := banner == RING_OUTSIDE or banner == RING_GONE
		var flash := 0.65 + 0.35 * absf(sin(frame * 0.2)) if outside else 1.0
		_text(font, banner, size.x / 2.0, _ring_banner_y(font, size), 50 if touch_text else 44, Color(DANGER if outside else Color.WHITE, flash))


# ---- the announcer (battle royale v1, section 4) ----

## The line for how many are still in: "" for most numbers, once the match is over, and for two left
## on one team (the match is theirs).
static func last_few_line(match_state: GameState, match_rules: MatchRules) -> String:
	if match_state == null or not Standings.is_royale(match_rules) or match_state.match_over:
		return ""
	var left: Array[int] = []
	for i in match_state.fighters.size():
		if match_state.fighters[i].action != Fighter.Action.ELIMINATED:
			left.append(i)
	match left.size():
		5: return "5 LEFT"
		3: return "FINAL 3"
		2: return "" if Simulation.allies(match_rules, left[0], left[1]) else "FINAL DUEL"
	return ""


## Watches the number still in, and gives each line once, as the number drops to it. The banner and
## the sound (SoundDirector) each keep one and are shown the same frames, so they agree.
class LastFew:
	## A frame up to this far back is a guess taken back (rollback), not a new match.
	const REWIND := 30
	var _frame := -1
	var _count := 0
	var _fewest := 0 # the fewest seen in: a knock-out taken back and done again says nothing new

	## The line to announce on this frame, or "". The first frame seen of a match only counts: a
	## watcher who joins late isn't told what happened before. (A room stands at frame 0, with
	## everyone in, until its first STATE arrives, so what follows frame 0 counts as first too.) When
	## several go out at once, or frames are skipped, only the number now left is said.
	func step(match_state: GameState, match_rules: MatchRules) -> String:
		if match_state == null or not Standings.is_royale(match_rules):
			_frame = -1
			return ""
		if match_state.frame == _frame:
			return ""
		var n := match_state.fighters.size()
		var fresh := _frame <= 0 or n != _count or match_state.frame < _frame - REWIND
		_frame = match_state.frame
		_count = n
		var left := Standings.still_in(match_state)
		if fresh or left >= _fewest:
			_fewest = left if fresh else _fewest
			return ""
		_fewest = left
		return ArenaView.last_few_line(match_state, match_rules)


const LAST_FEW_FRAMES := 110 # how long a line stays up
const LAST_FEW_HEIGHT := 78.0
var _last_few := LastFew.new()
var _last_few_line := ""
var _last_few_at := 0


## Where the line's band goes: at the top, over the sky, under whatever is already said there: the
## ring's banner (its baseline, or 0 for none) and the status lines (their plate's foot, or 0).
## Static, for tests.
static func last_few_top(bar_bottom: float, ring_y: float, status_end: float) -> float:
	var top := bar_bottom + 16.0
	if ring_y > 0.0:
		top = maxf(top, ring_y + 20.0)
	if status_end > 0.0:
		top = maxf(top, status_end + 12.0)
	return top


## The foot of the status lines' plate, or 0 with nothing to say.
func _status_end(font: Font, size: Vector2) -> float:
	return status_plate(font, size).end.y if status_big != "" or not status_small.is_empty() else 0.0


## The ring banner's baseline: under the HUD strip, or under the status plate while that has its big
## line ("YOU'RE OUT"), which reaches up to the same place.
func _ring_banner_y(font: Font, size: Vector2) -> float:
	var y := _bar_bottom + 74.0
	return maxf(y, _status_end(font, size) + 56.0) if status_big != "" else y


## "5 LEFT", "FINAL 3", "FINAL DUEL": a short slanted band, gold for the duel. It slams in, holds,
## and fades; lighter while a fighter is behind it.
func _draw_last_few(font: Font, size: Vector2) -> void:
	var said := _last_few.step(state, rules)
	if said != "":
		_last_few_line = said
		_last_few_at = state.frame
	if _last_few_line == "":
		return
	var since := state.frame - _last_few_at
	if state.match_over or since >= LAST_FEW_FRAMES or since < -LastFew.REWIND:
		_last_few_line = ""
		return
	since = maxi(0, since)
	var fade := ease_in(since / 5.0) * (1.0 - clampf((since - (LAST_FEW_FRAMES - 20)) / 20.0, 0.0, 1.0))
	var ring_y := _ring_banner_y(font, size) if ring_banner(state, rules, you_index) != "" else 0.0
	var top := last_few_top(_bar_bottom, ring_y, _status_end(font, size))
	var font_size := 60 if touch_text else 54
	var width := font.get_string_size(_last_few_line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 150.0
	var band := Rect2((size.x - width) / 2.0, top, width, LAST_FEW_HEIGHT)
	var fill := 0.8
	for r: Rect2 in _fighter_rects():
		if band.intersects(r):
			fill = 0.3
			break
	var duel := _last_few_line == "FINAL DUEL"
	var edge := GOLD if duel else UiTheme.ACCENT
	var lean := LAST_FEW_HEIGHT * 0.35
	var dark := Color(UiTheme.PANEL, fill * fade)
	_grad_quad(band.position + Vector2(lean, 0.0), Vector2(band.end.x + lean, top), band.end - Vector2(lean, 0.0), Vector2(band.position.x - lean, band.end.y), dark, dark, dark, dark)
	draw_line(band.position + Vector2(lean, 0.0), Vector2(band.end.x + lean, top), Color(edge, fade), 4.0, true)
	draw_line(Vector2(band.position.x - lean, band.end.y), band.end - Vector2(lean, 0.0), Color(edge, fade), 4.0, true)
	var slam := 1.6 - 0.6 * ease_in(since / 8.0)
	draw_set_transform(Vector2(size.x / 2.0, top + LAST_FEW_HEIGHT / 2.0), 0.0, Vector2(slam, slam))
	_text(font, _last_few_line, 0.0, font_size * 0.36, font_size, Color(GOLD if duel else Color.WHITE, fade))
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_room_hud(font: Font, size: Vector2) -> void:
	var n := state.fighters.size()
	var teams := PackedInt32Array()
	var kos := PackedInt32Array()
	var royale := Standings.is_royale(rules)
	for i in n:
		teams.append(rules.team_of(i) if rules.has_teams() else 0)
		# A strip too narrow for everyone keeps those still in a battle royale before those out of it.
		var still := royale and state.fighters[i].action != Fighter.Action.ELIMINATED
		kos.append(state.fighters[i].kos + (STILL_IN_FIRST if still else 0))
	var strip_key := [size.x, hud_right_inset, teams, you_index, kos]
	if strip_key != _strip_key:
		_strip_key = strip_key
		_strip_layout = hud_strip(size.x, hud_right_inset, teams, you_index, kos)
	var layout := _strip_layout

	var secs := ceili(time_left_frames / 60.0)
	var clock := "%d:%02d" % [secs / 60, secs % 60]
	if royale:
		secs = 99 # no clock in a battle royale: the plate counts who is still in
		clock = "%d left" % Standings.still_in(state)
	# A dark plate behind the clock, so it reads on any sky; it throbs in the last ten seconds.
	var throb := 1.0 + (0.08 * absf(sin(time_left_frames * 0.105)) if secs <= 10 and not state.match_over else 0.0)
	var plate: Rect2 = layout["clock"]
	plate = plate.grow_individual(plate.size.x * (throb - 1.0) / 2.0, 0.0, plate.size.x * (throb - 1.0) / 2.0, 0.0)
	var clock_x := plate.get_center().x
	draw_set_transform(Vector2(0.0, strip_drop(state.frame, 0.0)))
	_draw_box(_box_style(-1), plate)
	_text(font, clock, plate.get_center().x, plate.position.y + (45.0 if royale else 49.0), 36 if royale else int(50 * throb), Color.WHITE if secs > 30 else DANGER, false)

	var leader := Standings.leading_team(state, rules)
	for item: Dictionary in layout["items"]:
		var r: Rect2 = item["rect"]
		# At the match's start each one drops in, outwards from the clock (polish 1).
		draw_set_transform(Vector2(0.0, strip_drop(state.frame, absf(r.get_center().x - clock_x))))
		match str(item["kind"]):
			"chip":
				if _chip_layer != null:
					_show_chip(r, int(item["i"]), strip_drop(state.frame, absf(r.get_center().x - clock_x)))
				else:
					_draw_strip_chip(font, r, int(item["i"]))
			"plate":
				_draw_team_plate(font, r, int(item["team"]), int(item["team"]) == leader)
			"more":
				_draw_box(_box_style(-1), r)
				_text(font, "+%d" % int(item["count"]), r.get_center().x, r.position.y + 38.0, 26, Color.WHITE, false)
	draw_set_transform(Vector2.ZERO)


# ---- the HUD strip's chips, each on a node of its own: drawn again only when what it shows changes
# (about a third of them on a frame of a crowded fight), moved while the strip drops in. ----

var _chip_layer: Node2D # made with the other layers; null outside the tree (they are drawn directly)
var _chip_nodes: Array[Node2D] = []
var _chip_keys: Array = [] # by node: what it last drew (chip_key), and where
var _chips_shown := 0


## Fighter i's chip over r, dropped in by `drop`, on the next node.
func _show_chip(r: Rect2, i: int, drop: float) -> void:
	var n := _chips_shown
	_chips_shown += 1
	if n >= _chip_nodes.size():
		var made := Node2D.new()
		_chip_layer.add_child(made)
		made.draw.connect(_paint_chip.bind(n))
		_chip_nodes.append(made)
		_chip_keys.append([])
	var node := _chip_nodes[n]
	if node.position.y != drop:
		node.position.y = drop
	if not node.visible:
		node.visible = true
	var key := chip_key(r, i)
	if key != _chip_keys[n]:
		_chip_keys[n] = key
		node.queue_redraw()


## Hides the chip nodes from the n-th on.
func _hide_chips(n: int) -> void:
	for k in range(n, _chip_nodes.size()):
		if _chip_nodes[k].visible:
			_chip_nodes[k].visible = false


## Everything _draw_strip_chip's picture of fighter i over r depends on. Whatever it comes to read
## must be added here, or a chip keeps showing the old thing (tests/test_draw_caches.gd).
func chip_key(r: Rect2, i: int) -> Array:
	var f := state.fighters[i]
	var mine := i == you_index
	# The flashes: how far into each (or -1). The low-health pulse: the draw count while it shows.
	var hit := _draws - int(_hud_hit.get(i, -1000))
	var lost := _draws - int(_stock_lost.get(i, -1000))
	var ko := _draws - int(_ko_scored.get(i, -1000))
	var pulsing := rules.health > 0 and f.action != Fighter.Action.ELIMINATED and health_left(f) * 4 <= rules.health and health_left(f) > 0
	return [r, i, mine, _color_of(i), _head_texture(i), f.is_active(), f.action == Fighter.Action.ELIMINATED, f.josh, rules.health,
		_hp_lag.get(i, f.josh), f.kos, f.stocks, Standings.is_royale(rules), i < tags.size() and tags[i] == "CPU",
		hit if hit < 6 and flash_enabled else -1, lost if lost < 20 else -1, ko if ko < 24 else -1, _draws if pulsing else -1,
		f.weapon if mine else 0, f.weapon_supply if mine else 0, mine and auto_on,
		ArtLibrary.weapon_texture(f.weapon) if mine and f.weapon != Weapons.NONE else null]


func _paint_chip(n: int) -> void:
	var key: Array = _chip_keys[n]
	if state == null or key.is_empty() or int(key[1]) >= state.fighters.size():
		return
	var from := Time.get_ticks_usec()
	_ci = _chip_nodes[n]
	_draw_strip_chip(ThemeDB.fallback_font, key[0], int(key[1]))
	_ci = self
	_add_time("hud", Time.get_ticks_usec() - from)


## How far above its place (px, 0 or less) a HUD strip item `away` px from the clock is drawn on
## match frame `frame`: each drops in over EASE_FRAMES, STRIP_STAGGER frames after the one 70 px
## nearer the clock, so the strip fills outwards in about 0.4 s.
static func strip_drop(frame: int, away: float) -> float:
	var delay := floorf(away / 70.0) * STRIP_STAGGER
	var e := ease_in((frame - delay) / EASE_FRAMES)
	return -(1.0 - e) * (CHIP_H + BAR_MARGIN + 12.0)


## Where everything in the room HUD strip goes, for a screen `width` wide with `right_inset` kept
## clear at the right (Chat and the menu), fighters on `teams` (all 0: a free-for-all), `you` (-1:
## watching) and their KOs. Returns {"clock": Rect2, "items": [{"kind": "chip", "i", "rect"} |
## {"kind": "plate", "team", "rect"} | {"kind": "more", "count", "rect"}], "chip_w": float,
## "collapsed": bool}. When the chips don't fit at CHIP_MIN: in teams, the other teams shrink to
## their total plates and only yours keeps its chips; in a free-for-all, you and the most KOs that
## fit, then a "+n" chip. Static, so tests can check it fits every screen.
static var _dot_tex: ImageTexture
# The strip's layout, worked out again only when what it depends on changes.
var _strip_key: Array = []
var _strip_layout := {}


## A small white disc with a one-pixel soft edge, for dots drawn many times a frame.
static func dot_texture() -> Texture2D:
	if _dot_tex == null:
		var n := 16
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length()
				img.set_pixel(x, y, Color(1, 1, 1, clampf(n * 0.5 - 0.5 - d, 0.0, 1.0)))
		_dot_tex = ImageTexture.create_from_image(img)
	return _dot_tex


static func hud_strip(width: float, right_inset: float, teams: PackedInt32Array, you: int, kos: PackedInt32Array) -> Dictionary:
	var n := teams.size()
	var x0 := BAR_MARGIN
	var x1 := width - right_inset
	var y := BAR_MARGIN + 2.0
	var avail := x1 - x0 - CLOCK_SIZE.x - 2.0 * GROUP_GAP
	var team_mode := false
	for t in teams:
		team_mode = team_mode or t > 0
	# The groups: one per team in team order (a fighter with no team, which a room never has, is
	# a group of its own without a plate), or one group of everyone.
	var groups: Array = []
	if team_mode:
		var ids: Array[int] = []
		for t in teams:
			if not ids.has(t):
				ids.append(t)
		ids.sort()
		for t in ids:
			var members: Array[int] = []
			for i in n:
				if teams[i] == t:
					members.append(i)
			groups.append({"team": t, "members": members, "chips": true})
	else:
		var everyone: Array[int] = []
		for i in n:
			everyone.append(i)
		groups.append({"team": 0, "members": everyone, "chips": true})
	var more := 0
	var widths := _strip_widths(groups, you, avail, 0)
	var collapsed := widths.x < CHIP_MIN
	if collapsed:
		if team_mode:
			for g: Dictionary in groups:
				g["chips"] = (g["members"] as Array).has(you)
		else:
			# You first, then the most KOs (the lower index on a tie), as many as fit with "+n".
			var order: Array[int] = []
			for i in n:
				order.append(i)
			order.sort_custom(func(a: int, b: int) -> bool:
				if (a == you) != (b == you):
					return a == you
				return kos[a] > kos[b] or (kos[a] == kos[b] and a < b))
			var keep := n
			while keep > 1:
				keep -= 1
				var picked: Array[int] = []
				for k in keep:
					picked.append(order[k])
				picked.sort()
				groups[0]["members"] = picked
				if _strip_widths(groups, you, avail, n - keep).x >= CHIP_MIN:
					break
			more = n - (groups[0]["members"] as Array).size()
		widths = _strip_widths(groups, you, avail, more)
	var chip_w := clampf(widths.x, CHIP_MIN, CHIP_MAX)
	var you_w := minf(widths.y, maxf(YOU_MIN, chip_w * 1.5)) if widths.y > 0.0 else chip_w

	# Lay out each side as a list of [kind, value, width, gap before], then place the clock at the
	# strip's centre if both sides fit beside it, else as near as they allow.
	var sides: Array = [[], []]
	if team_mode:
		var left_groups := ceili(groups.size() / 2.0)
		for g in groups.size():
			var side: Array = sides[0 if g < left_groups else 1]
			var group: Dictionary = groups[g]
			var first := true
			if int(group["team"]) > 0:
				side.append(["plate", group["team"], PLATE_W, GROUP_GAP if not side.is_empty() else 0.0])
				first = false
			if bool(group["chips"]):
				for i: int in group["members"]:
					var gap := (GROUP_GAP if not side.is_empty() else 0.0) if first else STRIP_GAP
					side.append(["chip", i, you_w if i == you else chip_w, gap])
					first = false
	else:
		var members: Array = groups[0]["members"]
		var left_count := ceili((members.size() + (1 if more > 0 else 0)) / 2.0)
		for k in members.size():
			var side: Array = sides[0 if k < left_count else 1]
			var i: int = members[k]
			side.append(["chip", i, you_w if i == you else chip_w, STRIP_GAP if not side.is_empty() else 0.0])
		if more > 0:
			var side: Array = sides[1] if (sides[0] as Array).size() >= left_count else sides[0]
			side.append(["more", more, CHIP_MIN, STRIP_GAP if not side.is_empty() else 0.0])
	var side_w := [0.0, 0.0]
	for s in 2:
		for e: Array in sides[s]:
			side_w[s] += float(e[2]) + float(e[3])
	var centre := (x0 + x1) / 2.0
	var clock_x := centre - CLOCK_SIZE.x / 2.0
	var left_start := clock_x - GROUP_GAP - float(side_w[0])
	if left_start < x0:
		clock_x += x0 - left_start
	var right_end := clock_x + CLOCK_SIZE.x + GROUP_GAP + float(side_w[1])
	if right_end > x1:
		clock_x -= right_end - x1
	var items: Array = []
	var x := clock_x - GROUP_GAP - float(side_w[0])
	for s in 2:
		if s == 1:
			x = clock_x + CLOCK_SIZE.x + GROUP_GAP
		for e: Array in sides[s]:
			x += float(e[3])
			var r := Rect2(x, y, float(e[2]), CHIP_H)
			match str(e[0]):
				"chip":
					items.append({"kind": "chip", "i": e[1], "rect": r})
				"plate":
					items.append({"kind": "plate", "team": e[1], "rect": r})
				"more":
					items.append({"kind": "more", "count": e[1], "rect": r})
			x += float(e[2])
	return {"clock": Rect2(clock_x, y, CLOCK_SIZE.x, CLOCK_SIZE.y), "items": items, "chip_w": chip_w, "collapsed": collapsed}


## [a chip's width, your chip's width (0 if yours isn't shown)] for these groups in `avail` px, with
## a "+n" chip if more > 0.
static func _strip_widths(groups: Array, you: int, avail: float, more: int) -> Vector2:
	var chips := 0
	var plates := 0
	var gaps := 0.0
	var has_you := false
	for g: Dictionary in groups:
		var items := 0
		if int(g["team"]) > 0:
			plates += 1
			items += 1
		if bool(g["chips"]):
			var members: Array = g["members"]
			chips += members.size()
			items += members.size()
			has_you = has_you or members.has(you)
		gaps += STRIP_GAP * maxi(0, items - 1)
	gaps += GROUP_GAP * maxi(0, groups.size() - 2) # two group gaps sit by the clock, counted in avail
	var free := avail - plates * PLATE_W - gaps
	if more > 0:
		free -= CHIP_MIN + STRIP_GAP
	if chips == 0:
		return Vector2(CHIP_MAX, 0.0)
	if not has_you:
		return Vector2(free / chips, 0.0)
	var w := free / (chips + 0.5)
	if w * 1.5 >= YOU_MIN or chips == 1:
		return Vector2(w, maxf(w * 1.5, minf(YOU_MIN, free)))
	return Vector2((free - YOU_MIN) / (chips - 1), YOU_MIN)


## A team's total plate: its colour band, symbol and KOs; the leader's edged in white; "+1" rising
## under it when its total goes up.
func _draw_team_plate(font: Font, r: Rect2, team: int, leading: bool) -> void:
	var c := TeamStyle.color_of(team)
	var total := Standings.team_kos(state, rules, team)
	# "+1" when the total rises (from the frame it rose, for PLUS_ONE_FRAMES), and the plate bumps.
	var last: int = _team_kos.get(team, -1)
	if last >= 0 and total > last:
		_team_rose[team] = _draws
	_team_kos[team] = total
	var since := _draws - int(_team_rose.get(team, -100000))
	var bump := plate_bump(since)
	r = r.grow_individual(r.size.x * bump / 2.0, r.size.y * bump / 2.0, r.size.x * bump / 2.0, r.size.y * bump / 2.0)
	_draw_box(_plate_style(leading), r)
	if Standings.is_royale(rules) and not _team_in(team):
		# A battle royale: a team with nobody left in is crossed out, as a fighter's chip is.
		draw_rect(Rect2(r.position.x + 3.0, r.position.y + 3.0, 10.0, r.size.y - 6.0), Color(c, 0.4))
		TeamStyle.draw_glyph(self, r.get_center() + Vector2(5.0, 0.0), 12.0, team)
		_draw_cross(r)
		return
	draw_rect(Rect2(r.position.x + 3.0, r.position.y + 3.0, 10.0, r.size.y - 6.0), c)
	# The total never runs into the symbol: past 9 the symbol gets smaller, and the number's size
	# fits what is left (34 px for one digit, about 30 for two, 24 for three).
	var text := str(total)
	var glyph_r := 12.0 if text.length() < 2 else 9.0
	var glyph_x := r.position.x + 17.0 + glyph_r
	TeamStyle.draw_glyph(self, Vector2(glyph_x, r.get_center().y), glyph_r, team)
	var font_size := int(34 * (1.0 + bump))
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var room := r.end.x - 5.0 - (glyph_x + glyph_r + 4.0)
	if w > room:
		font_size = maxi(16, int(font_size * room / w))
		w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var tx := maxf(glyph_x + glyph_r + 4.0, minf(r.position.x + 48.0, r.end.x - 5.0 - w))
	var base := r.get_center().y + font_size * 0.36
	draw_string_outline(font, Vector2(tx, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, OUTLINE)
	draw_string(font, Vector2(tx, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, c.lightened(0.2) if bump <= 0.0 else c.lightened(0.2).lerp(Color.WHITE, bump / PLATE_BUMP * 0.6))
	if since >= 0 and since < PLUS_ONE_FRAMES:
		var t := float(since) / PLUS_ONE_FRAMES
		# It pops out bigger than it settles (an ease that overshoots), then rises and fades.
		var pop := plus_one_pop(since)
		_text(font, "+1", r.get_center().x, r.end.y + 30.0 - 14.0 * t, int(30 * pop), Color(GOLD, 1.0 - t * t))


func _team_in(team: int) -> bool:
	for i in state.fighters.size():
		if rules.team_of(i) == team and state.fighters[i].action != Fighter.Action.ELIMINATED:
			return true
	return false


func _draw_cross(r: Rect2) -> void:
	var m := r.grow(-10.0)
	_ci.draw_line(m.position, m.end, Color(DANGER, 0.9), 4.0)
	_ci.draw_line(Vector2(m.end.x, m.position.y), Vector2(m.position.x, m.end.y), Color(DANGER, 0.9), 4.0)


## How far apart a chip's life pips are: 9 px, or closer when `lives` of them would run into what is
## at `end` (the chip's edge, or the KOs on a narrow one) from the first at `start`.
static func pip_gap(lives: int, start: float, end: float) -> float:
	return clampf((end - start) / maxi(1, lives - 1), 4.0, 9.0)


## How much bigger a team's plate is drawn `since` draws after its total rose: up and back over
## 12 draws (0.2 s), else 0.
static func plate_bump(since: int) -> float:
	if since < 0 or since >= 12:
		return 0.0
	return PLATE_BUMP * sin(PI * since / 12.0)


## The "+1" text's size factor `since` draws after the total rose: from 0.4 it overshoots to about
## 1.2 by the 4th draw and settles at 1 by the 8th; then 1 until it has faded.
static func plus_one_pop(since: int) -> float:
	var x := clampf(since / 8.0, 0.0, 1.0)
	const C1 := 4.0
	const C3 := C1 + 1.0
	var back := 1.0 + C3 * pow(x - 1.0, 3.0) + C1 * pow(x - 1.0, 2.0)
	return 0.4 + 0.6 * back


## Fighter i's chip: a 7 px edge in its colour, its head, its KOs, a bar along the bottom coloured
## by its Josh; dimmed while it is out, "CPU" on it once its player left. Your own is wider, edged
## in white, with your Josh %, KOs and the weapon in hand with its ammo (and AUTO while auto play is on).
func _draw_strip_chip(font: Font, r: Rect2, i: int) -> void:
	var f := state.fighters[i]
	var mine := i == you_index
	var a := 1.0 if f.is_active() else 0.4
	var c := _color_of(i)
	_draw_box(_chip_style(mine), r)
	_ci.draw_rect(Rect2(r.position.x + 3.0, r.position.y + 3.0, 7.0, r.size.y - 6.0), Color(c, a))
	# On a narrow chip the head is a little smaller and the KOs sit at the foot, beside the Josh bar,
	# so the badge never covers the face (the face is how chips are told apart).
	var narrow := not mine and r.size.x < NARROW_CHIP
	_draw_head(i, Rect2(r.position.x + 12.0, r.position.y + 3.0, HEAD_PX + 6.0, HEAD_PX - (6.0 if narrow else 0.0)), a)
	var danger := clampf(f.josh / DANGER_JOSH, 0.0, 1.0)
	var josh_color := vital_color(f)
	var ko := str(f.kos)
	var ko_size := 18 if narrow else 22
	var ko_w := font.get_string_size(ko, HORIZONTAL_ALIGNMENT_LEFT, -1, ko_size).x
	# Others' chips show their KOs once they have some: a "0" on every face was clutter at 58 px a
	# chip (polish 9); the team plates carry the totals.
	var show_ko := mine or f.kos > 0
	# The Josh bar along the bottom: its length and colour (short of the KOs on a narrow chip).
	var bar_end := r.end.x - 8.0 - ((ko_w + 8.0) if narrow and show_ko else 0.0)
	var bar := Rect2(r.position.x + 12.0, r.end.y - 9.0, bar_end - r.position.x - 12.0, 4.0)
	if f.action == Fighter.Action.ELIMINATED:
		pass # out for good: no bar (it would read as full health)
	elif rules.health > 0:
		_draw_health_bar(Rect2(bar.position.x, bar.position.y - 2.0, bar.size.x, 6.0), i, f, a)
	else:
		_ci.draw_rect(bar, Color(1, 1, 1, 0.15 * a))
		_ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * maxf(0.04, danger), bar.size.y)), Color(josh_color, a))
	# The KOs in a small dark badge: at the top-right corner of a wide chip, at the foot of a narrow
	# one, and on yours at the top right, clear of your head, Josh and weapon.
	var ko_at := Vector2(r.end.x - 7.0 - ko_w, r.position.y + 23.0)
	if narrow:
		ko_at = Vector2(r.end.x - 5.0 - ko_w, r.end.y - 3.0)
	if show_ko:
		var badge_h := 22.0 if narrow else 26.0
		_draw_box(_badge_style(), Rect2(ko_at.x - 4.0, ko_at.y - badge_h + 6.0, ko_w + 8.0, badge_h))
		_ci.draw_string(font, ko_at, ko, HORIZONTAL_ALIGNMENT_LEFT, -1, ko_size, Color(GOLD, a) if f.kos > 0 else Color(1, 1, 1, 0.85 * a))
	if mine:
		var x := r.position.x + 64.0
		var josh := vital_text(f) if f.is_active() else "OUT"
		_ci.draw_string(font, Vector2(x, r.position.y + 27.0), josh, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, josh_color if f.is_active() else DIM)
		if f.weapon != Weapons.NONE and f.is_active():
			var tex := ArtLibrary.weapon_texture(f.weapon)
			var wx := x
			if tex != null:
				var ih := 20.0
				var iw := minf(40.0, ih * tex.get_width() / maxf(1.0, tex.get_height()))
				ih = iw * tex.get_height() / maxf(1.0, tex.get_width())
				_ci.draw_texture_rect(tex, Rect2(wx, r.position.y + 47.0 - ih, iw, ih), false)
				wx += iw + 5.0
			if not _never_runs_out(f.weapon):
				_ci.draw_string(font, Vector2(wx, r.position.y + 47.0), str(f.weapon_supply), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, GOLD)
		if auto_on:
			_auto_badge(font, Vector2(r.position.x + 6.0, r.position.y - 12.0), 16)
	if i < tags.size() and tags[i] == "CPU":
		_text(font, "CPU", r.get_center().x, r.position.y + 14.0, 15, Color(1, 1, 1, 0.9))
	# The chip feels what its fighter does: white when hit, red when knocked out, gold on a KO.
	var since_hit := _draws - int(_hud_hit.get(i, -1000))
	var since_lost := _draws - int(_stock_lost.get(i, -1000))
	var since_ko := _draws - int(_ko_scored.get(i, -1000))
	if since_lost < 20:
		_ci.draw_rect(r, Color(DANGER, 0.7 * (1.0 - since_lost / 20.0)))
	elif since_hit < 6 and flash_enabled:
		_ci.draw_rect(r, Color(1, 1, 1, 0.4 * (1.0 - since_hit / 6.0)))
	if since_ko < 24:
		_draw_edge(r.grow(2.0 + 4.0 * since_ko / 24.0), Color(GOLD, 1.0 - since_ko / 24.0), 3.0)
	# A battle royale: the lives left, as pips along the chip's foot; a cross once they are out.
	if Standings.is_royale(rules):
		if f.action == Fighter.Action.ELIMINATED:
			_draw_cross(r)
		else:
			var pips := mini(f.stocks, 5)
			var first := r.position.x + 17.0
			var pip_end := ko_at.x - 9.0 if narrow and show_ko else r.end.x - 9.0
			var gap := pip_gap(pips, first, pip_end)
			# A texture rather than draw_circle: a filled circle is a 64-sided polygon of its own,
			# a buffer and a draw call apiece every frame.
			var dot := dot_texture()
			var pr := minf(3.5, gap * 0.45) * 8.0 / 7.5
			for s in pips:
				_ci.draw_texture_rect(dot, Rect2(first + s * gap - pr, r.end.y - 15.0 - pr, pr * 2.0, pr * 2.0), false, Color(GOLD, a))


## A chip's box: the dark fill, rounded; yours edged 3 px in white.
func _chip_style(mine: bool) -> StyleBoxFlat:
	var key := "chip" + ("y" if mine else "")
	if not _box_styles.has(key):
		var box := StyleBoxFlat.new()
		box.bg_color = BOX_FILL
		box.set_corner_radius_all(10)
		box.anti_aliasing = true
		if mine:
			box.border_color = Color.WHITE
			box.set_border_width_all(3)
		_box_styles[key] = box
	return _box_styles[key]


## The small dark badge behind a chip's KO count.
func _badge_style() -> StyleBoxFlat:
	if not _box_styles.has("badge"):
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.05, 0.045, 0.07, 0.9)
		box.set_corner_radius_all(7)
		box.anti_aliasing = true
		_box_styles["badge"] = box
	return _box_styles["badge"]


## A team plate's box: the dark fill; the leading team's edged 3 px in white.
func _plate_style(leading: bool) -> StyleBoxFlat:
	var key := "plate" + ("l" if leading else "")
	if not _box_styles.has(key):
		var box := StyleBoxFlat.new()
		box.bg_color = BOX_FILL
		box.set_corner_radius_all(10)
		box.anti_aliasing = true
		box.border_color = Color.WHITE if leading else Color(1, 1, 1, 0.2)
		box.set_border_width_all(3 if leading else 1)
		_box_styles[key] = box
	return _box_styles[key]


## Quick-chat lines over the fighters who sent them, fading out: above the speaker's name tag (as
## _draw_tags placed it this frame), never on it.
func _draw_bubbles(font: Font) -> void:
	for b: Dictionary in bubbles:
		var i := int(b.get("fighter", -1))
		if i < 0 or i >= state.fighters.size() or not state.fighters[i].is_active():
			continue
		var body := _screen_rect(Simulation.hurtbox(state.fighters[i], rules.tuning))
		var text := str(b.get("text", ""))
		var alpha := float(b.get("alpha", 1.0))
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		var above := body.position.y - 68.0
		if _tag_tops.has(i):
			above = float(_tag_tops[i]) - 6.0
		var box := Rect2(body.get_center().x - width / 2 - 14.0, above - 42.0, width + 28.0, 42.0)
		var size := get_viewport_rect().size
		box.position.x = clampf(box.position.x, TAG_EDGE_MARGIN, maxf(TAG_EDGE_MARGIN, size.x - box.size.x - TAG_EDGE_MARGIN))
		box.position.y = maxf(box.position.y, _bar_bottom + TAG_EDGE_MARGIN)
		draw_rect(box, Color(1, 1, 1, 0.92 * alpha))
		draw_string(font, Vector2(box.position.x + 14.0, box.position.y + 31.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.1, 0.09, 0.12, alpha))


# ---- name tags (rooms v1, 2.6) ----

## Whether fighter i is the one this screen plays: a room's you_index, or the fighter tagged YOU.
func _is_you(i: int) -> bool:
	if you_index >= 0:
		return i == you_index
	return i < tags.size() and (tags[i] == "YOU" or tags[i] == "AUTO")


## What fighter i's tag says: "YOU 45%" for you; with more than 6 fighters, a teammate's name (cut
## past 9 letters: short_tag_name) and its Josh, everyone else just the Josh; with 6 or fewer, name
## and Josh for all.
func tag_text(i: int) -> String:
	var f := state.fighters[i]
	var v := vital_text(f)
	if _is_you(i):
		return "YOU %s" % v
	var who := names[i] if i < names.size() else "P%d" % (i + 1)
	if state.fighters.size() > 6:
		var mine := you_index
		if mine >= 0 and rules.has_teams() and Simulation.allies(rules, mine, i):
			return "%s %s" % [short_tag_name(who), v]
		return v
	return "%s %s" % [who, v]


## A teammate's name in a crowded tag: whole up to TAG_NAME_MAX letters (every display name in the
## cast fits), else cut to one fewer with an ellipsis, so a cut never reads as a misspelling.
static func short_tag_name(who: String) -> String:
	return who if who.length() <= TAG_NAME_MAX else who.left(TAG_NAME_MAX - 1) + "…"


const TAG_NAME_MAX := 9 # "Dewashish" (art pack v11) is the longest name in the cast


## Fighter i's tag, to be drawn by _draw_tags with its bottom centre at (x, y). `over`: the fighter
## in i's hands, whose tag this one is kept above (-1: nobody).
func _queue_tag(f: Fighter, i: int, x: float, y: float, over := -1) -> void:
	var word := tags[i] if i < tags.size() and tags[i] != "YOU" else ""
	if f.armor_frames > 0:
		word = "GUTS!"
	elif f.action == Fighter.Action.STUNNED:
		word = "STUN"
	_tags.append({"i": i, "x": x, "y": y, "word": word, "you": _is_you(i), "over": over})


## The tags queued this frame: yours first, then by fighter. One that would overlap a tag already
## placed moves to the nearest free spot (place_tags: up to 3 levels up, or a tag's width aside),
## with a leader line down to its fighter; each stays 6 px inside the screen (and under the HUD
## band). A combat word (GUTS!, STUN) or CPU leads the text inside the pill.
func _draw_tags(font: Font, size: Vector2) -> void:
	_tag_tops.clear()
	if hide_tags:
		_tags.clear()
	if _tags.is_empty():
		return
	# Yours first, the rest as queued (the fighter loop queues them by index).
	for k in _tags.size():
		if bool(_tags[k]["you"]):
			var mine_tag: Dictionary = _tags[k]
			_tags.remove_at(k)
			_tags.push_front(mine_tag)
			break
	var team_match := rules.has_teams()
	var wanted: Array[Rect2] = []
	var texts := PackedStringArray()
	var words := PackedStringArray()
	var sizes := PackedInt32Array()
	for t: Dictionary in _tags:
		var i := int(t["i"])
		var mine := bool(t["you"])
		var text := tag_text(i)
		# A combat word (GUTS!, STUN) or a leaver's CPU leads the pill, at the pill's own size, so
		# it is read with the tag and placed with it ("CPU 42%").
		var word := str(t["word"])
		var lead := word + " " if word != "" else ""
		var font_size := 30 if mine else (26 if _touch_text() else 22)
		var mark := 12.0 if team_match and rules.team_of(i) > 0 else 0.0
		var width := text_width(font, lead + text, font_size) + 2.0 * TAG_PAD + (2.0 * mark + 6.0 if mark > 0.0 else 0.0)
		var height := font_size + 12.0
		wanted.append(Rect2(float(t["x"]) - width / 2.0, float(t["y"]) - height, width, height))
		texts.append(text)
		words.append(lead)
		sizes.append(font_size)
	stack_carry_tags(_tags, wanted, 10.0 if rules.health > 0 else 4.0)
	var bounds := Rect2(TAG_EDGE_MARGIN, _bar_bottom + TAG_EDGE_MARGIN, size.x - 2.0 * TAG_EDGE_MARGIN, size.y - _bar_bottom - 2.0 * TAG_EDGE_MARGIN)
	var placed := place_tags(wanted, bounds)
	# Two passes: every leader line first, then the pills, so no line crosses a pill; your pill is
	# drawn last, on top of everything (it was placed first).
	for k in _tags.size():
		var t: Dictionary = _tags[k]
		var anchor := Vector2(float(t["x"]), float(t["y"]))
		var r: Rect2 = placed[k]
		if r.end.y < anchor.y - 3.0 or anchor.x < r.position.x or anchor.x > r.end.x: # moved: a leader line down to its fighter
			var c := _color_of(int(t["i"]))
			draw_line(Vector2(clampf(anchor.x, r.position.x + 10.0, r.end.x - 10.0), r.end.y), anchor, Color(0, 0, 0, 0.6), 4.0, true)
			draw_line(Vector2(clampf(anchor.x, r.position.x + 10.0, r.end.x - 10.0), r.end.y), anchor, Color(c, 0.9), 2.0, true)
	var order: Array[int] = []
	for k in _tags.size():
		if not bool(_tags[k]["you"]):
			order.append(k)
	for k in _tags.size():
		if bool(_tags[k]["you"]):
			order.append(k)
	for k in order:
		var t: Dictionary = _tags[k]
		var i := int(t["i"])
		var mine := bool(t["you"])
		var font_size := sizes[k]
		var mark := 12.0 if team_match and rules.team_of(i) > 0 else 0.0
		var r: Rect2 = placed[k]
		_draw_box(_tag_style(Color.WHITE if mine else _color_of(i), mine), r)
		var x := r.position.x + TAG_PAD
		if mark > 0.0:
			TeamStyle.draw_glyph(self, Vector2(x + mark, r.get_center().y), mark, rules.team_of(i))
			x += 2.0 * mark + 6.0
		var baseline := r.position.y + 6.0 + font_size * 0.86
		var lead := words[k]
		if lead != "":
			draw_string(font, Vector2(x, baseline), lead, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, GOLD if lead != "CPU " else Color(0.75, 0.85, 1.0))
			x += text_width(font, lead, font_size)
		var josh_color := vital_color(state.fighters[i])
		draw_string(font, Vector2(x, baseline), texts[k], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, josh_color)
		# With health, a slim health bar hangs under the pill.
		if rules.health > 0:
			var hb := Rect2(r.position.x + 6.0, r.end.y + 2.0, r.size.x - 12.0, 6.0 if mine else 5.0)
			_draw_health_bar(hb, i, state.fighters[i], 1.0)
		_tag_tops[i] = r.position.y
	_tags.clear()


## A carrier's tag goes over the tag of the one in their hands, `gap` above it (room for the health
## bar under a pill), whenever it would not already be higher: always in that order, so the pair
## never swaps places from frame to frame, and it rises with the held fighter through the lift.
## `tags` are the queued tags ({i, y, over}), `wanted` their rectangles, changed in place; a moved
## tag's y moves with it, so it gets no leader line. Static, so a test can check it.
static func stack_carry_tags(tags: Array, wanted: Array[Rect2], gap: float) -> void:
	for k in tags.size():
		var over := int(tags[k].get("over", -1))
		if over < 0:
			continue
		for m in tags.size():
			if int(tags[m]["i"]) != over:
				continue
			var bottom := minf(wanted[k].end.y, wanted[m].position.y - gap)
			wanted[k].position.y = bottom - wanted[k].size.y
			tags[k]["y"] = bottom
			break


## The grip on each fighter being carried (special powers v1, 1.5): a ring round them that empties
## as the grip runs out, and for the one this screen plays a big "MASH!" with two chevrons pumping
## under it, since pressing any button is how they get out. Queued by _draw_fighter_art.
func _draw_mash(font: Font) -> void:
	for m: Array in _mash:
		var i := int(m[0])
		var at: Vector2 = m[1]
		var px := float(m[2])
		var f := state.fighters[i]
		var left := mash_left(f)
		var mine := _is_you(i)
		var r := MASH_RING_PX * px
		var w := maxf(3.0, (9.0 if mine else 6.0) * px)
		draw_arc(at, r, 0.0, TAU, 40, Color(0, 0, 0, 0.35), w + 2.0, true)
		if left > 0.0:
			draw_arc(at, r, -PI / 2.0, -PI / 2.0 + TAU * left, 40, GOLD.lerp(Color("ff5a4f"), 1.0 - left), w, true)
		if not mine or hide_tags:
			continue
		var pump := (state.frame / 5) % 2
		var size := 44 + 8 * pump
		var k := maxf(1.0, px * 1.6)
		# Over both tags (theirs and their carrier's, which stack); with no room there under the HUD
		# (the phone's layout, or a carry on a high platform), beside the ring, on the screen.
		var tags_top := minf(float(_tag_tops.get(i, at.y - r)), float(_tag_tops.get(int(m[3]), at.y - r)))
		var view := get_viewport_rect().size
		var half := text_width(font, MASH_WORD, MASH_SIZE_MAX) / 2.0 + MASH_MARGIN
		var spot := mash_spot(at, r, tags_top, MASH_SIZE_MAX + 6.0 + 22.0 * k, half,
			Rect2(0.0, _bar_bottom + MASH_MARGIN, view.x, view.y - _bar_bottom - MASH_MARGIN))
		_text(font, MASH_WORD, spot.x, spot.y, size, Color.WHITE if pump == 0 else GOLD)
		for n in 2:
			var y := spot.y - size - 6.0 - (n * 10.0 + 4.0 * pump) * k
			_tri[0] = Vector2(spot.x - 12.0 * k, y + 8.0 * k)
			_tri[1] = Vector2(spot.x, y)
			_tri[2] = Vector2(spot.x + 12.0 * k, y + 8.0 * k)
			draw_polyline(_tri, Color(1, 1, 1, 0.95 if n == pump else 0.5), 3.0 * k)
	_mash.clear()


const MASH_SIZE_MAX := 52 # the word at its biggest
const MASH_MARGIN := 8.0


## Where "MASH!" goes: (centre x, baseline y). Over the pair's tags (`tags_top`), 12 px clear, if
## the word and its chevrons (`height` in all, `half` the word's half width) fit inside `bounds`
## there; else beside the ring of radius `r` about `at`, on the side with more room, level with
## the ring's middle. Always wholly inside `bounds`. Static, so a test can check it.
static func mash_spot(at: Vector2, r: float, tags_top: float, height: float, half: float, bounds: Rect2) -> Vector2:
	var spot := Vector2(at.x, tags_top - 12.0)
	if spot.y - height < bounds.position.y:
		var right := at.x < bounds.get_center().x
		spot.x = at.x + (r * 1.2 + 14.0 + half) * (1.0 if right else -1.0)
		spot.y = at.y + height / 2.0
	spot.x = clampf(spot.x, bounds.position.x + half, maxf(bounds.position.x + half, bounds.end.x - half))
	spot.y = clampf(spot.y, bounds.position.y + height, maxf(bounds.position.y + height, bounds.end.y))
	return spot


const MASH_WORD := "MASH!"


## How much of a held fighter's grip is left, 0 to 1: it starts at Powers.GRIP_FRAMES plus their
## Josh (a room sends it halved, which is near enough for a ring).
static func mash_left(f: Fighter) -> float:
	return clampf(float(f.grip_frames) / float(Powers.GRIP_FRAMES + maxi(0, f.josh)), 0.0, 1.0)


## Where each tag goes, in order (yours first): `wanted` are the tags over their fighters, `bounds`
## what they must stay inside. A tag that would overlap one already placed tries, nearest first,
## TAG_STEPS levels up (its height and 2 px each), and at each level its width and 2 px to either
## side, and takes the first spot that is free; in a pile where none is, the spot it overlaps least.
## Static, so tests can check a pile of 15 (rooms v1, polish 9).
static func place_tags(wanted: Array[Rect2], bounds: Rect2) -> Array[Rect2]:
	var placed: Array[Rect2] = []
	for want in wanted:
		var best := _clamp_rect(want, bounds)
		var best_overlap := _overlap(best, placed)
		if best_overlap > 0.0:
			var step := want.size.y + 2.0
			var side := want.size.x + 2.0
			# Nearest first (a tag is about three times as wide as it is tall): up, up two, either
			# side, up three, then aside and up.
			for move: Vector2i in TAG_MOVES:
				var r := _clamp_rect(Rect2(want.position + Vector2(move.x * side, -move.y * step), want.size), bounds)
				var o := _overlap(r, placed)
				if o < best_overlap - 0.5:
					best = r
					best_overlap = o
				if o <= 0.0:
					break
		placed.append(best)
	return placed


## Where a crowded tag may go (place_tags), in tag widths aside (x) and heights up (y): up to
## three levels up, and at each level one aside either way.
const TAG_MOVES := [Vector2i(0, 1), Vector2i(0, 2), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 3),
	Vector2i(-1, 1), Vector2i(1, 1), Vector2i(-1, 2), Vector2i(1, 2), Vector2i(-1, 3), Vector2i(1, 3)]
const TAG_PAD := 12.0


static func _clamp_rect(r: Rect2, bounds: Rect2) -> Rect2:
	r.position.x = clampf(r.position.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - r.size.x))
	r.position.y = clampf(r.position.y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - r.size.y))
	return r


## The area of r that the placed rectangles cover (summed; 0 when it is free).
static func _overlap(r: Rect2, placed: Array[Rect2]) -> float:
	var total := 0.0
	for q in placed:
		if r.intersects(q):
			total += r.intersection(q).get_area()
	return total


## The pill behind a tag: the dark fill, edged 3 px in the fighter's colour (yours white).
func _tag_style(edge: Color, mine: bool) -> StyleBoxFlat:
	var styles: Dictionary = _tag_styles_mine if mine else _tag_styles
	var found: StyleBoxFlat = styles.get(edge)
	if found != null:
		return found
	var key := "tag" + edge.to_html() + ("y" if mine else "")
	if not _box_styles.has(key):
		var box := StyleBoxFlat.new()
		box.bg_color = TAG_FILL
		box.border_color = edge
		box.set_border_width_all(3)
		box.set_corner_radius_all(20)
		box.anti_aliasing = true
		_box_styles[key] = box
	styles[edge] = _box_styles[key]
	return _box_styles[key]


# ---- the art ----

## The painter for fighter i, or null where the cast isn't known (the graybox shapes are drawn).
func _painter(i: int) -> FighterPainter:
	if fighter_characters.is_empty() or i >= fighter_characters.size():
		return null
	if _painter_ids != fighter_characters:
		_painters.clear()
		for id in fighter_characters:
			_painters.append(FighterPainter.new(id, _painters.size()))
		_plans_ahead.start(_painters)
		_painter_ids = fighter_characters.duplicate()
		_home_stage = "?"
	var p: FighterPainter = _painters[i]
	return p if p.is_ready() else null


# The arena the painters were last told about: each knows whether it is its fighter's own.
var _home_stage := "?"


func _mark_homes() -> void:
	_home_stage = rules.stage.id
	var whose := ArtLibrary.arena_owner(_home_stage)
	for p: FighterPainter in _painters:
		p.home = whose != "" and ArtLibrary.look(p.character_id) == whose


func _draw_fighter_art(font: Font, painter: FighterPainter, f: Fighter, i: int, seen := 1.0) -> void:
	var t := rules.tuning
	var k := _ppm / 50.0
	var feet := _screen_point(f.pos_x, f.pos_y)
	var c: Color = _color_of(i)
	var px := _ppm / ART_PX_PER_M
	# In a strongman's hands (special powers v1): drawn at the hands, not where the sim has the
	# feet. `feet` is then where the feet would be under the body's middle.
	var holder := held_with(i)
	var held_turn := 0.0
	if holder >= 0:
		if not _held_since.has(i):
			_held_since[i] = state.frame
		var placed := _held_place(f, i, holder, px)
		feet = placed[0] + Vector2(0.0, FighterPainter.BODY_ORIGIN * px)
		held_turn = placed[1]
		_held_feet[i] = [_draws, feet]
	else:
		_held_since.erase(i)
		_held_from[i] = Vector2i(f.pos_x, f.pos_y) # (a Vector2i, not an Array: this runs for every fighter, every draw)
		if f.hit_stop > 0 and f.frozen_by_hit and shake_enabled:
			feet.x += (3.0 if state.frame % 2 == 0 else -3.0) * k
		elif shake_enabled and int(_saw.get(i, 0)) > _draws:
			feet += Vector2(2.5 if _draws % 2 == 0 else -2.5, 1.5 if _draws % 4 < 2 else -1.5) * k # shaking under the saw
	# The coloured disc that says who is who stays on the ground: under the feet while standing, a
	# shadow with a ring in that colour on the surface below while in the air. A held fighter's is
	# drawn by whoever holds them, under their own body (not over their feet).
	var ground := feet
	if holder < 0:
		ground = _draw_ground_mark(f, i, feet, c, px, seen)
		var carried := f.holding - 1
		if carried >= 0 and carried < state.fighters.size() and held_with(carried) == i and _seen_alpha(carried) > 0.0:
			var v := state.fighters[carried]
			_draw_ground_mark(v, carried, _screen_point(v.pos_x, v.pos_y), _color_of(carried), px, _seen_alpha(carried))
	_draw_behind(f, feet, px, seen)
	if f.armor_frames > 0:
		DiscArt.fill(self, feet + Vector2(0, -90.0 * px), 110.0 * px, Color(GOLD, 0.35))
	var result := FighterPainter.Result.NONE
	if state.match_over and state.winner_index >= 0:
		# The whole winning team celebrates (team_of(-1) is 0, so a draw is safe).
		result = FighterPainter.Result.WON if Simulation.allies(rules, i, state.winner_index) else FighterPainter.Result.LOST
	if result == FighterPainter.Result.WON:
		# A ring in their colour at the winners' feet, pulsing, behind the result panel.
		var pulse := 1.0 + 0.12 * sin(_over_draws * 0.12)
		var ring_r := 34.0 * px * 3.0 * pulse
		draw_polyline(Transform2D(0.0, Vector2(ring_r, ring_r * 0.3 / 0.28), 0.0, ground) * _disc_outline(), c.lightened(0.3), maxf(3.0, 6.0 * px), true)
	# The match frame, still counting while the result is up (the state stands still then), so the
	# winners keep celebrating.
	var frame := _anim_frame()
	if _home_stage != rules.stage.id:
		_mark_homes()
	# The end of a match leaves the state as it stood: a fighter it caught in the air is drawn
	# coming down to the ground below it before the result's pose (only drawn; the state is not
	# touched).
	painter.result_drop = 0.0
	if result != FighterPainter.Result.NONE and not f.grounded:
		var below := _surface_below(f.pos_x, f.pos_y)
		painter.result_drop = -1.0 if below == NO_SURFACE else Fx.to_float(f.pos_y - below) * ART_PX_PER_M
	# The way a blow that is freezing them sends them: their velocity where the sim has it, or
	# away from whoever struck (a room isn't sent the others' velocity).
	var frozen := f.hit_stop > 0 and f.frozen_by_hit
	var hit_dir := Vector2.ZERO
	if frozen:
		hit_dir = Vector2(Fx.to_float(f.vel_x), Fx.to_float(f.vel_y))
		var by := f.last_hit_by - 1
		if hit_dir.length_squared() < 0.0001 and by >= 0 and by < state.fighters.size() and by != i:
			hit_dir = Vector2(signf(Fx.to_float(f.pos_x - state.fighters[by].pos_x)), 0.0)
		elif hit_dir.length_squared() < 0.0001:
			hit_dir = Vector2(float(_hit_side.get(i, 0.0)), 0.0) # a room says neither: as the burst was drawn
	painter.hit_way = hit_dir
	painter.hit_type = str(_hit_kind.get(i, HitReact.DEFAULT))
	painter.observe(f, frame)
	var picked := painter.pick(f, frame, result, rules)
	painter.pose(f, frame, rules, picked[0], picked[1], result, hit_dir)
	var intangible := Simulation.is_intangible(f, t)
	# A black hole pulling: stretched towards it, more the nearer (owner pass v2: everyone, its thrower
	# and their side too; anyone dodging through isn't pulled; the sim measures the same square distance).
	if _hole_pull > 0.0 and painter.fx_along == 0.0 and not intangible and result == FighterPainter.Result.NONE:
		var to := _hole_at - Vector2(Fx.to_float(f.pos_x), Fx.to_float(f.pos_y) + 0.9)
		var dist := maxf(absf(to.x), absf(to.y))
		if dist < _hole_reach and dist > 0.3:
			painter.fx_way = Vector2(to.x, -to.y).normalized()
			painter.fx_along = 0.4 * (_hole_reach - dist) / _hole_reach * minf(1.0, _hole_pull * 4.0)
			painter.fx_from = FighterPainter.BODY_CENTRE
	var alpha := (0.45 if intangible else 1.0) * seen * painter.fx_alpha
	# A hit flashes the fighter white for its first frames, squashed along the blow and by how hard
	# it was, then red for as long as it freezes them.
	var stretch := painter.fx_stretch
	var spin := painter.fx_spin
	var lean := painter.fx_lean
	var facing := painter.fx_facing
	if holder >= 0:
		# Turned by the hands, about the middle of the body (what they hold follows: fx_lean).
		lean = held_turn
		painter.fx_lean = held_turn
	var body := feet + painter.fx_offset * px
	var tint := Color.WHITE
	if painter.thrown() and flash_enabled and painter.thrown_age(frame) < FighterPainter.THROWN_FLASH:
		tint = Color(2.4, 2.4, 2.4) # leaving the hands
	elif frozen:
		var since := state.frame - int(_hit_at.get(i, -100))
		if since <= HIT_FLASH_FRAMES and flash_enabled:
			tint = Color(2.4, 2.4, 2.4)
		else:
			tint = Color(1.0, 0.5, 0.5)
	elif flash_enabled and f.action == Fighter.Action.DODGE and not intangible and f.action_frame < t.dodge_intangible_frames + 3:
		tint = Color(1.7, 1.7, 1.7) # can be hit again from here
	var sooty := int(_soot.get(i, 0)) > _draws
	if tint == Color.WHITE and sooty:
		tint = SOOT # blackened by a blast
	elif tint == Color.WHITE and f.slow_frames > 0:
		tint = SLOWED_TINT # slowed (soaked, chilled, stuck): a blue tint
	# Launched hard: fading copies trail behind along the flight (by the painter's own measure of
	# the speed: a room isn't sent the others'). A dodge leaves paler ones while it can't be hit.
	if seen >= 1.0 and alpha > 0.0:
		var vel := painter.velocity()
		var speed := vel.length()
		var step := Vector2(vel.x, -vel.y) * _ppm
		# (Not on a throw's first frames: the step from the hands to where they are let go isn't speed.)
		var let_go := painter.thrown() and painter.thrown_age(frame) < FighterPainter.THROWN_FLASH
		if f.action == Fighter.Action.HITSTUN and f.hit_stop == 0 and speed > TRAIL_SPEED and not let_go:
			var c2 := c.lightened(0.5)
			# In a crowd, half the copies twice as far apart (the same streak, half the draws: each
			# copy is a whole fighter's worth of draw calls).
			var copies := TRAIL_COPIES if state.fighters.size() <= BACKDROP_MAX else TRAIL_COPIES / 2
			var gap := TRAIL_GAP * TRAIL_COPIES / copies
			for g in range(copies, 0, -1):
				var ghost := 0.32 * (1.0 - float(g) / (copies + 1)) * minf(1.0, (speed - TRAIL_SPEED) * 4.0)
				painter.draw(self, body - step * (gap * g), px, facing, picked[0], picked[1], ghost, Color(c2.r * 1.6, c2.g * 1.6, c2.b * 1.6), stretch, spin - painter.tumble_step() * gap * g, lean)
		elif intangible and speed > DODGE_GHOST_SPEED:
			var c3 := c.lightened(0.6)
			var copies := DODGE_GHOSTS if state.fighters.size() <= BACKDROP_MAX else DODGE_GHOSTS - 1
			for g in range(copies, 0, -1):
				painter.draw(self, body - step * (2.0 * g), px, facing, picked[0], picked[1], 0.3 * (1.0 - float(g) / (copies + 1)), Color(c3.r * 1.5, c3.g * 1.5, c3.b * 1.5), stretch, spin, lean)
	painter.draw(self, body, px, facing, picked[0], picked[1], alpha, tint, stretch, spin, lean)
	_poses[i] = [picked[0], picked[1], facing, stretch, spin, lean, body]
	if seen >= 1.0 and painter.head_valid and alpha > 0.0:
		_draw_emotes(painter, f, px, frame, result, hit_dir)
		if sooty:
			_draw_soot(painter.head_position, px, frame, int(_soot[i]) - _draws, f.facing)
		if _arrows.has(i) or _eye.has(i):
			_draw_marks(painter, f, i, px, body)

	var label_y := feet.y - 185.0 * px
	var over := -1
	if holder < 0 and f.holding > 0 and f.holding <= state.fighters.size() and held_with(f.holding - 1) == i:
		over = f.holding - 1 # their tag goes over the tag of the one in their hands (_draw_tags)
	if holder >= 0:
		label_y = feet.y - HELD_TAG_PX * px # above the grip ring
	if holder >= 0 and state.fighters[holder].grab_phase == Powers.PHASE_CARRY and seen > 0.0:
		_mash.append([i, feet + Vector2(0.0, -FighterPainter.BODY_ORIGIN * px), px, holder])
	if f.guts_timer > 0:
		var filled := 1.0 - float(f.guts_timer) / rules.guts_delay_frames
		var bar := Rect2(feet.x - 40.0 * k, feet.y + 8.0 * k, 80.0 * k, 6.0 * k)
		draw_rect(bar, Color(GOLD, 0.3))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * filled, bar.size.y)), GOLD)
	_queue_tag(f, i, feet.x, label_y, over) # drawn after the front art, out of each other's way (_draw_tags)


const DODGE_GHOSTS := 3
const DODGE_GHOST_SPEED := 0.05 # metres a frame: a dodge on the spot leaves no copies
const STAR := Color("ffe14a")
const SWEAT := Color("9fd8ff")


## What the face can't say: stars going round the head
## of a fighter that is stunned or tumbling, white ticks flying off the far side of a blow, and
## sweat off one that lost. A few lines and dots each, drawn over the body.
func _draw_emotes(painter: FighterPainter, f: Fighter, px: float, frame: int, result: int, hit_dir: Vector2) -> void:
	var head := painter.head_position
	var w := maxf(2.0, 5.0 * px)
	if f.action == Fighter.Action.STUNNED or painter.tumbling:
		# Over the head; round a flattened one, low and wide.
		var flat := painter.flattened()
		var over := head + Vector2(0.0, (-34.0 if flat else -78.0) * px)
		var wide := 90.0 if flat else 52.0
		# fx strip: stars and chicks going round the crown, on twos; wider and lower round a flat one.
		var stars := FxSprites.metres("dizzy-stars") * ART_PX_PER_M * px
		var drawn := _fx_sprite("dizzy-stars", frame / 2 % 4, over, stars, 1.0, 0.0, 1.0, Vector2(1.7, 0.8) if flat else Vector2.ONE)
		for n in (0 if drawn else 3):
			var a := frame * 0.18 + n * TAU / 3.0
			var at := over + Vector2(cos(a) * wide * px, sin(a) * 14.0 * px)
			var r := (13.0 + 4.0 * sin(a)) * px # nearer ones bigger
			draw_line(at - Vector2(r, 0.0), at + Vector2(r, 0.0), STAR, w)
			draw_line(at - Vector2(0.0, r), at + Vector2(0.0, r), STAR, w)
			DiscArt.fill(self, at, r * 0.45, Color.WHITE)
		if painter.flattened() and not painter.wears_flat_face():
			# Flattened, and the head has no flat face of its own: X for eyes.
			for n in 2:
				var side := float(n * 2 - 1)
				var eye := head + Vector2((10.0 + 26.0 * side) * f.facing * px, -6.0 * px)
				var e := 11.0 * px
				DiscArt.fill(self, eye, e * 1.25, Color.WHITE)
				draw_line(eye + Vector2(-e, -e), eye + Vector2(e, e), Color.BLACK, w * 1.2)
				draw_line(eye + Vector2(-e, e), eye + Vector2(e, -e), Color.BLACK, w * 1.2)
	elif f.hit_stop > 0 and f.frozen_by_hit:
		var side := signf(hit_dir.x) if hit_dir.x != 0.0 else float(-f.facing)
		var out := 1.0 + 0.12 * (frame % 4)
		for n in 3:
			var a := (n - 1) * 0.5 - 0.35
			var dir := Vector2(cos(a) * side, sin(a))
			draw_line(head + dir * (82.0 * px * out), head + dir * (112.0 * px * out), Color.WHITE, w)
	elif result == FighterPainter.Result.LOST and painter.fx_spin == 0.0:
		for n in 2:
			var fall := fposmod((frame + n * 27 + painter.index * 11) / 54.0, 1.0)
			var at := head + Vector2((62.0 + 8.0 * n) * px * (1.0 if n == 0 else -1.0), (-40.0 + 70.0 * fall * fall) * px)
			DiscArt.fill(self, at, (7.0 - 3.0 * fall) * px, Color(SWEAT, 0.9 * (1.0 - fall)))


## A sooty face: two white eyes blinking out of the black, and two wisps of smoke curling up off
## the head, thinning as the soot wears off (`left` draws of it).
func _draw_soot(head: Vector2, px: float, frame: int, left: int, facing: int) -> void:
	var gone := clampf(left / 30.0, 0.0, 1.0)
	if frame % 40 > 2:
		for n in 2:
			var side := float(n * 2 - 1)
			DiscArt.fill(self, head + Vector2((10.0 + 14.0 * side) * facing * px, -6.0 * px), 6.0 * px, Color(1, 1, 1, gone))
	for n in 2:
		var u := fposmod((frame + n * 17) / 34.0, 1.0)
		var at := head + Vector2((-14.0 + 28.0 * n + 10.0 * sin(u * 6.0 + n)) * px, (-60.0 - 70.0 * u) * px)
		DiscArt.fill(self, at, (8.0 + 10.0 * u) * px, Color(0.25, 0.23, 0.24, 0.55 * (1.0 - u) * gone))


## The floor disc's outline, a unit ellipse 0.28 as tall as it is wide (made once; scaled and placed
## per fighter with a Transform2D, so no sines per fighter per frame).
static var _disc_points := PackedVector2Array()


## The mark on the ground under fighter i, whose feet are drawn at `feet`: the disc in its colour
## under a standing fighter; under one in the air a shadow on the surface below, smaller and
## fainter the higher they are, ringed in the colour; over a pit (nothing below) just a small ring
## at the feet. Yours has a white ring around it. Returns where the mark is (the winners' ring
## goes there too).
func _draw_ground_mark(f: Fighter, i: int, feet: Vector2, c: Color, px: float, seen: float) -> Vector2:
	var disc_r := 34.0 * px * 2.2
	var on := feet
	var height := 0.0
	if not f.grounded:
		var top := _surface_below(f.pos_x, f.pos_y)
		if top == NO_SURFACE:
			_mark(MARK_RING, feet, disc_r * 0.55, Color(c, 0.85 * seen))
			return feet
		height = Fx.to_float(f.pos_y - top)
		on = Vector2(feet.x, _origin.y - Fx.to_float(top) * _ppm)
	var r := disc_r
	if height > 0.12:
		var near := 1.0 - clampf(height / 6.0, 0.0, 1.0)
		r = disc_r * (0.5 + 0.5 * near)
		_mark(MARK_FILL, on, r, Color(0, 0, 0, (0.14 + 0.26 * near) * seen))
		_mark(MARK_RING, on, r, Color(c, (0.55 + 0.3 * near) * seen))
	else:
		_mark(MARK_DISC, on, r, Color(c, seen)) # the fill at 0.75 and its dark edge are in the picture
	if _is_you(i) and state.fighters.size() > 2:
		_mark(MARK_RING, on, r + 5.0, Color(1, 1, 1, 0.95 * seen))
	return on


# The ground marks, from one small picture (mark_texture) so they cost a textured quad each, all the
# same texture, instead of a 64-sided polygon and an outline: three flat ellipses, as wide as they
# are 0.28 tall, one under the other.
const MARK_DISC := 0 # filled white at 0.75 with a dark edge: a standing fighter's disc (tinted)
const MARK_FILL := 1 # filled white: the shadow under a fighter in the air (tinted black)
const MARK_RING := 2 # the edge alone: the ring under a fighter in the air, and yours
const MARK_W := 256
const MARK_H := 80
const MARK_RX := 124.0
static var _mark_tex: ImageTexture


static func mark_texture() -> Texture2D:
	if _mark_tex == null:
		var img := Image.create(MARK_W, MARK_H * 3, false, Image.FORMAT_RGBA8)
		var ry := MARK_RX * 0.28
		for y in MARK_H:
			for x in MARK_W:
				var u := (x + 0.5 - MARK_W * 0.5) / MARK_RX
				var v := (y + 0.5 - MARK_H * 0.5) / ry
				var e := sqrt(u * u + v * v)
				# Distance to the ellipse's edge in texels, roughly: the normalised radius over its slope.
				var slope := Vector2(u / MARK_RX, v / ry).length() / maxf(e, 0.0001)
				var d := (e - 1.0) / maxf(slope, 0.0001)
				var inside := clampf(0.5 - d, 0.0, 1.0)
				var edge := clampf(3.0 - absf(d), 0.0, 1.0) # about 6 texels wide: 2 to 3 px on screen
				var fill_a := 0.75 * inside
				var disc := Color(1, 1, 1, fill_a).lerp(Color(0, 0, 0, 0.7), edge) if edge > 0.0 else Color(1, 1, 1, fill_a)
				img.set_pixel(x, y, disc)
				img.set_pixel(x, y + MARK_H, Color(1, 1, 1, inside))
				img.set_pixel(x, y + 2 * MARK_H, Color(1, 1, 1, edge))
		_mark_tex = ImageTexture.create_from_image(img)
	return _mark_tex


## Ground mark `kind` centred on `at`, `r` px across half its width, tinted `colour`.
func _mark(kind: int, at: Vector2, r: float, colour: Color) -> void:
	var k := r / MARK_RX
	draw_texture_rect_region(mark_texture(), Rect2(at.x - MARK_W * 0.5 * k, at.y - MARK_H * 0.5 * k, MARK_W * k, MARK_H * k),
		Rect2(0, kind * MARK_H, MARK_W, MARK_H), colour)


const NO_SURFACE := -0x7fffffff


## The top (fixed point) of the highest platform or floor under the point (x, y), or NO_SURFACE
## over a pit. Simulation.top_below without its array, for use every frame per fighter.
func _surface_below(x: int, y: int) -> int:
	var top := NO_SURFACE
	for r: FxRect in rules.stage.platforms:
		if x < r.min_x or x > r.max_x or r.max_y > y:
			continue
		if r.max_y > top:
			top = r.max_y
	return top


## Behind a fighter's body: a soft dark halo, so pale and warm fighters stand off pale, warm walls
## (not in a crowd of more than BACKDROP_MAX, where it would be fifteen more draws); and, with rage
## on, a flickering red glow once they hit a quarter harder than normal.
const BACKDROP_MAX := 8
const RAGE_SHOWS := 125
const RAGE_EMBERS := 140


func _draw_behind(f: Fighter, feet: Vector2, px: float, seen: float) -> void:
	if f.stun_weapon == WeaponTable.SLEDGEHAMMER and f.grounded and FighterPainter.is_flat(f):
		_draw_floor_crack(feet, px) # sunk into the floor by the Sledgehammer
	if f.stun_weapon == WeaponTable.CHAKRAM and seen > 0.0:
		# The Chakram's clamp, its back half (fx strip), at the middle of the painted body
		# (_draw_statuses: 170 art px from the feet), the front half drawn over them.
		var squeeze := 1.0 + 0.04 * sin(state.frame * 0.8)
		_fx_sprite("chakram-clamp", 0, feet + Vector2(0.0, -170.0 * 0.45 * px), FxSprites.metres("chakram-clamp") * ART_PX_PER_M * px, 1.0, 0.0, 1.0, Vector2(squeeze, 1.0))
	var mid := feet + Vector2(0.0, -88.0 * px)
	if state.fighters.size() <= BACKDROP_MAX:
		_soft(mid, 185.0 * px, Color(0.04, 0.03, 0.08, 0.42 * seen))
	if rules.rage_percent > 0 and seen >= 1.0 and Simulation.rage_multiplier(f.josh, rules) >= RAGE_SHOWS:
		var flick := 0.5 + 0.5 * sin(_draws * 0.52 + feet.x * 0.01)
		_soft(mid, (150.0 + 30.0 * flick) * px, Color(1.0, 0.32, 0.12, 0.34 + 0.2 * flick))
		_soft(mid + Vector2(0.0, 30.0 * px), 95.0 * px, Color(1.0, 0.7, 0.2, 0.3 + 0.16 * (1.0 - flick)))


static func _disc_outline() -> PackedVector2Array:
	if _disc_points.is_empty():
		for step in 33:
			var a := TAU * step / 32.0
			_disc_points.append(Vector2(cos(a), sin(a) * 0.28))
	return _disc_points


## The size of text drawn in the arena (labels over heads): under touch TOUCH_TEXT times bigger and
## never under MIN_TEXT (rooms v1, fix 16).
func _arena_font(base: int) -> int:
	return maxi(MIN_TEXT, int(base * TOUCH_TEXT)) if _touch_text() else base


func _touch_text() -> bool:
	return touch_layout or touch_text


## How much wider than the painting the level is: 1, or 1.25 on the big level (StageDefinition.big).
func _level_k() -> float:
	return 1.25 if rules.stage.size == StageDefinition.SIZE_BIG else 1.0


## The level's half width in metres: 16, or 20 on the big level.
func _half_w() -> float:
	return ARENA_HALF_WIDTH * _level_k()


func half_width() -> float:
	return _half_w()


## Level pixels (the arena art's 1280 x 720 frame, on the big level 1280 * k wide with its centre at
## 640 * k) to screen pixels.
func _level_point(x: float, y: float) -> Vector2:
	return Vector2(_origin.x + (x - LEVEL_CENTRE_X * _level_k()) / LEVEL_PX_PER_M * _ppm, _origin.y - (LEVEL_FLOOR_Y - y) / LEVEL_PX_PER_M * _ppm)


## The painted layers behind the fighters (z < 0), or in front of them (z > 0). On the big level
## each layer is split at its centre with an insert of e = (k - 1) * 1280 level px between the halves
## (rooms v1, 2.5): [0, 640], then [640 - e/2, 640] mirrored, then [640 - e/2, 640], then [640, 1280],
## so every seam joins identical columns and the bookend buildings stay at the true edges. Past the
## painted sides (a screen wider than the level) the outer columns are mirrored outward: the "out"
## zone, dimmed (_draw_beyond_art for the back layers; the front ones are drawn dark there).
const PARALLAX_BELOW := 0.5
const PARALLAX_AMOUNT := 0.7
const PARALLAX_DRIFT := 0.2 # metres either way, in a view that never pans


func _draw_layers(arena: Dictionary, front: bool) -> void:
	var stage_id := rules.stage.id
	var size := get_viewport_rect().size
	var e := (_level_k() - 1.0) * LEVEL_WIDTH
	var scale := _ppm / LEVEL_PX_PER_M # screen pixels per level pixel
	# An arena can ask for its back layers to be toned back ("backTint" in arena.json): off unless it does.
	var back_tint := Color(str(arena["backTint"])) if arena.has("backTint") else Color.WHITE
	for layer: Dictionary in arena.get("layers", []):
		if (float(layer.get("z", 0)) > 0.0) != front:
			continue
		var tex := ArtLibrary.arena_texture(stage_id, str(layer["file"]))
		if tex == null:
			continue
		var x := float(layer.get("x", 0))
		var y := float(layer.get("y", 0))
		var w := float(layer.get("w", LEVEL_WIDTH))
		var h := float(layer.get("h", LEVEL_HEIGHT))
		var sx := tex.get_width() / maxf(1.0, w) # texture pixels per level pixel, across
		var mid := w / 2.0
		# Parallax: the far layers (the sky line, the buildings behind) move less than the level as
		# the camera pans, by the arena's own numbers. Only layers under PARALLAX_BELOW: the near
		# ones sit right behind platforms placed in the level and would slide against them. Where
		# the camera never pans (a room), the far layers drift very slowly instead. The mirrored
		# columns below fill what a shift uncovers at a side.
		var depth := float(layer.get("parallax", 1.0))
		_layer_shift = 0.0
		if not front and depth < PARALLAX_BELOW:
			if room_mode or not dynamic_camera:
				_layer_shift = sin(Time.get_ticks_msec() * 0.00025 + depth * 9.0) * PARALLAX_DRIFT * _ppm * (1.0 - depth)
			else:
				_layer_shift = _cam.x * _ppm * (1.0 - depth) * PARALLAX_AMOUNT
		var tone := back_tint if not front else Color.WHITE
		_layer_piece(tex, sx, 0.0, mid, x, y, h, false, tone)
		if e > 0.0:
			_layer_piece(tex, sx, mid - e / 2.0, mid, x + mid, y, h, true, tone)
			_layer_piece(tex, sx, mid - e / 2.0, mid, x + mid + e / 2.0, y, h, false, tone)
		_layer_piece(tex, sx, mid, w, x + mid + e, y, h, false, tone)
		var dark := Color(0.4, 0.4, 0.42) if front else tone
		var left := _level_point(x, 0.0).x + _layer_shift
		var right := _level_point(x + w + e, 0.0).x + _layer_shift
		if left > 0.0:
			var need := minf(w, left / scale + 1.0)
			_layer_piece(tex, sx, 0.0, need, x - need, y, h, true, dark)
		if right < size.x:
			var need := minf(w, (size.x - right) / scale + 1.0)
			_layer_piece(tex, sx, w - need, w, x + w + e, y, h, true, dark)
	_layer_shift = 0.0


## Columns [from, to] of a layer (level px) drawn from level x `at`, mirrored or not.
func _layer_piece(tex: Texture2D, sx: float, from: float, to: float, at: float, y: float, h: float, mirrored: bool, modulate := Color.WHITE) -> void:
	var a := _level_point(at, y)
	var b := _level_point(at + (to - from), y + h)
	a.x += _layer_shift
	b.x += _layer_shift
	var src := Rect2(from * sx, 0.0, (to - from) * sx, tex.get_height())
	if mirrored:
		_ci.draw_set_transform(Vector2(b.x, 0.0), 0.0, Vector2(-1, 1))
		_ci.draw_texture_rect_region(tex, Rect2(0.0, a.y, b.x - a.x, b.y - a.y), src, modulate)
		_ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	else:
		_ci.draw_texture_rect_region(tex, Rect2(a, b - a), src, modulate)


## One platform in its arena's art: left cap, tiled middle, right cap, the art hanging below the
## collision top. [texture, where, how much of its width] each, or nothing if the arena has no pieces
## for it or they haven't loaded (the plain shape is drawn instead).
func _platform_tiles(arena: Dictionary, index: int, platform: FxRect) -> Array:
	var kinds: Array = arena.get("platforms", [])
	if index >= kinds.size():
		return []
	var piece: Dictionary = arena.get("pieces", {}).get(kinds[index], {})
	if piece.is_empty():
		return []
	var stage_id := rules.stage.id
	var left := ArtLibrary.arena_texture(stage_id, str(piece.get("left", "")))
	var middle := ArtLibrary.arena_texture(stage_id, str(piece.get("middle", "")))
	var right := ArtLibrary.arena_texture(stage_id, str(piece.get("right", "")))
	if left == null or middle == null or right == null:
		return []
	var r := _screen_rect(platform)
	var scale := _ppm / LEVEL_PX_PER_M # screen pixels per level pixel
	var cap := float(piece.get("cap", 20)) * scale
	var tile := float(piece.get("tile", 72)) * scale
	var h := maxf(r.size.y, cap * left.get_height() / maxf(1.0, left.get_width()))
	var out := [[left, Rect2(r.position.x, r.position.y, cap, h), 1.0], [right, Rect2(r.end.x - cap, r.position.y, cap, h), 1.0]]
	var x := r.position.x + cap
	var end := r.end.x - cap
	while x < end - 0.5:
		var w := minf(tile, end - x)
		out.append([middle, Rect2(x, r.position.y, w, h), w / tile])
		x += w
	return out


# ---- the camera ----

## The screen y of the bottom of the whole-level view: under touch, the line just above the move pad
## and Kick / Jump (TouchControls.floor_clear_y), where the floor sits; else the screen's bottom.
func _floor_line(size: Vector2) -> float:
	return TouchControls.floor_clear_y(size) if touch_layout else size.y


## The world y at that line: the floor itself under touch, so nobody stands under the thumbs.
func _fit_bottom() -> float:
	return 0.0 if touch_layout else FIT_BOTTOM


## The whole-level zoom (rooms v1, 2.4): the level's full width with EDGE_MARGIN beside each end, and
## FIT_TOP of height above _fit_bottom, between the HUD band and _floor_line. The camera is never
## closer than this.
func fit_ppm(size: Vector2) -> float:
	return minf(size.x / (2.0 * (_half_w() + EDGE_MARGIN)), (_floor_line(size) - _bar_bottom) / ((FIT_TOP_TOUCH if touch_layout else FIT_TOP) - _fit_bottom()))


## The whole level, always (every room, and the "whole arena" setting): centred, never panned and
## never zoomed in. When the highest fighter's head would go above the top of the view, it pulls
## back, to PULL_BACK of the fit at most, easing there and back. The floor stays on _floor_line.
func _fit_camera(size: Vector2) -> void:
	var fit := fit_ppm(size)
	var bottom := _fit_bottom()
	var room := _floor_line(size) - _bar_bottom
	var target := fit
	if state != null:
		var head := -INF
		for f in state.fighters:
			if f.is_active():
				head = maxf(head, Fx.to_float(f.pos_y) + HEAD_ABOVE)
		if head > bottom + room / fit:
			target = maxf(PULL_BACK * fit, minf(fit, room / (head - bottom)))
	_ease_zoom(target)
	_cam_ppm = clampf(_cam_ppm, PULL_BACK * fit, fit) # also when the window changed size
	_cam = Vector2.ZERO
	_ppm = _cam_ppm
	_origin = Vector2(size.x * 0.5, _floor_line(size) + bottom * _ppm)


## Eases the zoom towards target, a step per match frame; starts there on a new match, the first
## frame, or with no match.
func _ease_zoom(target_ppm: float, target := Vector2.ZERO, move := false) -> void:
	var frame := _anim_frame() if state != null else -1
	if _cam_ppm <= 0.0 or frame < 0 or frame < _cam_frame or frame > _cam_frame + 30:
		_cam = target
		_cam_ppm = target_ppm
	elif frame != _cam_frame:
		if move:
			_cam = _cam.lerp(target, 0.07)
		_cam_ppm = lerpf(_cam_ppm, target_ppm, 0.05)
	_cam_frame = frame


## Follows the fight (outside rooms, with the "follows the fight" setting). The widest view is
## exactly the painted arena's width, so the screen is always full of arena and never shows past its
## sides; a fighter who goes off a side is gone. Zoomed: the fighters that matter, with room around
## them, never closer than CAMERA_MIN_WIDTH nor CAMERA_MAX_ZOOM times the widest view. It pans up and
## down to keep them in view, within the art's top and bottom, over the strip between the HUD band
## and _floor_line (so under touch nothing is framed under the thumbs). It eases towards that view.
func _move_camera(size: Vector2, zoom: bool) -> void:
	var strip := _floor_line(size) - _bar_bottom
	var half_width := _half_w()
	# Once the match is over the view may go RESULT_REACH past a side (into the mirrored out zone),
	# so a winner celebrating at the edge is seen whole (final round).
	var reach := half_width + (RESULT_REACH if state != null and state.match_over else 0.0)
	var full_ppm := size.x / (2.0 * half_width)
	var target_ppm := full_ppm
	var half_h := strip / (2.0 * full_ppm)
	var target := Vector2(0.0, ART_BOTTOM + half_h) # the floor near the bottom
	var focus := _focus() if state != null else ([] as Array[Fighter])
	if not focus.is_empty():
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for f in focus:
			var at := Vector2(Fx.to_float(f.pos_x), Fx.to_float(f.pos_y))
			lo = lo.min(at)
			hi = hi.max(at)
		var top := hi.y + 3.0 # heads, labels and a jump's worth of sky
		var bottom := lo.y - 1.5
		if zoom:
			var w := maxf(hi.x - lo.x + 9.0, CAMERA_MIN_WIDTH)
			var h := maxf(top - bottom, CAMERA_MIN_HEIGHT)
			target_ppm = clampf(minf(size.x / w, strip / h), full_ppm, full_ppm * CAMERA_MAX_ZOOM)
		var half_w := size.x / (2.0 * target_ppm)
		half_h = strip / (2.0 * target_ppm)
		target.x = clampf((lo.x + hi.x) / 2.0, -reach + half_w, reach - half_w)
		# Keep the highest fighter's head in view before the lowest one's feet.
		var cy := top - half_h if top - bottom > 2.0 * half_h else (top + bottom) / 2.0
		target.y = clampf(cy, ART_BOTTOM + half_h, maxf(ART_BOTTOM + half_h, ART_TOP - half_h))
	_ease_zoom(target_ppm, target, true)
	if state != null and state.frame <= 1 and not state.match_over and zoom:
		# The opening: the whole arena first, then in on the fighters through READY? (after the
		# snap a new match makes in _ease_zoom).
		_cam_ppm = full_ppm
		_cam = Vector2(0.0, ART_BOTTOM + strip / (2.0 * full_ppm))
	# While easing (or after the window changed size), still never past the sides.
	_cam_ppm = clampf(_cam_ppm, full_ppm, full_ppm * CAMERA_MAX_ZOOM)
	var edge := maxf(0.0, reach - size.x / (2.0 * _cam_ppm))
	_cam.x = clampf(_cam.x, -edge, edge)
	_ppm = _cam_ppm
	_origin = Vector2(size.x * 0.5 - _cam.x * _ppm, _bar_bottom + strip * 0.5 + _cam.y * _ppm)


## Who the camera frames: the winner once the match is over; in a crowd, you and the fighters near
## you (the whole arena while you're out); otherwise everyone still in.
func _focus() -> Array[Fighter]:
	var out: Array[Fighter] = []
	var n := state.fighters.size()
	if state.match_over and state.winner_index >= 0 and state.winner_index < n and state.fighters[state.winner_index].is_active():
		out.append(state.fighters[state.winner_index])
		return out
	if n > 4 and you_index >= 0 and you_index < n:
		var me := state.fighters[you_index]
		if not me.is_active():
			return out
		var near := Fx.from_int(int(CAMERA_NEAR))
		for f in state.fighters:
			if f.is_active() and absi(f.pos_x - me.pos_x) <= near and absi(f.pos_y - me.pos_y) <= near:
				out.append(f)
		return out
	for f in state.fighters:
		if f.is_active():
			out.append(f)
	return out


# ---- effects ----

## What _watch_fx remembers of a fighter from the last frame: [josh, grounded, falls, active, x, y,
## action, weapon, kos, hit_count, air jumps left, facing, vel x, vel y, armor frames, bucket frames].
func _snap(f: Fighter) -> Array:
	return [f.josh, f.grounded, f.falls, f.is_active(), Fx.to_float(f.pos_x), Fx.to_float(f.pos_y), f.action, f.weapon, f.kos, f.hit_count,
		f.air_jumps_left, f.facing, Fx.to_float(f.vel_x), Fx.to_float(f.vel_y), f.armor_frames, f.bucket_frames,
		f.thrown_by, f.holding, f.held_by, f.grab_phase]


## Watches what changed since the last frame and starts the effects for it: a spark on every hit
## (the attacker's own, bigger for bigger hits, with a shake along the blow), dust for a jump, a
## run, a turn and a landing (more for a hard one, most for a fighter knocked into the floor), a
## ring for an air jump, streaks for a dodge, a burst and a line in the feed for a KO, the weapon's
## name when someone picks one up, a beam and a ring on respawn.
func _watch_fx() -> void:
	if state.frame == _seen_frame:
		return
	var n := state.fighters.size()
	var before := _seen_frame
	var fresh := _seen.size() != n or state.frame < _seen_frame or state.frame > _seen_frame + 10
	_seen_frame = state.frame
	if fresh:
		_seen.clear()
		for f in state.fighters:
			_seen.append(_snap(f))
		_crates_n = 0
		_last_ko_set = false
		if state.frame < 10:
			_fx.clear()
			_feed.clear()
			_specks.clear()
			_hud_hit.clear()
			_stock_lost.clear()
			_ko_scored.clear()
			_beat_done = false
			_last_ko_set = false
			_punch = 0.0
			_edge_red = 0.0
			# Everyone enters with a flash ring in their colour, so 15 arrivals are easy to tell apart.
			for i in n:
				var f := state.fighters[i]
				if f.is_active():
					_add_spawn(i, Fx.to_float(f.pos_x), Fx.to_float(f.pos_y), state.frame)
					if _is_you(i):
						_mark_you(Fx.to_float(f.pos_x), Fx.to_float(f.pos_y), START_FRAMES - state.frame)
		if state.match_over:
			_beat_done = true # first seen already finished: its last KO is long past
		return
	_watch_bursts()
	_watch_holes()
	var frames := maxi(1, state.frame - before)
	_watch_props(frames)
	# A crowd swing (a bat) that sweet-spots two or more on one frame: HOME RUN!, over the shouts.
	var crowd := 0
	var crowd_weapon := 0
	for i in n:
		var f := state.fighters[i]
		if f.is_active() and bool(_seen[i][3]) and f.hit_count != int(_seen[i][9]) and f.last_hit_sweet and _crowd_row(f.last_hit_weapon):
			crowd += 1
			crowd_weapon = f.last_hit_weapon
	if crowd >= 2:
		_home_run(crowd_weapon)
	if before < FIGHT_FRAME and state.frame >= FIGHT_FRAME and state.frame < FIGHT_FRAME + 8 and not state.match_over:
		_fight_hits()
	for i in n:
		var f := state.fighters[i]
		var s: Array = _seen[i]
		var x := Fx.to_float(f.pos_x)
		var y := Fx.to_float(f.pos_y)
		var active := f.is_active()
		var who := _character(i)
		var c: Color = _color_of(i)
		if active and bool(s[3]):
			var hurt := f.josh - int(s[0])
			var struck := f.hit_count != int(s[9])
			if hurt < 0 and f.weapon == WeaponTable.HEALTH_LEECH and f.action == Fighter.Action.ATTACK:
				# Draining with a Health Leech: the health it takes back, as one "+N" every third of a second.
				_leech_gain[i] = int(_leech_gain.get(i, 0)) - hurt
				if state.frame - int(_leech_at.get(i, -100)) >= 20:
					_add_damage(i, x, y, int(_leech_gain[i]), true, true)
					_leech_gain[i] = 0
					_leech_at[i] = state.frame
			if f.action == Fighter.Action.ATTACK and Weapons.row_of_move(f.move) == WeaponTable.JHAADU:
				# Every sweep of the Jhaadu raises a big cloud of dust, hit or miss.
				var sweep: int = WeaponTable.ROWS[WeaponTable.JHAADU][WeaponTable.C_S]
				if f.action_frame >= sweep and f.action_frame - frames < sweep:
					_sweep_dust(x, y)
			# Let go by a strongman's throw (special powers v1): their own burst where the hands were,
			# and a shake and streaks along the throw, in place of a blow's burst.
			var released := f.thrown_by != 0 and int(s[16]) == 0
			if released:
				_throw_fx(i, f, x, y)
			elif int(s[18]) > 0 and f.held_by == 0 and f.action != Fighter.Action.HITSTUN:
				_slip_fx(int(s[18]) - 1, x, y, c)
			if int(s[17]) == 0 and f.holding > 0 and f.holding <= n:
				_catch_fx(f, state.fighters[f.holding - 1])
			if hurt > 0:
				var by := f.last_hit_by - 1
				# A fist's hit keeps its fighter's own painted burst; a weapon's is the weapon's (below).
				if released:
					pass
				elif not struck or f.last_hit_weapon == Weapons.NONE:
					_add_fx("hit", x, y + 0.95, 14, _character(by) if by >= 0 and by != i else who, 1.0 + minf(hurt, 25.0) / 18.0)
				# A real blow (not a poison tick or the ring): the white flash, a shake along it, and
				# sparks flying the way it sends them. Three strengths: every blow shakes a little; a
				# solid one throws sparks; a heavy one flashes the screen and punches the camera in.
				if struck:
					_hit_at[i] = state.frame
					_hud_hit[i] = _draws
					var side := signf(Fx.to_float(f.vel_x))
					if side == 0.0 and by >= 0 and by < n:
						side = signf(x - Fx.to_float(state.fighters[by].pos_x))
					if side == 0.0:
						side = _struck_from(i, x, y)
					var speed := Vector2(Fx.to_float(f.vel_x), Fx.to_float(f.vel_y)).length()
					_shake_to(clampf(hurt * 0.6, 2.5, HIT_SHAKE_MOST), Vector2(side, -0.3))
					var spark_c := _color_of(by).lightened(0.55) if by >= 0 and by != i else Color("fff3c4")
					if by >= 0 and by < n and by != i and rules.rage_percent > 0 and Simulation.rage_multiplier(state.fighters[by].josh, rules) >= RAGE_SHOWS:
						spark_c = FLAME.lightened(0.25)
					var type := _kind_of_hit(i, f, x, y)
					_hit_kind[i] = type
					_hit_side[i] = side
					if not released:
						_push_impact(type, f.last_hit_weapon, x, y, side, 0.75 + minf(hurt, 30.0) / 34.0 + minf(speed, 0.5) * 0.8,
							spark_c, state.frame * 31 + i * 7, hurt >= HEAVY_HIT)
					if hurt >= SOLID_HIT and not released:
						_specks.burst(x, y + 0.95, 5 if hurt < HEAVY_HIT else 12, 0.12, 0.2 + minf(speed, 0.4) * 0.6, 0.35 if side > 0.0 else PI - 0.35, 0.7,
							12.0, 0.07, spark_c.lerp(Color.WHITE, 0.5), Particles.STREAK, 0.006, 0.9)
					if hurt >= HEAVY_HIT:
						_flash = 1.0
						add_camera_punch(0.05 + minf(hurt, 40.0) * 0.0012)
					# A blast's soot: a blackened face for a moment.
					if f.last_hit_weapon > 0 and WeaponInfo.impact(f.last_hit_weapon) == "blast":
						_soot[i] = _draws + SOOT_FRAMES
					_mark_hit(i, f, x, y, side, by)
				elif hurt >= 8:
					_shake_to(minf(HIT_SHAKE_MOST, hurt * 0.6), Vector2.ZERO)
				# The damage rising off them, and the health bar's pale part holding.
				_hp_hold[i] = HP_HOLD_FRAMES
				_add_damage(i, x, y, hurt, struck)
			# The bucket kicked off the head: CLANG!, and it spins away (the loose Balti is the real one).
			var clanged := struck and int(s[15]) > 0 and f.bucket_frames == 0
			if clanged:
				_clang(i, x, y)
			# A sweet spot shouts its name over the fighter it landed on (not under a HOME RUN! or a CLANG!).
			elif struck and f.last_hit_sweet and WeaponInfo.shout(f.last_hit_weapon) != "" and not (crowd >= 2 and _crowd_row(f.last_hit_weapon)):
				_push_fx({"kind": "word", "x": x, "y": y + 2.6, "age": 0, "life": 60, "text": WeaponInfo.shout(f.last_hit_weapon), "color": Color("ff5a4f"), "size": SHOUT_SIZE})
				_shake_to(SHOUT_SHAKE, Vector2.ZERO)
				add_camera_punch(0.03)
			# Guts pays out: the health it gives back, in green, with a gold ring and sparks rising.
			if f.armor_frames > 0 and int(s[14]) == 0 and f.guts_used:
				var healed := int(s[0]) - f.josh
				if healed > 0:
					_add_damage(i, x, y, healed, true, true)
				_push_fx({"kind": "ring", "x": x, "y": y + 0.9, "age": 0, "life": 22, "color": GOLD, "size": 1.6})
				_specks.burst(x, y + 0.4, 12, 0.04, 0.11, PI / 2.0, 0.6, 30.0, 0.09, GOLD.lightened(0.3), Particles.DOT, -0.001, 0.96)
				_shake_to(4.0, Vector2.ZERO)
			_watch_moves(i, f, s, x, y, who, c, _speed_of(f, s, x, y, frames), f.vel_x == 0 and f.vel_y == 0)
			if f.weapon != Weapons.NONE and f.weapon != int(s[7]) and f.action != Fighter.Action.ATTACK:
				_push_fx({"kind": "word", "x": x, "y": y + 2.3, "age": 0, "life": 50, "text": WeaponInfo.name(f.weapon).to_upper() + "!", "color": GOLD, "size": 1.0})
			# Rage running high: embers rise off them.
			if rules.rage_percent > 0 and (state.frame + i * 3) % 4 == 0 and Simulation.rage_multiplier(f.josh, rules) >= RAGE_EMBERS:
				_specks.emit(x + _specks.rand_range(-0.4, 0.4), y + _specks.rand_range(0.1, 1.2), _specks.rand_range(-0.01, 0.01), _specks.rand_range(0.03, 0.06),
					24.0, 0.07, FLAME.lerp(GOLD, _specks.rand()), Particles.DOT, -0.0005, 0.98)
		elif active and not bool(s[3]):
			# A respawn: the ring, a beam of their colour coming down, and sparkles.
			_soot.erase(i)
			_arrows.erase(i)
			_eye.erase(i)
			_saw.erase(i)
			_add_spawn(i, x, y, 0)
			_push_fx({"kind": "beam", "x": x, "y": y, "age": 0, "life": 20, "color": c, "size": 1.0})
			_specks.burst(x, y + 1.0, 10, 0.03, 0.1, PI / 2.0, PI, 26.0, 0.08, c.lightened(0.5), Particles.DOT, 0.0, 0.94)
			if _is_you(i):
				_mark_you(x, y, RESPAWN_MARK_FRAMES)
		if f.falls > int(s[2]):
			var killer := -1
			for j in n:
				if j != i and state.fighters[j].kos > int(_seen[j][8]):
					killer = j
			# With two, a blow nobody was credited for was still the other's: the sparks are theirs,
			# but not the KO in the feed or on their counter.
			_knocked_out(i, killer, float(s[4]), float(s[5]), int(s[0]), c, 1 - i if killer < 0 and n == 2 else killer)
			_feed.append({"killer": killer, "victim": i, "age": 0})
			if _feed.size() > 4:
				_feed.pop_front()
	_ease_health(n)
	for i in n:
		var f := state.fighters[i]
		var s: Array = _seen[i]
		var v := _speed_of(f, s, Fx.to_float(f.pos_x), Fx.to_float(f.pos_y), frames) if f.is_active() else Vector2.ZERO
		s[0] = f.josh
		s[1] = f.grounded
		s[2] = f.falls
		s[3] = f.is_active()
		if f.is_active():
			s[4] = Fx.to_float(f.pos_x)
			s[5] = Fx.to_float(f.pos_y)
		s[6] = f.action
		s[7] = f.weapon
		s[8] = f.kos
		s[9] = f.hit_count
		s[10] = f.air_jumps_left
		s[11] = f.facing
		s[12] = v.x
		s[13] = v.y
		s[14] = f.armor_frames
		s[15] = f.bucket_frames
		s[16] = f.thrown_by
		s[17] = f.holding
		s[18] = f.held_by
		s[19] = f.grab_phase


## A fighter's speed, metres a frame: the sim's own, or where the state carries none (a room's
## frames don't) the view's measure from where it stood `frames` ago (s: what was seen then).
## Nothing for a jump no fighter makes by moving (a respawn, a blink).
func _speed_of(f: Fighter, s: Array, x: float, y: float, frames: int) -> Vector2:
	if f.vel_x != 0 or f.vel_y != 0:
		return Vector2(Fx.to_float(f.vel_x), Fx.to_float(f.vel_y))
	if not bool(s[3]):
		return Vector2.ZERO
	var v := Vector2(x - float(s[4]), y - float(s[5])) / maxi(1, frames)
	return v if v.length_squared() < 2.25 else Vector2.ZERO


## Who most likely struck fighter i at (x, y) metres when the state doesn't say (a room's frames):
## the nearest fighter whose attack has connected, or -1.
func _struck_by(i: int, x: float, y: float) -> int:
	var best := 36.0 # within 6 m
	var who := -1
	for j in state.fighters.size():
		var o := state.fighters[j]
		if j == i or not o.attack_connected or not o.is_active() or Simulation.allies(rules, i, j):
			continue
		var d := Vector2(x - Fx.to_float(o.pos_x), y - Fx.to_float(o.pos_y))
		if d.length_squared() < best:
			best = d.length_squared()
			who = j
	return who


## The way (+1 right, -1 left) a blow sends fighter i at (x, y) metres when the state says neither
## how fast it flies nor who hit it: away from whoever most likely did, or else back from the way it
## faces.
func _struck_from(i: int, x: float, y: float) -> float:
	var by := _struck_by(i, x, y)
	var side := signf(x - Fx.to_float(state.fighters[by].pos_x)) if by >= 0 else 0.0
	if side == 0.0:
		side = -1.0 if state.fighters[i].facing > 0 else 1.0
	return side


## What kind of hit fighter i has just taken (HitReact.TYPES): the weapon's own, or for fists by the
## move that landed. A hazard's is a slam.
func _kind_of_hit(i: int, f: Fighter, x: float, y: float) -> String:
	if f.last_hit_weapon != Weapons.NONE:
		var type := WeaponInfo.impact(f.last_hit_weapon)
		return type if type != "" else HitReact.DEFAULT
	var by := f.last_hit_by - 1
	if by < 0 or by >= state.fighters.size() or by == i:
		by = _struck_by(i, x, y)
	if by >= 0:
		match state.fighters[by].move:
			MoveData.Id.JAB:
				return "pop"
			MoveData.Id.UP_HEAVY:
				return "uppercut"
			MoveData.Id.GROUND_SLAM:
				return "crush"
	return HitReact.DEFAULT


## Speeds (metres a frame) from which running raises dust and a turn skids.
const RUN_DUST := 0.08
const SKID_SPEED := 0.09


## The ground under a moving fighter (s: what the last frame showed of it): dust on take-off, every
## few steps of a run and on a sharp turn; a ring under an air jump; streaks behind a dodge; dust on
## landing, more for a hard one, and a crash for one knocked into the floor. `vel` is its speed
## now (_speed_of); `measured` when the state carries no speeds or air jumps (a room's frames), and
## an air jump is then told by a sudden push upwards in the air.
func _watch_moves(i: int, f: Fighter, s: Array, x: float, y: float, who: String, c: Color, vel: Vector2, measured: bool) -> void:
	var was_grounded := bool(s[1])
	var stunned := f.action == Fighter.Action.HITSTUN
	if f.grounded and not was_grounded:
		var fall := -float(s[13])
		if stunned:
			# Knocked into the floor: the hardest landing there is.
			_add_fx("landing", x, y, 18, who, 1.6)
			_dust(x, y, 12, 0.13, 0.05, 0.2)
			_shake_to(6.0, Vector2(0.0, 1.0))
		else:
			_add_fx("landing", x, y, 16, who, 1.0)
			if fall > FighterPainter.HARD_LANDING:
				_dust(x, y, 8, 0.11, 0.03, 0.17)
			else:
				_dust(x, y, 4, 0.06, 0.015, 0.13)
	elif not f.grounded and was_grounded and not stunned and vel.y > 0.05:
		_dust(x, float(s[5]), 6, 0.07, 0.03, 0.14) # a jump: a puff where they left the ground
	elif not f.grounded and not was_grounded and not stunned and (f.air_jumps_left < int(s[10])
			or (measured and f.action == Fighter.Action.IDLE and vel.y > 0.05 and vel.y - float(s[13]) > 0.08)):
		# An air jump: a ring under the feet and a few specks pushed down.
		_push_fx({"kind": "airjump", "x": x, "y": y, "age": 0, "life": 14, "color": c.lightened(0.6), "size": 1.0})
		_specks.burst(x, y, 5, 0.04, 0.1, -PI / 2.0, 0.7, 12.0, 0.1, Color(1, 1, 1, 0.6), Particles.ROUND, 0.0, 0.9)
	elif f.grounded and was_grounded and f.action == Fighter.Action.IDLE:
		var dx := x - float(s[4])
		if f.facing != int(s[11]) and absf(float(s[12])) > SKID_SPEED:
			# A sharp turn at speed: dust thrown the way they were going.
			var way := signf(float(s[12]))
			for k in 5:
				_specks.emit(x + way * 0.2, y + 0.06, way * _specks.rand_range(0.05, 0.13), _specks.rand_range(0.005, 0.03), _specks.rand_range(12.0, 18.0),
					_specks.rand_range(0.1, 0.17), Color(_dust_c, 0.6), Particles.ROUND, 0.0, 0.9, 0.006)
		elif absf(dx) > RUN_DUST and (state.frame + i * 5) % 7 == 0:
			_specks.emit(x - signf(dx) * 0.3, y + 0.06, -signf(dx) * _specks.rand_range(0.01, 0.04), _specks.rand_range(0.01, 0.03), 14.0,
				_specks.rand_range(0.09, 0.15), Color(_dust_c, 0.5), Particles.ROUND, 0.0, 0.92, 0.006)
	if f.action == Fighter.Action.DODGE and int(s[6]) != Fighter.Action.DODGE:
		_add_fx("dodge", x, y + 0.9, 16, who, 1.0)
		# Streaks left behind a dash; a spot dodge gets a quick ring.
		var dash := signf(vel.x) if absf(vel.x) > 0.02 else 0.0
		if dash != 0.0:
			for k in 7:
				_specks.emit(x - dash * 0.2, y + 0.25 + 0.22 * k, -dash * _specks.rand_range(0.1, 0.28), 0.0, _specks.rand_range(8.0, 13.0),
					0.06, Color(c.lightened(0.65), 0.8), Particles.STREAK, 0.0, 0.82)
			if f.grounded:
				_dust(x, y, 3, 0.05, 0.01, 0.12)
		else:
			_push_fx({"kind": "ring", "x": x, "y": y + 0.9, "age": 0, "life": 12, "color": Color(1, 1, 1, 0.8), "size": 0.9})


## n puffs of dust at a fighter's feet (metres), fanned to both sides at up to `speed`.
func _dust(x: float, y: float, n: int, speed: float, up: float, puff: float) -> void:
	for k in n:
		var way := 1.0 if k % 2 == 0 else -1.0
		if not _specks.emit(x + way * 0.15, y + 0.06, way * _specks.rand_range(speed * 0.35, speed), _specks.rand_range(0.0, up), _specks.rand_range(13.0, 21.0),
				puff * _specks.rand_range(0.7, 1.3), Color(_dust_c, 0.62), Particles.ROUND, 0.0, 0.9, 0.006):
			return


# ---- Owner pass v2: what weapons leave on fighters (drawing only) ----

## A Jhaadu's sweep: a low cloud of dust rolling out to both sides (its swing hits both sides),
## at a fighter's feet at (x, y) metres. Fourteen puffs that grow as they slow.
func _sweep_dust(x: float, y: float) -> void:
	for k in 14:
		var way := 1.0 if k % 2 == 0 else -1.0
		var out := _specks.rand_range(0.04, 0.11)
		if not _specks.emit(x + way * _specks.rand_range(0.2, 1.6), y + _specks.rand_range(0.05, 0.5), way * out, _specks.rand_range(0.005, 0.025),
				_specks.rand_range(30.0, 46.0), _specks.rand_range(0.25, 0.45), Color(_dust_c, 0.5), Particles.ROUND, 0.0, 0.93, 0.01):
			return


## What a blow from fighter `by` with its weapon leaves on fighter i (feet at x, y metres; sent to
## `side`): arrows stuck in them, a swollen eye, the chainsaw's sparks, sawdust and torn cloth
## (never blood), the plank's splinters (and its snap on its last swing), snowflakes, the leech's
## orbs, the thunder wave's bolt.
func _mark_hit(i: int, f: Fighter, x: float, y: float, side: float, by: int) -> void:
	var w := f.last_hit_weapon
	var mid := y + 0.95
	match w:
		WeaponTable.BOW:
			var list: Array = _arrows.get(i, [])
			if list.size() >= MOST_ARROWS * 3:
				list = list.slice(3) # the oldest falls out
			list.append_array([_draws + ARROW_DRAWS, state.frame * 13 + i * 7 + list.size(), 1 if side >= 0.0 else -1])
			_arrows[i] = list
		WeaponTable.BOXING_GLOVES:
			_eye[i] = _draws + EYE_DRAWS
		WeaponTable.CHAINSAW:
			_saw[i] = _draws + SAW_DRAWS
			_specks.burst(x - side * 0.25, mid, 4, 0.12, 0.24, PI / 2.0 + side * 0.9, 0.9, 10.0, 0.05, SPARK, Particles.STREAK, 0.004, 0.9)
			_specks.burst(x - side * 0.2, mid, 4, 0.03, 0.08, PI / 2.0, 1.3, 26.0, 0.06, SAWDUST, Particles.DOT, 0.006, 0.95)
			_specks.burst(x, mid + 0.2, 2, 0.04, 0.09, PI / 2.0 + side * 0.5, 0.8, 30.0, 0.09, _color_of(i).lightened(0.15), Particles.SHARD, 0.005, 0.95)
		WeaponTable.PLANK:
			_specks.burst(x - side * 0.25, mid, 6, 0.06, 0.15, PI / 2.0 + side * 0.6, 0.9, 22.0, 0.07, SPLINTER, Particles.SHARD, 0.008, 0.95)
			var snapped := by >= 0 and by < state.fighters.size() and state.fighters[by].weapon == WeaponTable.PLANK \
				and state.fighters[by].weapon_supply <= 0
			if snapped:
				# Its last swing: it snaps in two. The far half spins away, with a spray of splinters.
				var hx := Fx.to_float(state.fighters[by].pos_x) + 1.0 * state.fighters[by].facing
				_specks.burst(hx, mid + 0.3, 12, 0.08, 0.2, PI / 2.0, 1.2, 30.0, 0.09, SPLINTER, Particles.SHARD, 0.008, 0.95, 0.0, true)
				_specks.emit(hx, mid + 0.4, 0.1 * state.fighters[by].facing, 0.14, 40.0, 0.5, SPLINTER.darkened(0.2), Particles.SHARD, 0.01, 0.98, 0.0, true)
				_push_fx({"kind": "word", "x": hx, "y": mid + 1.4, "age": 0, "life": 40, "text": "CRACK!", "color": SPLINTER.lightened(0.2), "size": 1.0})
		WeaponTable.SNOWBALLS:
			_specks.burst(x, mid + 0.2, 8, 0.02, 0.07, PI / 2.0, PI, 34.0, 0.06, SNOW, Particles.DOT, 0.0015, 0.95)
		WeaponTable.HEALTH_LEECH:
			if by >= 0 and by < state.fighters.size() and by != i:
				_push_fx({"kind": "leech", "x": x, "y": mid, "age": 0, "life": 26, "to": by, "seed": state.frame + i})
		WeaponTable.THUNDER_HAMMER:
			# The wave (not the swing): a bolt comes down on them.
			for p in state.props:
				if p.kind == Weapons.PROP_SHOT and p.weapon == WeaponTable.THUNDER_WAVE and absf(Fx.to_float(p.pos_x) - x) < 2.0:
					_push_fx({"kind": "bolt", "x": x, "y": y, "age": 0, "life": 14, "seed": state.frame * 7 + i})
					_flash = maxf(_flash, 0.5)
					break


## The stuck-arrow strip's shaft runs from its point (the anchor) up and to the left: this angle.
const ARROW_ART_SHAFT := -2.04


## Marks drawn over a painted fighter: the arrows stuck in them, wobbling, and a swollen eye.
func _draw_marks(painter: FighterPainter, f: Fighter, i: int, px: float, body: Vector2) -> void:
	var list: Array = _arrows.get(i, [])
	if not list.is_empty():
		var mid := body + Vector2(0.0, -88.0 * px)
		var w := maxf(2.0, 6.0 * px)
		var arrow_w := FxSprites.metres("stuck-arrow") * ART_PX_PER_M * px
		var k := 0
		while k < list.size():
			var left := int(list[k]) - _draws
			if left <= 0:
				k += 3
				continue
			var seed := int(list[k + 1])
			var out := float(-int(list[k + 2])) # the shaft sticks out back the way it came
			var fade := clampf(left / 20.0, 0.0, 1.0)
			var since := ARROW_DRAWS - left
			var wob := 0.35 * sin(since * 0.9 + seed) * exp(-since / 14.0) + 0.04 * sin(since * 0.2 + seed)
			# Low on the belly, under the mouth, on the side it came from: never in the face.
			var tip := mid + Vector2(out * (18.0 + _rand01(seed, 1) * 22.0), 48.0 + _rand01(seed, 2) * 14.0) * px
			var a := (-0.25 + 0.5 * _rand01(seed, 3)) + wob
			var dir := Vector2(cos(a) * out, sin(a))
			# fx strip: the arrow, its hidden point at the tip, turned so its shaft runs out along dir.
			if _fx_sprite("stuck-arrow", 0, tip, arrow_w, 1.0, dir.angle() - ARROW_ART_SHAFT, fade):
				k += 3
				continue
			var tail := tip + dir * 95.0 * px
			draw_line(tip, tail, Color(OUTLINE, 0.75 * fade), w * 1.8)
			draw_line(tip, tail, Color(ARROW.lightened(0.25), fade), w)
			var back := Vector2(-dir.y, dir.x) * 12.0 * px
			draw_line(tail, tail - dir * 22.0 * px + back, Color(1.0, 0.3, 0.3, fade), w)
			draw_line(tail, tail - dir * 22.0 * px - back, Color(1, 1, 1, fade), w)
			k += 3
	if int(_eye.get(i, 0)) > _draws and painter.head_valid:
		var left := int(_eye[i]) - _draws
		var puff := 1.0 + 0.08 * sin(_draws * 0.25)
		var eye := painter.head_position + Vector2(36.0 * f.facing * px, -4.0 * px)
		var shrink := clampf(left / 30.0, 0.0, 1.0)
		# fx strip: the swollen eye, centred on it, going down as it wears off.
		if _fx_sprite("shiner", 0, eye, FxSprites.metres("shiner") * ART_PX_PER_M * px * puff * shrink, float(f.facing)):
			return
		var r := 15.0 * px * puff * shrink
		DiscArt.fill(self, eye, r * 1.25, Color(SWOLLEN.darkened(0.35), 0.9))
		DiscArt.fill(self, eye, r, SWOLLEN)
		DiscArt.fill(self, eye + Vector2(-0.3, -0.35) * r, r * 0.3, Color(1, 1, 1, 0.6))
		draw_line(eye + Vector2(-r * 0.7, 0.1 * r), eye + Vector2(r * 0.7, 0.1 * r), Color(0.15, 0.05, 0.15), maxf(1.5, 3.0 * px))


## Burning all over from the Flamethrower: flames up the whole body and a glow, not just a few at
## the feet. The triangle is one reused array.
func _draw_whole_burn(body: Rect2, tick: float, k: float) -> void:
	_soft(body.get_center(), body.size.x * 0.85, Color(1.0, 0.45, 0.1, 0.35))
	# fx strip: a ring of flame round the whole body, open in the middle so the face shows (drawn
	# FLAME_ART_GROW over its own size, so the opening is round the face and not the feet).
	if _fx_sprite("flame-loop", int(tick) / 2 % 4, Vector2(body.get_center().x, body.end.y), _fx_on_body("flame-loop", body) * FLAME_ART_GROW):
		return
	for n in 8:
		var t := fmod(tick / 20.0 + n * 0.37, 1.0)
		var x := body.position.x + body.size.x * (0.12 + 0.76 * fmod(n * 0.61, 1.0))
		var y := body.end.y - body.size.y * (0.1 + 0.75 * t)
		var h := (16.0 + 6.0 * sin(tick * 0.7 + n)) * k * (1.0 - t * 0.6)
		_tri[0] = Vector2(x - h * 0.5, y)
		_tri[1] = Vector2(x + h * 0.15 * sin(tick * 0.5 + n), y - h * 1.9)
		_tri[2] = Vector2(x + h * 0.5, y)
		draw_colored_polygon(_tri, Color(FLAME, 0.85 * (1.0 - t * 0.5)))
		_tri[0] = Vector2(x - h * 0.25, y)
		_tri[1] = Vector2(x, y - h * 1.1)
		_tri[2] = Vector2(x + h * 0.25, y)
		draw_colored_polygon(_tri, Color(1.0, 0.92, 0.4, 0.9 * (1.0 - t * 0.5)))


## Bound by a Chakram: the ring clamped round the middle, its back half behind, a glint running round.
## With the fx strip, its front half here; a painted fighter's back half is drawn behind them
## (_draw_behind: _draw_chakram_back), and a plain one's here too.
func _draw_chakram_ring(body: Rect2, tick: float, k: float, painted := false) -> void:
	var at := Vector2(body.get_center().x, body.position.y + body.size.y * 0.55)
	var r := body.size.x * 0.62
	var squeeze := 1.0 + 0.04 * sin(tick * 0.8)
	var art := _fx_on_body("chakram-clamp", body)
	if FxSprites.has("chakram-clamp"):
		if not painted:
			_fx_sprite("chakram-clamp", 0, at, art, 1.0, 0.0, 1.0, Vector2(squeeze, 1.0))
		_fx_sprite("chakram-clamp", 1, at, art, 1.0, 0.0, 1.0, Vector2(squeeze, 1.0))
		return
	draw_set_transform(at, 0.0, Vector2(squeeze, 0.32))
	draw_arc(Vector2.ZERO, r, PI, TAU, 20, Color(0.55, 0.5, 0.35, 0.9), 7.0 * k, true)
	draw_arc(Vector2.ZERO, r, 0.0, PI, 20, OUTLINE, 11.0 * k, true)
	draw_arc(Vector2.ZERO, r, 0.0, PI, 20, Color("e8c45a"), 7.0 * k, true)
	var g := fmod(tick * 0.12, TAU)
	DiscArt.fill(self, Vector2.from_angle(g) * r, 4.0 * k, Color(1, 1, 1, 0.9 if sin(g) > 0.0 else 0.35))
	draw_set_transform_matrix(Transform2D.IDENTITY)


## Stunned by a snowball: snowflakes going round the head instead of sparks.
func _draw_snowflakes(body: Rect2, tick: float, k: float) -> void:
	if _fx_sprite("snowflakes", int(tick) / 2 % 4, Vector2(body.get_center().x, body.position.y), _fx_on_body("snowflakes", body)):
		return
	for n in 4:
		var a := tick * 0.12 + n * TAU / 4.0
		var c := Vector2(body.get_center().x, body.position.y) + Vector2(cos(a) * body.size.x * 0.75, sin(a) * 8.0 * k - 6.0 * k)
		var r := (7.0 + 2.0 * sin(a)) * k
		for arm in 3:
			var d := Vector2.from_angle(arm * PI / 3.0 + tick * 0.05) * r
			draw_line(c - d, c + d, SNOW, 2.0 * k)
		DiscArt.fill(self, c, 2.0 * k, Color(0.75, 0.9, 1.0))


## Under someone the Sledgehammer flattened: a dent and cracks in the floor (drawn behind them).
func _draw_floor_crack(feet: Vector2, px: float) -> void:
	if _fx_sprite("floor-crack", 0, feet, FxSprites.metres("floor-crack") * ART_PX_PER_M * px):
		return
	draw_set_transform(feet, 0.0, Vector2(1.0, 0.25))
	DiscArt.fill(self, Vector2.ZERO, 110.0 * px, Color(0.05, 0.04, 0.06, 0.45))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var w := maxf(1.5, 4.0 * px)
	for n in 6:
		var side := -1.0 if n % 2 == 0 else 1.0
		var a := Vector2(side * (30.0 + 18.0 * n) * px, (n % 3 - 1) * 4.0 * px)
		var b := a + Vector2(side * 45.0 * px, ((n * 7) % 5 - 2) * 5.0 * px)
		var c := b + Vector2(side * 30.0 * px, ((n * 3) % 5 - 2) * 4.0 * px)
		draw_line(feet + Vector2(side * 12.0 * px, 0.0), feet + a, Color(0.08, 0.06, 0.08, 0.85), w)
		draw_line(feet + a, feet + b, Color(0.08, 0.06, 0.08, 0.8), w)
		draw_line(feet + b, feet + c, Color(0.08, 0.06, 0.08, 0.6), w * 0.7)


## One piece of a Tiffin toss: a different food for each piece (a roti, a laddoo, a samosa, a
## jalebi, an idli), spinning.
func _draw_food(centre: Vector2, kind: int, tick: float, dir: int) -> void:
	var turn := tick * 0.35 * dir
	if _fx_sprite("tiffin-food", kind % 5, centre, _fx_px("tiffin-food"), 1.0, turn): # the same five, in the same order
		return
	var r := maxf(6.0, _ppm * 0.17)
	match kind % 5:
		0: # a roti: a flat round with brown spots
			draw_set_transform(centre, turn, Vector2(1.0, 0.7))
			DiscArt.fill(self, Vector2.ZERO, r * 1.2, OUTLINE)
			DiscArt.fill(self, Vector2.ZERO, r * 1.05, Color("e8c48a"))
			for n in 3:
				DiscArt.fill(self, Vector2.from_angle(n * 2.1) * r * 0.5, r * 0.18, Color("9a6a32"))
			draw_set_transform_matrix(Transform2D.IDENTITY)
		1: # a laddoo: an orange ball with dots
			DiscArt.fill(self, centre, r * 0.95, OUTLINE)
			DiscArt.fill(self, centre, r * 0.8, Color("ffa62b"))
			for n in 4:
				DiscArt.fill(self, centre + Vector2.from_angle(turn + n * 1.6) * r * 0.4, r * 0.1, Color("fff0a0"))
		2: # a samosa: a golden triangle
			for n in 3:
				_tri[n] = centre + Vector2.from_angle(turn + n * TAU / 3.0) * r * 1.2
			draw_colored_polygon(_tri, Color("d99a3a"))
			for n in 3:
				draw_line(_tri[n], _tri[(n + 1) % 3], OUTLINE, maxf(1.5, r * 0.15))
		3: # a jalebi: an orange swirl
			draw_arc(centre, r * 0.9, turn, turn + TAU * 0.85, 12, OUTLINE, r * 0.5)
			draw_arc(centre, r * 0.9, turn, turn + TAU * 0.85, 12, Color("ff8c1a"), r * 0.32)
			draw_arc(centre, r * 0.4, turn + PI, turn + PI + TAU * 0.7, 8, Color("ff8c1a"), r * 0.3)
		_: # an idli: a white dome
			draw_set_transform(centre, turn * 0.3, Vector2(1.0, 0.75))
			DiscArt.fill(self, Vector2.ZERO, r * 1.1, OUTLINE)
			DiscArt.fill(self, Vector2.ZERO, r * 0.95, Color("f4f1e6"))
			draw_set_transform_matrix(Transform2D.IDENTITY)


## The Cannon's ball: a big iron ball the size of its box, a shine, and smoke puffing behind. With
## the fx strips: the ball, and for its first CANNON_SMOKE_FRAMES a blast of smoke at the muzzle,
## where it was fired from (worked back from its flight so far: nothing kept between frames).
const CANNON_SMOKE_FRAMES := 8


func _draw_cannonball(p: Prop, r: Rect2, centre: Vector2, dir: int) -> void:
	if p.age < CANNON_SMOKE_FRAMES and FxSprites.has("cannon-smoke"):
		var row := WeaponTable.ROWS[Weapons.shot_row(p)]
		var t := float(p.age)
		var back := Vector2(Fx.to_float(p.vel_x) * t, -(Fx.to_float(p.vel_y) * t + 0.5 * Fx.to_float(row[WeaponTable.C_GRAV]) * t * t)) * _ppm
		_fx_sprite("cannon-smoke", FxSprites.frame_at("cannon-smoke", p.age), centre - back, _fx_px("cannon-smoke"), dir)
	if _fx_sprite("cannonball", 0, centre, r.size.x):
		return
	var rad := r.size.x * 0.5
	for n in 3:
		var back := centre - Vector2(dir * rad * (1.3 + 0.9 * n), -rad * 0.1 * n)
		DiscArt.fill(self, back, rad * (0.55 + 0.15 * n), Color(0.6, 0.6, 0.62, 0.35 - 0.1 * n))
	DiscArt.fill(self, centre, rad + maxf(1.5, _ppm * 0.04), OUTLINE)
	DiscArt.fill(self, centre, rad, IRON)
	DiscArt.fill(self, centre + Vector2(-0.35, -0.35) * rad, rad * 0.28, Color(1, 1, 1, 0.35))


const FLAME_ART_GROW := 1.3
const RAY_WARM := Color("ffb43a") # the Ray Gun's beam and glow with the warm fx strips
const BOLT_ART_STRETCH := 2.5 # the lightning strip (about 3 m) drawn about 7.5 m tall


## The Ray Gun's blast: while it charges (its 1 s startup), a ball of light swelling at the muzzle
## with specks drawn into it and a flickering line where it will fire; then a thick straight laser
## to the end of its 14 m box (through everyone), fading.
func _draw_ray_gun(f: Fighter, m: MoveData, muzzle: Vector2, far: Vector2) -> void:
	var k := _ppm / 50.0
	# With the fx strips the Ray Gun is warm (yellow and orange), the Freeze Ray's icy blue its own.
	var art := FxSprites.has("raygun-charge")
	var beam := RAY_WARM if art else BOLT
	if f.action_frame < m.startup:
		var c := float(f.action_frame) / m.startup
		_light(muzzle, _ppm * (0.4 + 1.2 * c), Color(beam, 0.35 + 0.4 * c))
		if art:
			# The build-up at the muzzle, holding its last frame until it fires.
			_fx_sprite("raygun-charge", mini(3, int(4.0 * c)), muzzle, _fx_px("raygun-charge"), float(f.facing))
			if c > 0.7 and f.action_frame % 4 < 2:
				draw_line(muzzle, far, Color(beam, 0.25 * c), maxf(1.5, _ppm * 0.03))
			return
		DiscArt.fill(self, muzzle, _ppm * (0.06 + 0.26 * c), Color(BOLT, 0.8))
		DiscArt.fill(self, muzzle, _ppm * (0.03 + 0.14 * c), Color.WHITE)
		for n in 6:
			var t := fmod(state.frame / 14.0 + n / 6.0, 1.0)
			var at := muzzle + Vector2.from_angle(n * TAU / 6.0 + state.frame * 0.05) * _ppm * 1.1 * (1.0 - t)
			DiscArt.fill(self, at, maxf(1.5, 3.0 * k * t + k), Color(BOLT.lightened(0.4), 0.9 * t))
		if c > 0.7 and f.action_frame % 4 < 2:
			draw_line(muzzle, far, Color(BOLT, 0.25 * c), maxf(1.5, _ppm * 0.03))
		return
	var age := f.action_frame - m.startup
	var lasts := m.active + FLASH_FRAMES + 6
	if age >= lasts:
		return
	var fade := 1.0 - float(age) / lasts
	var thick := _ppm * (0.5 + 0.08 * sin(state.frame * 1.7)) * (0.4 + 0.6 * fade)
	draw_line(muzzle, far, Color(beam, 0.35 * fade), thick * 1.8)
	draw_line(muzzle, far, Color(beam, 0.8 * fade), thick)
	draw_line(muzzle, far, Color(1, 1, 1, fade), thick * 0.35)
	for n in 5: # bright knots running down the beam
		var t := fmod(state.frame / 6.0 + n / 5.0, 1.0)
		DiscArt.fill(self, muzzle.lerp(far, t), thick * 0.45, Color(1, 1, 1, 0.6 * fade))
	DiscArt.fill(self, muzzle, thick * 0.9, Color(1, 1, 1, 0.9 * fade))
	# The beam's end (fx strip), as thick as the beam, else a bright dot.
	if not _fx_sprite("raygun-beam-cap", 0, far, _fx_px("raygun-beam-cap") * maxf(0.6, thick * 1.8 / (_ppm * 0.8)), float(f.facing), 0.0, fade):
		DiscArt.fill(self, far, thick * 0.7, Color(beam.lightened(0.5), 0.8 * fade))


## A plank that has snapped on its last swing: only its handle half, with a jagged broken end.
func _draw_broken_plank(at: Vector2, length: float, angle: float, facing: int, alpha: float, turn: float) -> void:
	# fx strip: the handle half with its jagged end, pinned at the grip (0.68 of the whole plank's length).
	if _fx_sprite("plank-broken", 0, at, length * 0.68 * _ppm, float(facing), angle * facing + turn, alpha):
		return
	var art := _art_of(WeaponTable.PLANK)
	var tex := ArtLibrary.weapon_texture(art)
	if tex == null:
		return
	var k := length * _ppm / tex.get_width()
	var size := Vector2(tex.get_size())
	var grip := ArtLibrary.weapon_grip(art) * size
	var w := size.x * 0.5
	draw_set_transform(at, angle * facing + turn, Vector2(k * facing, k))
	draw_texture_rect_region(tex, Rect2(-grip, Vector2(w, size.y)), Rect2(Vector2.ZERO, Vector2(w, size.y)), Color(1, 1, 1, alpha))
	if _zig.size() != 7:
		_zig.resize(7)
	for n in 7:
		_zig[n] = Vector2(-grip.x + w + (size.x * 0.06 if n % 2 == 0 else -size.x * 0.03), -grip.y + size.y * (0.2 + 0.6 * n / 6.0))
	draw_polyline(_zig, Color(SPLINTER.darkened(0.4), alpha), maxf(2.0, size.y * 0.08))
	draw_set_transform_matrix(Transform2D.IDENTITY)


## A Health Leech's drain: glowing orbs (green and pink, never red) flowing from the victim to the
## wielder's hand, wherever the wielder has moved to.
func _draw_leech_fx(fx: Dictionary, at: Vector2, t: float) -> void:
	var to := int(fx["to"])
	if to < 0 or to >= state.fighters.size() or not state.fighters[to].is_active():
		return
	var w := state.fighters[to]
	var hand := _screen_point(w.pos_x + Fx.ratio(45, 100) * w.facing, w.pos_y + Fx.ONE)
	var seed := int(fx["seed"])
	for n in 3:
		var u := clampf(t * 1.3 - n * 0.14, 0.0, 1.0)
		if u <= 0.0 or u >= 1.0:
			continue
		var p := at.lerp(hand, ease_in(u)) + Vector2(0.0, -sin(u * PI) * _ppm * (0.5 + 0.3 * _rand01(seed, n)))
		var c := ORB_GREEN if (seed + n) % 2 == 0 else ORB_PINK
		_light(p, _ppm * 0.35, Color(c, 0.45))
		DiscArt.fill(self, p, _ppm * 0.11, c)
		DiscArt.fill(self, p, _ppm * 0.05, Color.WHITE)


## The thunder wave's bolt: a jagged line from high above down onto the fighter, white inside,
## changing shape on twos, with a flash where it lands.
func _draw_bolt_fx(fx: Dictionary, at: Vector2, t: float) -> void:
	# fx strip: the bolt striking from above, stretched to come from high up (BOLT_ART_STRETCH), its
	# last frame holding and fading.
	if FxSprites.has("lightning-bolt"):
		var gone := 1.0 - clampf((t - 0.5) / 0.5, 0.0, 1.0)
		_fx_sprite("lightning-bolt", FxSprites.frame_at("lightning-bolt", int(fx["age"])), at, _fx_px("lightning-bolt"), 1.0, 0.0, gone, Vector2(1.0, BOLT_ART_STRETCH))
		_light(at, _ppm * 1.6, Color(BOLT.lightened(0.4), 0.7 * (1.0 - t)))
		return
	var seed := int(fx["seed"]) + int(fx["age"]) / 2 * 5
	if _zig.size() != 7:
		_zig.resize(7)
	var top := at + Vector2(0.0, -_ppm * 9.0)
	for n in 7:
		var u := n / 6.0
		var jag := 0.0 if n == 0 or n == 6 else (_rand01(seed, n) - 0.5) * _ppm * 1.2
		_zig[n] = top.lerp(at, u) + Vector2(jag, 0.0)
	var fade := 1.0 - t
	draw_polyline(_zig, Color(BOLT, 0.45 * fade), maxf(6.0, _ppm * 0.3))
	draw_polyline(_zig, Color(1, 1, 1, fade), maxf(2.0, _ppm * 0.09))
	_light(at, _ppm * 1.6, Color(BOLT.lightened(0.4), 0.7 * fade))


## Fighter i was knocked out at (x, y) metres with `josh` taken, by `killer` (or -1). Off an edge:
## a streak back into the arena from where they left, confetti in their colour and a hard shake
## that way. Where they stood (health gone, or the ring): the blow that did it is shown there (the
## sim removes them on the hit frame, so no hit effect ran), then their body flashes and floats up.
## `by` is whose blow it was for the sparks, where that is not `killer` (nobody was credited).
func _knocked_out(i: int, killer: int, x: float, y: float, josh: int, c: Color, by := -2) -> void:
	if by == -2:
		by = killer
	var in_place := _died_in_place(x, y)
	var zone := rules.stage.blast_zone
	_fade_damage(i)
	_stock_lost[i] = _draws
	if killer >= 0:
		_ko_scored[killer] = _draws
	_last_ko = _ko_world(x, y + 0.9)
	_last_ko_set = true
	_last_ko_frame = state.frame
	var into := Vector2.ZERO # the way back into the arena, in screen space
	if not in_place:
		if x <= Fx.to_float(zone.min_x) + 1.0:
			into = Vector2(1.0, 0.0)
		elif x >= Fx.to_float(zone.max_x) - 1.0:
			into = Vector2(-1.0, 0.0)
		elif y >= Fx.to_float(zone.max_y) - 1.0:
			into = Vector2(0.0, 1.0)
		else:
			into = Vector2(0.0, -1.0)
	_push_fx({"kind": "ko", "x": x, "y": y + 0.9, "age": 0, "life": KO_FRAMES, "color": c, "size": 1.0, "dir": into})
	if _is_you(i):
		_edge_red = 1.0
	if in_place:
		_shake_to(16.0, Vector2.ZERO)
		if _poses.has(i):
			var pose: Array = _poses[i]
			_push_fx({"kind": "soul", "i": i, "x": x, "y": y, "age": 0, "life": SOUL_FRAMES, "color": c,
				"clip": pose[0], "frame": pose[1], "facing": pose[2], "size": 1.0})
		_flash = maxf(_flash, 0.8)
		# The killing blow, which never got its hit: sparks in the killer's colour, the damage it
		# took to finish them, and specks thrown out along the ground.
		var side := 1.0
		if by >= 0 and by < state.fighters.size():
			side = signf(x - Fx.to_float(state.fighters[by].pos_x))
			if side == 0.0:
				side = 1.0
		var spark_c := _color_of(by).lightened(0.55) if by >= 0 else Color("fff3c4")
		var last := state.fighters[i]
		_push_impact(_kind_of_hit(i, last, x, y), last.last_hit_weapon, x, y, side, 2.0, spark_c, state.frame * 31 + i * 7, true)
		if rules.health > 0 and josh < rules.health:
			_push_fx({"kind": "dmg", "i": i, "x": x + side * 1.1, "y": y + DAMAGE_UP, "age": 0, "life": DAMAGE_FRAMES, "amount": rules.health - josh,
				"size": 1.4, "drift": side, "heal": false, "edge": c.darkened(0.5)})
		_specks.burst(x, y + 0.1, 16, 0.08, 0.22, PI / 2.0, 1.4, 26.0, 0.1, c.lightened(0.45), Particles.DOT, 0.008, 0.93, 0.0, true)
		add_camera_punch(0.04)
	else:
		_shake_to(22.0, into)
		add_camera_punch(0.05)
		# Confetti in their colour, thrown back into the arena from where they went out (pulled a
		# little inside, so it is seen), and white streaks with it.
		var cx := clampf(x, Fx.to_float(zone.min_x) + 1.5, Fx.to_float(zone.max_x) - 1.5)
		var cy := clampf(y + 0.9, Fx.to_float(zone.min_y) + 2.5, minf(Fx.to_float(zone.max_y) - 2.0, ART_TOP - 3.0))
		# And inside the screen, where the burst and the word are (the camera may be far from the edge).
		var seen_at := _ko_world(cx, cy)
		cx = seen_at.x
		cy = seen_at.y
		var a := Vector2(into.x, -into.y).angle()
		_specks.burst(cx, cy, 26, 0.15, 0.42, a, 0.6, 44.0, 0.16, c, Particles.SHARD, 0.011, 0.97, 0.0, true)
		_specks.burst(cx, cy, 8, 0.12, 0.3, a, 0.7, 40.0, 0.13, c.lightened(0.6), Particles.SHARD, 0.011, 0.97, 0.0, true)
		_specks.burst(cx, cy, 10, 0.3, 0.6, a, 0.45, 14.0, 0.08, Color.WHITE, Particles.STREAK, 0.0, 0.9, 0.0, true)
		# Batted out of the park: a twinkle where they went.
		if _crowd_row(state.fighters[i].last_hit_weapon):
			_push_fx({"kind": "twinkle", "x": cx - into.x * 0.8, "y": cy + into.y * 0.8, "age": 0, "life": TWINKLE_FRAMES, "size": 1.0})


## A crate is a Prop Box or a decoy posing as one: both get exactly the same effects.
static func _is_crate(p: Prop) -> bool:
	return p.kind == Weapons.PROP_BOX or (p.kind == Weapons.PROP_SHOT and p.shot == Weapons.SHOT_DECOY)


## Crates, watched like the fighters (matched by place, as a room's props are in no fixed slots):
## one that lands thumps down in dust; one that is gone (opened, mostly) breaks into planks.
func _watch_props(frames: int) -> void:
	# The same crate is one within 1.5 m of where it was (further when frames were skipped: a
	# falling one moves on).
	var near := 1.5 + 0.4 * maxi(0, frames - 1)
	if _crates_a.size() != CRATE_SLOTS * 3:
		_crates_a.resize(CRATE_SLOTS * 3)
		_crates_b.resize(CRATE_SLOTS * 3)
	var m := 0
	for p in state.props:
		if not _is_crate(p):
			continue
		if m >= CRATE_SLOTS:
			break
		var x := Fx.to_float(p.pos_x)
		var y := Fx.to_float(p.pos_y)
		_crates_b[m * 3] = x
		_crates_b[m * 3 + 1] = y
		# Resting on a surface: the sim's word, or (a room's props carry none) its foot on a top.
		var down := p.grounded or _surface_below(p.pos_x, p.pos_y) == p.pos_y
		_crates_b[m * 3 + 2] = 1.0 if down else 0.0
		# One to one: the nearest of last frame's that no other crate has taken.
		var was := -1
		var gap := 0.0
		for k in _crates_n:
			if _crates_a[k * 3 + 2] >= 2.0:
				continue
			var dx := absf(_crates_a[k * 3] - x)
			var dy := absf(_crates_a[k * 3 + 1] - y)
			if dx < near and dy < near and (was < 0 or dx + dy < gap):
				was = k
				gap = dx + dy
		if was >= 0:
			if down and _crates_a[was * 3 + 2] == 0.0:
				_dust(x, y, 8, 0.1, 0.03, 0.16)
				_push_fx({"kind": "ring", "x": x, "y": y + 0.15, "age": 0, "life": 12, "color": Color(1, 1, 1, 0.7), "size": 0.8, "flat": true})
				_shake_to(3.0, Vector2(0.0, 1.0))
			_crates_a[was * 3 + 2] += 2.0 # still here
		m += 1
	var zone := rules.stage.blast_zone
	for k in _crates_n:
		if _crates_a[k * 3 + 2] >= 2.0:
			continue
		var gx := _crates_a[k * 3]
		var gy := _crates_a[k * 3 + 1]
		if gx < Fx.to_float(zone.min_x) + 0.5 or gx > Fx.to_float(zone.max_x) - 0.5 or gy < Fx.to_float(zone.min_y) + 0.5:
			continue # it fell out
		# Planks fly, and a quick white ring where it was.
		for j in 10:
			_specks.emit(gx + _specks.rand_range(-0.3, 0.3), gy + _specks.rand_range(0.2, 0.7), _specks.rand_range(-0.14, 0.14), _specks.rand_range(0.06, 0.2),
				_specks.rand_range(22.0, 34.0), _specks.rand_range(0.12, 0.22), CRATE if j % 2 == 0 else CRATE_EDGE.lightened(0.15), Particles.SHARD, 0.012, 0.97)
		_push_fx({"kind": "ring", "x": gx, "y": gy + 0.45, "age": 0, "life": 14, "color": Color(1, 1, 1, 0.9), "size": 1.0})
	var swap := _crates_a
	_crates_a = _crates_b
	_crates_b = swap
	_crates_n = m


## A burst since last frame (BurstWatch): a flash where it was, purple for a black hole, a soft
## puff for one that only opens. As big as its blast: the shake, fire, smoke, debris and light all
## grow with the radius. A real one also flashes the screen, throws a shockwave ring (drawn with the
## blast), leaves a scorch on the floor under it and a mushroom of smoke; a black hole shouts.
func _watch_bursts() -> void:
	for b: Array in BurstWatch.bursts(_bursting, state, _half_w() + 1.0):
		var big := bool(b[2])
		var opens := bool(b[4])
		var x := float(b[0])
		var y := float(b[1]) + 0.25
		var blast := maxf(0.6, float(b[3]))
		if bool(b[6]):
			_cancelled_hole(x, y, blast)
			continue
		if bool(b[5]):
			_feathers(x, y, blast)
			continue
		_push_fx({"kind": "blast", "x": x, "y": y, "age": 0, "life": 26, "size": blast, "opens": opens,
			"color": Color("b070ff") if big else (Color("d8e8d0") if opens else Color("ffb020"))})
		if opens:
			_shake_to(2.0, Vector2.ZERO)
			_specks.burst(x, y, 8, 0.02, 0.07, PI / 2.0, PI, 34.0, 0.4, Color(0.85, 0.9, 0.82, 0.3), Particles.ROUND, -0.0004, 0.93, 0.012)
			continue
		_shake_to(clampf(5.0 + 6.0 * blast, 8.0, 26.0), Vector2.ZERO)
		_blast_flash = maxf(_blast_flash, clampf(blast / 2.8, 0.5, 1.0) if not big else 1.0)
		if blast >= 2.0:
			add_camera_punch(0.04 if not big else 0.08)
		var fire := HOLE_GLOW if big else Color("ffb020")
		var ember := Color("7a3cff") if big else Color("ff5a1f")
		# Under 30 specks a burst: the rings, the flash, the scorch and the mushroom carry the size.
		var count := mini(12, 6 + int(2.0 * blast))
		_specks.burst(x, y, count, 0.1, 0.22 + 0.06 * blast, PI / 2.0, PI, 18.0, 0.12, fire, Particles.STREAK, 0.004, 0.9, 0.0, true)
		_specks.burst(x, y, 4, 0.05, 0.16 + 0.04 * blast, PI / 2.0, PI, 22.0, 0.14, ember, Particles.DOT, 0.006, 0.92, 0.0, true)
		_specks.burst(x, y + 0.2, 4, 0.01, 0.05 + 0.015 * blast, PI / 2.0, PI, 50.0, 0.45 + 0.15 * blast, Color(0.16, 0.15, 0.17, 0.34), Particles.ROUND, -0.0012, 0.94, 0.014)
		if not big:
			_specks.burst(x, y, 10, 0.1, 0.3, PI / 2.0, 1.2, 44.0, 0.14, Color(0.2, 0.17, 0.15), Particles.SHARD, 0.014, 0.98)
			_push_fx({"kind": "mushroom", "x": x, "y": y, "age": 0, "life": MUSHROOM_FRAMES, "size": blast})
		else:
			var shout := WeaponInfo.shout(WeaponTable.BLACK_HOLE_BOMB)
			if shout != "":
				_push_fx({"kind": "word", "x": x, "y": y + 2.2, "age": 0, "life": 70, "text": shout, "color": HOLE_GLOW, "size": SHOUT_SIZE})
		_scorch(x, y - 0.25, blast)
	_bursting = BurstWatch.snapshot(state)


## A burn on the floor under a burst at (x, y) metres, if the floor is close below: a dark ellipse
## that fades over SCORCH_FRAMES. At most SCORCH_MOST are kept (the oldest goes).
## A black hole Dark Energy put out (owner pass v2, batch 3): no burst, no fire, no scorch. It
## collapses: two rings racing in to its middle, a white flash, a few violet sparks thrown out (at
## most 10 specks) and "CANCELLED!".
func _cancelled_hole(x: float, y: float, size: float) -> void:
	if FxSprites.has("black-hole-implode"): # the collapse (fx strip), its dark middle as big as the hole was
		_push_sprite("black-hole-implode", x, y, clampf(size * 0.5, 0.6, 2.0) * 2.0 / HOLE_ART_CORE)
	else:
		_push_fx({"kind": "implode", "x": x, "y": y, "age": 0, "life": 20, "size": size * 1.3, "color": Color(1, 1, 1, 0.9)})
		_push_fx({"kind": "implode", "x": x, "y": y, "age": -5, "life": 20, "size": size, "color": Color(HOLE_GLOW, 0.9)})
	_push_fx({"kind": "ring", "x": x, "y": y, "age": 0, "life": 14, "color": Color(1, 1, 1, 0.8), "size": 0.8, "light": true})
	_specks.burst(x, y, 10, 0.06, 0.18, PI / 2.0, PI, 22.0, 0.1, HOLE_GLOW.lightened(0.3), Particles.STREAK, 0.0, 0.9)
	_push_fx({"kind": "word", "x": x, "y": y + 1.6, "age": 0, "life": 60, "text": "CANCELLED!", "color": HOLE_GLOW, "size": SHOUT_SIZE})
	_shake_to(6.0, Vector2.ZERO)


## The Chicken popping (owner pass v2): no fire, no smoke, no scorch. A soft white ring, a puff, and
## feathers drifting down, at most 14 specks.
func _feathers(x: float, y: float, blast: float) -> void:
	# The pop (fx strip), as wide as its blast, and then fewer feathers: the strip has its own.
	var art := FxSprites.has("chicken-poof")
	if art:
		_push_sprite("chicken-poof", x, y, maxf(FxSprites.metres("chicken-poof"), blast))
	else:
		_push_fx({"kind": "ring", "x": x, "y": y, "age": 0, "life": 16, "color": Color(1, 1, 1, 0.9), "size": blast * 0.6})
	_specks.burst(x, y, 6 if art else 10, 0.03, 0.11, PI / 2.0, PI, 60.0, 0.26, FEATHER, Particles.SHARD, 0.0012, 0.93)
	_specks.burst(x, y, 2 if art else 4, 0.02, 0.08, PI / 2.0, PI, 50.0, 0.2, FEATHER.darkened(0.25), Particles.SHARD, 0.001, 0.93)
	_push_fx({"kind": "word", "x": x, "y": y + 1.6, "age": 0, "life": 45, "text": "POOF!", "color": FEATHER, "size": 1.3})
	_shake_to(4.0, Vector2.ZERO)


func _scorch(x: float, y: float, blast: float) -> void:
	var below := _surface_below(int(x * Fx.ONE), int((y + 0.3) * Fx.ONE))
	if below == NO_SURFACE or y - Fx.to_float(below) > blast + 1.5: # (a bomb that hit someone bursts at their middle)
		return
	var kept := 0
	var oldest := -1
	for k in _fx.size():
		if str(_fx[k]["kind"]) == "scorch":
			kept += 1
			if oldest < 0:
				oldest = k
	if kept >= SCORCH_MOST and oldest >= 0:
		_fx.remove_at(oldest)
	_push_fx({"kind": "scorch", "x": x, "y": Fx.to_float(below), "age": 0, "life": SCORCH_FRAMES, "size": clampf(blast * 1.3, 1.4, 4.0)})


## Whether a row is a crowd swing (a bat): one swing that sweet-spots two or more is a HOME RUN!.
static func _crowd_row(weapon: int) -> bool:
	return weapon > 0 and weapon < WeaponTable.COUNT and WeaponTable.ROWS[weapon][WeaponTable.C_CROWD] != 0


## A crowd swing sent two or more flying: the banner (the weapon's own shout, HOME RUN! for the bat),
## a hard shake, a punch-in and the flash.
func _home_run(weapon: int) -> void:
	var text := WeaponInfo.shout(weapon)
	_push_fx({"kind": "banner", "x": 0.0, "y": 0.0, "age": 0, "life": BANNER_FRAMES, "text": text if text != "" else "HOME RUN!"})
	_shake_to(18.0, Vector2.ZERO)
	add_camera_punch(0.08)
	_flash = 1.0


## The bucket kicked off fighter i (feet at x, y metres): CLANG!, a jolt, and the bucket spinning away.
func _clang(i: int, x: float, y: float) -> void:
	var side := float(_hit_side.get(i, 1.0))
	if side == 0.0:
		side = 1.0
	_push_fx({"kind": "word", "x": x, "y": y + 3.3, "age": 0, "life": 60, "text": "CLANG!", "color": CLANG, "size": 1.8})
	_push_fx({"kind": "bucket", "x": x, "y": y + 1.75, "age": 0, "life": BUCKET_FLY_FRAMES, "dir": side, "size": 1.0})
	_specks.burst(x, y + 1.8, 8, 0.08, 0.2, PI / 2.0 - side * 0.6, 0.8, 16.0, 0.08, CLANG.lightened(0.4), Particles.STREAK, 0.0, 0.88)
	_shake_to(14.0, Vector2(side, -0.4))
	add_camera_punch(0.05)


## Black holes pulling: the strongest one's place and progress for the drawing (the stretch, the
## vignette), and specks streaking in to it from 10 to 20 m out, six every four frames.
func _watch_holes() -> void:
	_hole_pull = 0.0
	for p in state.props:
		if p.kind != Weapons.PROP_SHOT or p.shot != Weapons.SHOT_HOLE:
			continue
		var row := WeaponTable.ROWS[Weapons.shot_row(p)]
		var frames: int = maxi(1, row[WeaponTable.C_PULL_FRAMES])
		if p.timer > frames:
			continue
		var progress := clampf(1.0 - float(p.timer) / frames, 0.0, 1.0)
		var at := Vector2(Fx.to_float(p.pos_x), Fx.to_float(p.pos_y + Weapons.shot_half(p))) # its middle, as it rises and grows
		if progress > _hole_pull or _hole_pull == 0.0:
			_hole_pull = maxf(progress, 0.001)
			_hole_at = at
			_hole_reach = Fx.to_float(row[WeaponTable.C_REACH])
		if state.frame % 4 != 0:
			continue
		for k in 6:
			var a := _specks.rand() * TAU
			var d := _specks.rand_range(10.0, 20.0)
			var life := _specks.rand_range(20.0, 28.0)
			var v := d / life
			if not _specks.emit(at.x + cos(a) * d, at.y + sin(a) * d * 0.6, -cos(a) * v, -sin(a) * v * 0.6, life, 0.11,
					Color(HOLE_GLOW.lightened(0.45), 0.9), Particles.STREAK, 0.0, 1.0):
				break


func _character(i: int) -> String:
	return fighter_characters[i] if i >= 0 and i < fighter_characters.size() else ""


## A fighter's name for the feed: the name without its "YOU" / "CPU" tag.
func _short_name(i: int) -> String:
	if i < 0:
		return "?"
	var who := names[i] if i < names.size() else "P%d" % (i + 1)
	return who


## The spawn-in flash ring (polish 3) for fighter i standing at (x, y) metres, `age` frames in
## already (a room's first frame drawn may be a few frames into the match).
func _add_spawn(i: int, x: float, y: float, age: int) -> void:
	if age >= SPAWN_FRAMES:
		return
	_push_fx({"kind": "spawn", "x": x, "y": y + 0.9, "age": age, "life": SPAWN_FRAMES, "color": _color_of(i), "size": 1.0})


## How long the YOU arrow bounces over your fighter: through READY? and FIGHT! at the start, and for
## a second and a half after each of your respawns.
const START_FRAMES := 110
const RESPAWN_MARK_FRAMES := 90
const FIGHT_FRAME := 50
const KO_FRAMES := 52


## Marks where you are, at the start and on your respawn: a bigger, longer white ring around the
## one in your colour, and the arrow over your head for `frames` (_draw_you_marker).
func _mark_you(x: float, y: float, frames: int) -> void:
	if frames <= 0:
		return
	_you_until = _draws + frames
	_push_fx({"kind": "youring", "x": x, "y": y + 0.9, "age": 0, "life": 34, "color": Color.WHITE, "size": 1.0})


## FIGHT! lands: a flash, a jolt, and gold streaks thrown out from the word.
func _fight_hits() -> void:
	_flash = maxf(_flash, 0.9)
	_shake_to(10.0, Vector2.ZERO)
	if not is_inside_tree() or _ppm <= 0.0:
		return
	var size := get_viewport_rect().size
	var x := (size.x * 0.5 - _origin.x) / _ppm
	var y := (_origin.y - size.y * WINNER_Y + 40.0) / _ppm
	_specks.burst(x, y, 30, 0.2, 0.55, 0.0, PI, 22.0, 0.1, GOLD.lightened(0.2), Particles.STREAK, 0.0, 0.93, 0.0, true)


## A shake of `amount` pixels along `dir` (screen space; zero: every way). A smaller one than the
## shake already running changes nothing.
func _shake_to(amount: float, dir: Vector2) -> void:
	if amount < _shake:
		return
	_shake = amount
	_shake_dir = dir.normalized() if dir != Vector2.ZERO else Vector2.ZERO


## A brief zoom-in, for a blow that matters: `strength` is the fraction the view grows by (0.04 is a
## heavy hit, 0.1 the final KO). It fades in a few frames; a smaller one than is running changes
## nothing. Nothing with the shake setting off.
func add_camera_punch(strength: float) -> void:
	if shake_enabled:
		_punch = clampf(maxf(_punch, strength), 0.0, 0.2)


## The last KO of a match: a hard zoom-in, a flash, a shake, and a burst of confetti in the
## winner's colour (white for a draw) with a ring of light at `at_world` (metres, y up). ArenaView
## plays it itself on the first frame it draws a finished match; a scene that knows better where
## and when may call it first. Only the first call of a match does anything.
func final_ko_beat(at_world: Vector2, winner_index: int) -> void:
	if _beat_done:
		return
	_beat_done = true
	var c := _color_of(winner_index) if winner_index >= 0 else Color.WHITE
	_shake_to(18.0, Vector2.ZERO)
	add_camera_punch(0.1)
	_flash = 1.0
	_push_fx({"kind": "ring", "x": at_world.x, "y": at_world.y, "age": 0, "life": 26, "color": Color.WHITE, "size": 3.2, "light": true})
	_specks.burst(at_world.x, at_world.y, 34, 0.12, 0.42, PI / 2.0, PI, 54.0, 0.17, c, Particles.SHARD, 0.009, 0.97, 0.0, true)
	_specks.burst(at_world.x, at_world.y, 14, 0.12, 0.4, PI / 2.0, PI, 50.0, 0.14, GOLD, Particles.SHARD, 0.009, 0.97, 0.0, true)
	_specks.burst(at_world.x, at_world.y, 18, 0.3, 0.7, 0.0, PI, 16.0, 0.09, Color.WHITE, Particles.STREAK, 0.0, 0.9, 0.0, true)


## Starts a one-shot effect strip (FxSprites) at (x, y) metres, `metres` across: it plays once on
## twos and is gone, under FX_CAP like any effect.
func _push_sprite(key: String, x: float, y: float, metres: float, flip := 1.0) -> void:
	_push_fx({"kind": "sprite", "x": x, "y": y, "age": 0, "life": maxi(2, FxSprites.frames(key) * 2), "key": key, "size": metres, "dir": flip})


## Starts an effect, keeping the list at FX_CAP: the oldest goes first, but never a KO burst, a
## knocked-out fighter's rise or a word still being read while there is anything else to drop.
func _push_fx(fx: Dictionary) -> void:
	_fx.append(fx)
	if _fx.size() <= FX_CAP:
		return
	for k in _fx.size() - 1:
		var kind := str(_fx[k]["kind"])
		if kind != "ko" and kind != "soul" and kind != "word":
			_fx.remove_at(k)
			return
	_fx.pop_front()


## Starts the burst of a blow of this kind (HitReact.TYPES) on a fighter whose feet are at (x, y)
## metres, sent to `side`. A crushing one cracks the floor if it is just below.
func _push_impact(type: String, weapon: int, x: float, y: float, side: float, size: float, colour: Color, seed: int, heavy: bool) -> void:
	var below := _surface_below(int(x * Fx.ONE), int(y * Fx.ONE))
	var floor_y := Fx.to_float(below) if below != NO_SURFACE else -INF
	var splash := _spray_colour(WeaponTable.ROWS[weapon]) if type == "splat" and weapon > 0 and weapon < WeaponTable.COUNT else Color.WHITE
	_push_fx({"kind": "impact", "x": x - side * 0.3, "y": y + 0.95, "age": 0, "life": ImpactFx.life(type), "dir": side, "size": size,
		"color": colour, "seed": seed, "heavy": heavy, "type": type, "floor": floor_y if y - floor_y < CRACK_REACH else -INF, "splash": splash})


# ---- The special power's effects (special powers v1, section 4). Drawing only: the same
# conventions as a blow's (a burst, a shake along it, a camera punch for the big one). ----

const THROW_FX_LIFE := 18
const THROW_FX_SIZE := 1.0     # the burst is 2.6 m across at its biggest (see _draw_fx)
const THROW_SHAKE := [0.0, 7.0, 10.0]   # by power: none, the press (flat and fast), the hammer (up and over)
const THROW_PUNCH := [0.0, 0.035, 0.05]
const THROW_WAY := [Vector2.ZERO, Vector2(0.966, -0.259), Vector2(0.423, -0.906)] # 15 and 65 degrees up


## Which way fighter i was just thrown, on screen (x right, y down), and the power that threw them:
## [direction, power]. By the thrower's power and facing where they are known (a room's thrown flag
## doesn't say who: the fighter whose throw is on its release frame nearest by), else by the
## flight.
func throw_way(i: int, f: Fighter) -> Array:
	var by := f.thrown_by - 1
	var best := INF
	var found := -1
	for h in state.fighters.size():
		var t := state.fighters[h]
		if h == i or not t.is_active() or t.action != Fighter.Action.GRAB or t.grab_phase != Powers.PHASE_THROW or rules.power_of(h) == Powers.NONE:
			continue
		if t.holding != 0:
			continue # still winding up with someone else in the hands: they have let nobody go
		var d := absf(Fx.to_float(t.pos_x - f.pos_x)) + absf(Fx.to_float(t.pos_y - f.pos_y))
		# (Not in a room: its thrown flag is 1 for anyone thrown, which would read as fighter 0.)
		if h == by and not room_mode and t.action_frame <= Powers.RELEASE_FRAME + 1:
			d = -1.0 # the sim says so
		if d < best:
			best = d
			found = h
	if found < 0 or best > 6.0:
		var v := Vector2(Fx.to_float(f.vel_x), -Fx.to_float(f.vel_y))
		return [v.normalized() if v.length_squared() > 0.0001 else Vector2(float(f.facing), -0.3).normalized(), Powers.PRESS, -1]
	var power := rules.power_of(found)
	var way: Vector2 = THROW_WAY[power]
	return [Vector2(way.x * state.fighters[found].facing, way.y), power, found]


func _throw_fx(i: int, f: Fighter, x: float, y: float) -> void:
	var thrown := throw_way(i, f)
	var way: Vector2 = thrown[0]
	var power := int(thrown[1])
	var by := int(thrown[2])
	var who := _character(by) if by >= 0 else ""
	var mid := y + FighterPainter.BODY_ORIGIN / ART_PX_PER_M
	if who != "" and ArtLibrary.effect_texture(who, ArtLibrary.THROW_EFFECT) != null:
		_add_fx(ArtLibrary.THROW_EFFECT, x, mid, THROW_FX_LIFE, who, THROW_FX_SIZE)
	else:
		_add_fx("hit", x, mid, 14, who if who != "" else _character(i), 1.6)
	_shake_to(float(THROW_SHAKE[power]), way)
	add_camera_punch(float(THROW_PUNCH[power]))
	var c := (_color_of(by) if by >= 0 else Color("fff3c4")).lightened(0.55)
	_specks.burst(x, mid, 10, 0.14, 0.3, atan2(-way.y, way.x), 0.5, 14.0, 0.07, c.lerp(Color.WHITE, 0.5), Particles.STREAK, 0.004, 0.9)
	_hit_at[i] = state.frame


## The grab connecting: a small ring where the hands close, and a light shake.
func _catch_fx(f: Fighter, v: Fighter) -> void:
	var x := (Fx.to_float(f.pos_x) + Fx.to_float(v.pos_x)) / 2.0
	_push_fx({"kind": "ring", "x": x, "y": Fx.to_float(v.pos_y) + 1.0, "age": 0, "life": 12, "color": Color.WHITE, "size": 0.9})
	_shake_to(3.0, Vector2(float(f.facing), 0.0))


## Broken free of fighter `h`'s grip (or dropped): a ring in their own colour popping where they were held.
func _slip_fx(h: int, x: float, y: float, c: Color) -> void:
	if h < 0 or h >= state.fighters.size():
		return
	_push_fx({"kind": "ring", "x": x, "y": y + 1.0, "age": 0, "life": 16, "color": c.lightened(0.4), "size": 1.3})
	_specks.burst(x, y + 1.0, 8, 0.05, 0.12, PI / 2.0, PI, 20.0, 0.07, c.lightened(0.5), Particles.DOT, 0.002, 0.94)


func _add_fx(kind: String, x: float, y: float, life: int, who: String, fx_size: float) -> void:
	_push_fx({"kind": kind, "x": x, "y": y, "age": 0, "life": life, "who": who, "size": fx_size})


func _fx_point(fx: Dictionary) -> Vector2:
	return Vector2(_origin.x + float(fx["x"]) * _ppm, _origin.y - float(fx["y"]) * _ppm)


## The part of each blow's burst that goes behind the fighters (the rest is drawn by _draw_fx).
func _draw_impacts_behind() -> void:
	for fx: Dictionary in _fx:
		var kind := str(fx["kind"])
		if kind == "impact":
			_draw_impact(fx, _fx_point(fx), float(fx["age"]) / float(fx["life"]), false)
		elif kind == "scorch":
			# A burn on the floor: a flat dark ellipse, fading over its last third.
			var at := _fx_point(fx)
			var w := float(fx["size"]) * _ppm
			var fade := clampf((1.0 - float(fx["age"]) / float(fx["life"])) * 3.0, 0.0, 1.0)
			draw_texture_rect(soft_texture(), Rect2(at.x - w, at.y - w * 0.26, w * 2.0, w * 0.36), false, Color(0.06, 0.04, 0.03, 0.75 * fade))


func _draw_fx(font: Font) -> void:
	var size := get_viewport_rect().size
	var keep := 0
	for index in _fx.size():
		var fx: Dictionary = _fx[index]
		var age := int(fx["age"])
		var life := int(fx["life"])
		var t := float(age) / life
		var at := _fx_point(fx)
		var fade := 1.0 - clampf((t - 0.55) / 0.45, 0.0, 1.0)
		var pop := 0.55 + 0.6 * (1.0 - pow(1.0 - minf(1.0, t * 4.0), 2.0))
		match str(fx["kind"]):
			"hit", "landing", "dodge", "throw":
				var kind := str(fx["kind"])
				var metres := (1.2 if kind == "hit" else 2.3 if kind == "throw" else 1.6) * float(fx["size"]) * pop
				var tex := ArtLibrary.effect_texture(str(fx.get("who", "")), kind)
				var half := metres * _ppm / 2.0
				if kind == "landing":
					at.y -= half * 0.45 # the dust sits on the ground
				if tex != null:
					draw_texture_rect(tex, Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0), false, Color(1, 1, 1, fade))
				else:
					_draw_burst(at, half, 8, Color(1, 1, 1, fade), maxf(2.0, _ppm * 0.05))
			"ko":
				_draw_ko(fx, at, size, age, t)
			"word":
				var c: Color = fx["color"]
				var word := str(fx["text"])
				# A shout swells to 34 px a unit of its size (in steps of 8 px); a pickup's name stays 26.
				var word_size := 26
				if float(fx["size"]) > 1.0:
					word_size = maxi(24, int(34.0 * float(fx["size"]) * pop / 8.0) * 8)
				# Kept whole on screen: its measured width 20 px inside the sides (rooms v1, fix 30).
				var half := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, word_size).x / 2.0
				# A shout with a comic stamp (fx strip) is the stamp (most are two lines), at STAMP_SCALE
				# of its own size but never under STAMP_MIN_PX; it swells, rises and fades the same.
				var stamp := FxSprites.word_key(word)
				var stamp_half := maxf(FxSprites.metres(stamp) * _ppm * STAMP_SCALE, STAMP_MIN_PX) * pop * 0.5 if FxSprites.has(stamp) else 0.0
				var stamped := false
				if stamp_half > 0.0:
					var sx := clampf(at.x, 20.0 + stamp_half, maxf(20.0 + stamp_half, size.x - 20.0 - stamp_half))
					stamped = _fx_sprite(stamp, 0, Vector2(sx, at.y - t * _ppm * 0.9 - word_size * 0.35), stamp_half * 2.0, 1.0, 0.0, fade)
				if not stamped:
					var wx := clampf(at.x, 20.0 + half, maxf(20.0 + half, size.x - 20.0 - half))
					_text(font, word, wx, at.y - t * _ppm * 0.9, word_size, Color(c, fade))
			"sprite":
				# A one-shot effect strip (_push_sprite), fading over its last frames.
				if age >= 0:
					var key := str(fx["key"])
					_fx_sprite(key, FxSprites.frame_at(key, age), at, float(fx["size"]) * _ppm, float(fx["dir"]), 0.0, 1.0 - clampf((t - 0.7) / 0.3, 0.0, 1.0))
			"blast":
				# A burst as wide as its blast: a light, a flash, a ring racing out with a second
				# one after it, and rays.
				var c: Color = fx["color"]
				var reach := float(fx["size"]) * _ppm * (0.35 + 0.65 * minf(1.0, t * 2.5))
				if not bool(fx.get("opens", false)):
					_light(at, float(fx["size"]) * _ppm * 2.6, Color(c.lerp(Color.WHITE, 0.4), 0.75 * (1.0 - t) * (1.0 - t)))
					_soft(at, reach * 1.5, Color(0.05, 0.04, 0.06, 0.3 * (1.0 - t)))
				DiscArt.fill(self, at, reach * (1.0 - 0.5 * t), Color(1.0, 0.95, 0.8, 0.75 * (1.0 - t)))
				draw_circle(at, reach, Color(c, fade), false, maxf(4.0, _ppm * 0.12), true)
				if t > 0.25:
					var second := (t - 0.25) / 0.75
					draw_circle(at, reach * (0.3 + 0.9 * second), Color(1, 1, 1, 0.6 * (1.0 - second)), false, maxf(2.0, _ppm * 0.06), true)
				_draw_burst(at, reach * 1.15, 10, Color(c, fade), maxf(3.0, _ppm * 0.08))
				if age < SHOCKWAVE_FRAMES and not bool(fx.get("opens", false)):
					# The shockwave: one ring racing out to 1.6 times the blast, thinning as it goes.
					var u := float(age) / SHOCKWAVE_FRAMES
					draw_circle(at, float(fx["size"]) * _ppm * 1.6 * ease_out(u), Color(1, 1, 1, 0.85 * (1.0 - u)), false, maxf(1.0, lerpf(8.0, 1.0, u) * _ppm / 50.0), true)
			"mushroom":
				# A puff of smoke rising 1.5 m on a stem, fire-coloured at first.
				var rise := 1.5 * ease_out(t)
				var top := at + Vector2(0.0, -rise * _ppm)
				var smoke := Color(1.0, 0.55, 0.2).lerp(Color(0.2, 0.18, 0.2), minf(1.0, t * 2.5))
				var r := float(fx["size"]) * _ppm * (0.35 + 0.25 * t)
				_soft(at.lerp(top, 0.5), r * 0.45, Color(smoke, 0.5 * fade))
				_soft(top, r, Color(smoke, 0.75 * fade))
			"bucket":
				# The kicked-off bucket's spin: it flies up and away, turning over (drawn only).
				var side := float(fx["dir"])
				var fly := at + Vector2(side * t * 2.6, -(2.2 * t - 2.6 * t * t)) * _ppm
				var tex := ArtLibrary.weapon_texture(_art_of(WeaponTable.BALTI))
				if tex != null:
					var w := 0.8 * _ppm
					draw_set_transform(fly, PI + side * age * 0.55, Vector2(w, w) / tex.get_width())
					draw_texture(tex, -Vector2(tex.get_size()) * 0.5, Color(1, 1, 1, 0.55 * (1.0 - t)))
					draw_set_transform_matrix(Transform2D.IDENTITY)
			"twinkle":
				# A four-pointed star where a batted fighter left: it pops, spins and twinkles out.
				var r := _ppm * 0.9 * (1.0 - t) * (1.0 + 0.35 * sin(age * 0.9))
				_draw_twinkle(at, r, age * 0.12, Color(1.0, 0.97, 0.8, fade))
			"scorch", "banner":
				pass # the scorch is drawn under the fighters, the banner after the name tags
			"impact":
				_draw_impact(fx, at, t, true)
			"leech":
				_draw_leech_fx(fx, at, t)
			"bolt":
				_draw_bolt_fx(fx, at, t)
			"dmg":
				pass # drawn after the name tags (_draw_numbers), so no tag sits on a number
			"soul":
				_draw_soul(fx, at, t)
			"spawn":
				# A white flash in the fighter's colour, then a ring racing out and fading: 0.3 s.
				var c: Color = fx["color"]
				var reach := maxf(1.5 * _ppm, SPAWN_MIN_PX) * (0.35 + 0.65 * ease_in(t * 1.6))
				var gone := 1.0 - t
				DiscArt.fill(self, at, reach * 0.8, Color(c.lightened(0.35), 0.45 * gone * gone))
				if t < 0.3:
					DiscArt.fill(self, at, reach * 0.45, Color(1, 1, 1, 0.7 * (1.0 - t / 0.3)))
				draw_circle(at, reach, Color(c, gone), false, maxf(4.0, _ppm * 0.1), true)
				draw_circle(at, reach, Color(0, 0, 0, 0.35 * gone), false, 1.5, true)
			"youring":
				# Yours: a second, wider white ring that lasts twice as long, with a dark edge.
				var reach := maxf(2.4 * _ppm, SPAWN_MIN_PX * 1.6) * (0.3 + 0.7 * ease_in(t * 1.3))
				var gone := 1.0 - t
				draw_circle(at, reach, Color(0, 0, 0, 0.45 * gone), false, maxf(8.0, _ppm * 0.16), true)
				draw_circle(at, reach, Color(1, 1, 1, gone), false, maxf(5.0, _ppm * 0.11), true)
			"beam":
				# A respawn's beam: a column of the fighter's colour from the sky, thinning out.
				var c: Color = fx["color"]
				var gone := 1.0 - t
				var half := _ppm * (0.2 + 0.6 * gone)
				var pale := c.lerp(Color.WHITE, 0.55)
				_grad_quad(Vector2(at.x - half, at.y), Vector2(at.x + half, at.y), Vector2(at.x + half * 0.6, -40.0), Vector2(at.x - half * 0.6, -40.0),
					Color(pale, 0.6 * gone), Color(pale, 0.6 * gone), Color(pale, 0.1 * gone), Color(pale, 0.1 * gone))
				draw_set_transform(at, 0.0, Vector2(1.0, 0.3))
				draw_circle(Vector2.ZERO, _ppm * (0.5 + 1.2 * t), Color(pale, 0.8 * gone), false, maxf(3.0, _ppm * 0.08), true)
				draw_set_transform_matrix(Transform2D.IDENTITY)
			"airjump":
				# An air jump: a flat ring under the feet, spreading and dropping away.
				var c: Color = fx["color"]
				var gone := 1.0 - t
				draw_set_transform(at + Vector2(0.0, t * _ppm * 0.35), 0.0, Vector2(1.0, 0.3))
				draw_circle(Vector2.ZERO, _ppm * (0.35 + 0.75 * ease_out(t)), Color(c, 0.9 * gone), false, maxf(3.0, _ppm * 0.09 * gone), true)
				draw_circle(Vector2.ZERO, _ppm * (0.2 + 0.45 * ease_out(t)), Color(1, 1, 1, 0.5 * gone), false, maxf(2.0, _ppm * 0.05 * gone), true)
				draw_set_transform_matrix(Transform2D.IDENTITY)
			"implode":
				# A ring racing in to its middle (a cancelled black hole); it waits while its age is below 0.
				if t >= 0.0:
					var c: Color = fx["color"]
					var rad := float(fx["size"]) * _ppm * (1.0 - ease_out(t))
					draw_circle(at, maxf(1.0, rad), Color(c, c.a * (0.4 + 0.6 * t)), false, maxf(2.5, _ppm * 0.1 * (1.0 - 0.5 * t)), true)
			"ring":
				# A plain ring racing out (flat on the ground when asked), with a light when asked.
				var c: Color = fx["color"]
				var gone := 1.0 - t
				var reach := float(fx["size"]) * _ppm * (0.3 + 0.9 * ease_out(t))
				if bool(fx.get("light", false)):
					_light(at, reach * 1.6, Color(1.0, 0.95, 0.8, 0.8 * gone * gone))
				if bool(fx.get("flat", false)):
					draw_set_transform(at, 0.0, Vector2(1.0, 0.3))
					draw_circle(Vector2.ZERO, reach, Color(c, c.a * gone), false, maxf(2.0, _ppm * 0.07 * gone), true)
					draw_set_transform_matrix(Transform2D.IDENTITY)
				else:
					draw_circle(at, reach, Color(c, c.a * gone), false, maxf(2.5, _ppm * 0.1 * gone), true)
		fx["age"] = age + 1
		if age + 1 < life:
			_fx[keep] = fx
			keep += 1
	_fx.resize(keep)
	# The specks, over the effects: a frame of flight each draw (like the effects' own ages, so they
	# carry on over a finished match, whose frame stands still).
	_specks.step()
	_specks.draw(self, _origin, _ppm, soft_texture())


## A KO's burst. Off an edge: a wedge of light and a fan of rays from where they left, pointing
## back into the arena. Where they stood: rays all round. Then "KO!" in white edged in the
## victim's colour on a dark plate, popping in big and holding, so it reads over any wall and in a
## crowd. It is pulled inside the screen so it is always seen: under the HUD and the top-right
## buttons, and under touch above the thumbs.
func _draw_ko(fx: Dictionary, at: Vector2, size: Vector2, age: int, t: float) -> void:
	at = _ko_point(at, size)
	var c: Color = fx["color"]
	var into: Vector2 = fx.get("dir", Vector2.ZERO)
	var fade := 1.0 - clampf((t - 0.7) / 0.3, 0.0, 1.0)
	var unit := maxf(_ppm, 60.0 / 3.2)
	var reach := (0.6 + 2.6 * t) * unit
	if into != Vector2.ZERO:
		var across := Vector2(-into.y, into.x)
		# The wedge: wide and white where they went out, tapering 6 m into the arena, gone in 14 frames.
		var wedge := 1.0 - clampf(age / 14.0, 0.0, 1.0)
		if wedge > 0.0 and flash_enabled:
			var pale := c.lerp(Color.WHITE, 0.6)
			var base := at - into * 120.0
			var wide := unit * 1.5 * (0.6 + 0.4 * wedge)
			var far_end := at + into * unit * 6.0
			_grad_quad(base - across * wide, base + across * wide, far_end + across * wide * 0.12, far_end - across * wide * 0.12,
				Color(pale, 0.85 * wedge), Color(pale, 0.85 * wedge), Color(pale, 0.0), Color(pale, 0.0))
			_light(at, unit * 3.0, Color(pale, 0.7 * wedge))
		var seed := int(at.y) * 7 + 3
		var base_angle := into.angle()
		for r in 14:
			var a := base_angle + (r / 13.0 - 0.5) * 1.22
			var d := Vector2(cos(a), sin(a))
			var far := reach * (1.6 + 1.2 * _rand01(seed, r))
			draw_line(at + d * far * 0.35, at + d * far, Color(c.lerp(Color.WHITE, 0.25 + 0.5 * _rand01(seed + 5, r)), fade), maxf(4.0, unit * 0.13))
	else:
		_draw_burst(at, reach, 12, Color(c.lerp(Color.WHITE, 0.3), fade), maxf(4.0, _ppm * 0.12))
		draw_circle(at, reach * 0.55, Color(1, 1, 1, 0.5 * fade), false, maxf(3.0, _ppm * 0.08), true)


## A KO's point (metres) pulled inside the screen like its burst (_ko_point), for the confetti and
## the final beat. As given before the camera is placed or off the tree.
func _ko_world(x: float, y: float) -> Vector2:
	if _ppm <= 0.0 or not is_inside_tree():
		return Vector2(x, y)
	var at := _ko_point(Vector2(_origin.x + x * _ppm, _origin.y - y * _ppm), get_viewport_rect().size)
	return Vector2((at.x - _origin.x) / _ppm, (_origin.y - at.y) / _ppm)


## Where a KO's burst is drawn: where they went out, pulled inside the screen.
func _ko_point(at: Vector2, size: Vector2) -> Vector2:
	var low := (TouchControls.floor_clear_y(size) - 40.0) if touch_layout else size.y - 150.0
	var high := maxf(_bar_bottom, hud_top_inset) + 110.0
	return at.clamp(Vector2(110.0, high), Vector2(size.x - 110.0, maxf(high, low)))


## The damage numbers, drawn after the name tags: in a crowd the tags stack up where the numbers
## rise, and a number is only there for a moment.
func _draw_numbers(font: Font) -> void:
	for fx: Dictionary in _fx:
		if str(fx["kind"]) == "dmg":
			_draw_damage(font, fx, _fx_point(fx), float(int(fx["age"])) / int(fx["life"]))


## The "KO!" of every KO burst running, drawn after the name tags so no tag sits on it; and a
## HOME RUN! banner.
func _draw_ko_words(font: Font, size: Vector2) -> void:
	for fx: Dictionary in _fx:
		var kind := str(fx["kind"])
		if kind == "banner":
			_draw_banner(font, size, fx)
			continue
		if kind != "ko":
			continue
		var age := int(fx["age"])
		var t := float(age) / int(fx["life"])
		var c: Color = fx["color"]
		var into: Vector2 = fx.get("dir", Vector2.ZERO)
		var unit := maxf(_ppm, 60.0 / 3.2)
		var text_at := _ko_point(_fx_point(fx), size) + into * minf(unit * 1.6, 150.0)
		var scale := 1.0
		if into == Vector2.ZERO:
			# Knocked out where they stood: the word sits over their head, smaller, so the body's
			# flash and rise are seen under it.
			text_at = _ko_point(_fx_point(fx) + Vector2(0.0, -2.3 * _ppm), size)
			scale = 0.7
		_draw_ko_word(font, text_at, size, age, 1.0 - clampf((t - 0.7) / 0.3, 0.0, 1.0), c, scale)


func _draw_ko_word(font: Font, text_at: Vector2, size: Vector2, age: int, fade: float, c: Color, scale: float) -> void:
	# "KO!": 1.6 times its size at first, settling in 6 frames; sizes in steps of 8 px.
	var swell := 1.0 + 0.6 * (1.0 - ease_out(clampf(age / 6.0, 0.0, 1.0)))
	var font_size := int((120.0 if _touch_text() else 96.0) * scale * swell / 8.0) * 8
	var width := font.get_string_size("KO!", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	text_at.x = clampf(text_at.x, width * 0.5 + 24.0, maxf(width * 0.5 + 24.0, size.x - width * 0.5 - 24.0))
	var plate := Vector2(width + font_size * 0.44, font_size * 1.06)
	draw_set_transform(text_at + Vector2(0.0, -font_size * 0.09), -0.06, Vector2.ONE)
	draw_style_box(_ko_plate(c, fade), Rect2(-plate * 0.5, plate))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_text_edged(font, "KO!", text_at.x, text_at.y + font_size * 0.3, font_size, Color(1, 1, 1, fade), c)


## HOME RUN!: gold on a dark plate across the screen at 30% of its height, swelling 1.6 times and
## settling in 6 frames (sizes in steps of 8 px), tipped the other way from KO!.
func _draw_banner(font: Font, size: Vector2, fx: Dictionary) -> void:
	var age := int(fx["age"])
	var t := float(age) / int(fx["life"])
	var fade := 1.0 - clampf((t - 0.75) / 0.25, 0.0, 1.0)
	var text := str(fx["text"])
	var swell := 1.0 + 0.6 * (1.0 - ease_out(clampf(age / 6.0, 0.0, 1.0)))
	var font_size := int((110.0 if _touch_text() else 88.0) * swell / 8.0) * 8
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := Vector2(size.x * 0.5, _bar_bottom + (size.y - _bar_bottom) * 0.3)
	var plate := Vector2(width + font_size * 0.6, font_size * 1.1)
	# Its comic stamp (fx strip), when the shout has one, as wide as the plate would be.
	if _fx_sprite(FxSprites.word_key(text), 0, at, minf(plate.x * 0.8, size.x - 40.0), 1.0, 0.05, fade):
		return
	draw_set_transform(at + Vector2(0.0, -font_size * 0.09), 0.05, Vector2.ONE)
	draw_style_box(_ko_plate(GOLD, fade), Rect2(-plate * 0.5, plate))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_text_edged(font, text, at.x, at.y + font_size * 0.3, font_size, Color(1.0, 0.86, 0.25, fade), Color("ff5a4f"))


## A four-pointed star of radius r (pixels) at `at`, turned by `turn`: eight points, one polygon.
func _draw_twinkle(at: Vector2, r: float, turn: float, c: Color) -> void:
	if r < 1.0:
		return
	for k in 8:
		var a := turn + k * PI / 4.0
		_star8[k] = at + Vector2.from_angle(a) * (r if k % 2 == 0 else r * 0.22)
	draw_colored_polygon(_star8, c)


var _star8 := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


## The screen's edges darkened towards a black hole's pull (strength: the edge's alpha).
func _draw_vignette(size: Vector2, strength: float) -> void:
	var deep := Color(HOLE_DARK, strength)
	var none := Color(HOLE_DARK, 0.0)
	var band := size.x * 0.2
	_grad_quad(Vector2.ZERO, Vector2(band, 0.0), Vector2(band, size.y), Vector2(0.0, size.y), deep, none, none, deep)
	_grad_quad(Vector2(size.x, 0.0), Vector2(size.x - band, 0.0), Vector2(size.x - band, size.y), Vector2(size.x, size.y), deep, none, none, deep)
	_grad_quad(Vector2.ZERO, Vector2(size.x, 0.0), Vector2(size.x, band * 0.7), Vector2(0.0, band * 0.7), deep, deep, none, none)
	_grad_quad(Vector2(0.0, size.y), Vector2(size.x, size.y), Vector2(size.x, size.y - band * 0.7), Vector2(0.0, size.y - band * 0.7), deep, deep, none, none)


## The dark plate behind "KO!", edged in the victim's colour (one box, recoloured as it is drawn).
func _ko_plate(c: Color, fade: float) -> StyleBoxFlat:
	if not _box_styles.has("ko"):
		var box := StyleBoxFlat.new()
		box.set_border_width_all(5)
		box.set_corner_radius_all(18)
		box.anti_aliasing = true
		_box_styles["ko"] = box
	var plate: StyleBoxFlat = _box_styles["ko"]
	plate.bg_color = Color(0.05, 0.045, 0.07, 0.82 * fade)
	plate.border_color = Color(c, fade)
	return plate


## Red at the screen's edges when you are knocked out, fading.
func _draw_edge_red(size: Vector2, strength: float) -> void:
	var deep := Color(DANGER, 0.55 * strength)
	var none := Color(DANGER, 0.0)
	var band := size.x * 0.14
	_grad_quad(Vector2.ZERO, Vector2(band, 0.0), Vector2(band, size.y), Vector2(0.0, size.y), deep, none, none, deep)
	_grad_quad(Vector2(size.x, 0.0), Vector2(size.x - band, 0.0), Vector2(size.x - band, size.y), Vector2(size.x, size.y), deep, none, none, deep)
	_grad_quad(Vector2.ZERO, Vector2(size.x, 0.0), Vector2(size.x, band * 0.6), Vector2(0.0, band * 0.6), deep, deep, none, none)
	_grad_quad(Vector2(0.0, size.y), Vector2(size.x, size.y), Vector2(size.x, size.y - band * 0.6), Vector2(0.0, size.y - band * 0.6), deep, deep, none, none)


## A four-cornered shape shaded corner to corner, through two arrays kept for it (no new ones a frame).
func _grad_quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	_quad[0] = a
	_quad[1] = b
	_quad[2] = c
	_quad[3] = d
	_quad_c[0] = ca
	_quad_c[1] = cb
	_quad_c[2] = cc
	_quad_c[3] = cd
	# A primitive, not a polygon: four corners batch like a rect instead of being triangulated
	# into a buffer and a draw call of their own. Into _ci, which is this node but while the
	# scenery children draw.
	_ci.draw_primitive(_quad, _quad_c, _quad_uv)


# ---- soft shapes, lights and the white layer ----

static var _soft_tex: GradientTexture2D


## A round, soft-edged white blob: tinted dark for a halo or a shadow, bright for a glow or a light.
static func soft_texture() -> Texture2D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.45))
		_soft_tex = GradientTexture2D.new()
		_soft_tex.gradient = g
		_soft_tex.fill = GradientTexture2D.FILL_RADIAL
		_soft_tex.fill_from = Vector2(0.5, 0.5)
		_soft_tex.fill_to = Vector2(1.0, 0.5)
		_soft_tex.width = 64
		_soft_tex.height = 64
	return _soft_tex


## A soft blob of this colour, `radius` pixels, drawn here and now.
func _soft(at: Vector2, radius: float, colour: Color) -> void:
	draw_texture_rect(soft_texture(), Rect2(at.x - radius, at.y - radius, radius * 2.0, radius * 2.0), false, colour)


## A light: a soft blob added to whatever is under it, on the layer over this one. Nothing with
## flashes off.
func _light(at: Vector2, radius: float, colour: Color) -> void:
	if flash_enabled and _glow != null and colour.a > 0.01:
		_glow_jobs.append(at)
		_glow_jobs.append(radius)
		_glow_jobs.append(colour)


## A fighter's pose painted pure white over it, on the layer over this one. Nothing with flashes off.
func _white_job(painter: FighterPainter, feet: Vector2, px: float, facing: int, clip: String, frame: int, alpha: float, stretch: Vector2, spin := 0.0, lean := 0.0) -> void:
	if flash_enabled and _white != null:
		_white_jobs.append([painter, feet, px, facing, clip, frame, alpha, stretch, spin, lean])


## A fighter in the first frames of a hit: a true white silhouette over the body (the tint the
## painter is given only multiplies, so dark hair and outlines stayed dark).
func _white_hit(f: Fighter, i: int, seen: float) -> void:
	if seen < 1.0 or f.hit_stop <= 0 or not f.frozen_by_hit or not _poses.has(i):
		return
	if state.frame - int(_hit_at.get(i, -100)) > HIT_FLASH_FRAMES:
		return
	var painter := _painter(i)
	if painter == null:
		return
	var pose: Array = _poses[i]
	# Exactly over the body as it was just drawn: its place, squash, lean and turn.
	_white_job(painter, pose[6], _ppm / ART_PX_PER_M, int(pose[2]), str(pose[0]), int(pose[1]), 0.85, pose[3], pose[4], pose[5])


const WHITE_SHADER := "shader_type canvas_item;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() { COLOR = vec4(1.0, 1.0, 1.0, texture(TEXTURE, UV).a * tint.a); }
"


## Makes the two layers once this node is in the tree, and empties last frame's work.
## The sky, the far layers, what lies beyond the level's art and the ambient motes, drawn into _ci.
func _draw_backdrop(arena: Dictionary, size: Vector2) -> void:
	var sky := Color(str(arena.get("sky", "#1a1626")))
	var sky_top := Color(str(arena.get("skyTop", arena.get("sky", "#1a1626"))))
	_ci.draw_rect(Rect2(Vector2.ZERO, size), sky_top)
	_draw_layers(arena, false)
	_draw_beyond_art(arena, sky, sky_top, size)
	_draw_ambient(size)


## The platforms and the posts under them, drawn into _ci at the present camera: gathered into one
## triangle array for the supports and one per picture (StageMesh), not a command a tile.
func _draw_stage(arena: Dictionary) -> void:
	_add_platform_supports(_stage_mesh, arena)
	_stage_mesh.flush(_ci)
	# The platforms' pictures, by texture. They don't overlap, so their order doesn't show; one that
	# touches a platform before it starts a new round, to stay on top.
	var by_texture := {}
	var taken: Array[Rect2] = []
	for i in rules.stage.platforms.size():
		var platform: FxRect = rules.stage.platforms[i]
		var tiles := _platform_tiles(arena, i, platform)
		var r := _screen_rect(platform)
		var over := r if tiles.is_empty() else Rect2(r.position, Vector2(r.size.x, (tiles[0][1] as Rect2).size.y))
		for o in taken:
			if o.intersects(over):
				_flush_tiles(by_texture)
				taken.clear()
				break
		taken.append(over)
		if tiles.is_empty():
			_ci.draw_rect(r, PLATFORM_COLOR)
			_ci.draw_line(r.position, r.position + Vector2(r.size.x, 0), PLATFORM_EDGE, 3.0)
			continue
		for tile: Array in tiles:
			if not by_texture.has(tile[0]):
				by_texture[tile[0]] = []
			(by_texture[tile[0]] as Array).append(tile)
	_flush_tiles(by_texture)


var _stage_mesh := StageMesh.new()


func _flush_tiles(by_texture: Dictionary) -> void:
	for tex: Texture2D in by_texture:
		for tile: Array in by_texture[tex]:
			_stage_mesh.picture(tile[1], tile[2])
		_stage_mesh.flush(_ci, tex)
	by_texture.clear()


func _paint_backdrop() -> void:
	if not _scenery_on:
		return
	var from := Time.get_ticks_usec()
	_ci = _backdrop
	_draw_backdrop(_scenery_arena, _scenery_size)
	_ci = self
	_add_time("sky and layers", Time.get_ticks_usec() - from)


func _paint_stage() -> void:
	if not _scenery_on:
		return
	var from := Time.get_ticks_usec()
	var origin := _origin
	var ppm := _ppm
	_origin = _stage_origin
	_ppm = _stage_ppm
	_ci = _stage
	_draw_stage(_scenery_arena)
	_ci = self
	_origin = origin
	_ppm = ppm
	_add_time("platforms", Time.get_ticks_usec() - from)


func _add_time(part: String, usec: int) -> void:
	profile[part] = int(profile.get(part, 0)) + usec
	draw_usec_total += usec


func _start_layers() -> void:
	if _white == null and is_inside_tree():
		# Behind this node, in this order: the backdrop, then the platforms.
		_backdrop = Node2D.new()
		_backdrop.show_behind_parent = true
		add_child(_backdrop)
		_backdrop.draw.connect(_paint_backdrop)
		_stage = Node2D.new()
		_stage.show_behind_parent = true
		add_child(_stage)
		_stage.draw.connect(_paint_stage)
		_chip_layer = Node2D.new() # over all this node draws, under the lights as before
		add_child(_chip_layer)
		_glow = Node2D.new()
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_glow.material = add
		add_child(_glow)
		_glow.draw.connect(_draw_glow)
		_white = Node2D.new()
		var shader := Shader.new()
		shader.code = WHITE_SHADER
		var paint := ShaderMaterial.new()
		paint.shader = shader
		_white.material = paint
		add_child(_white)
		_white.draw.connect(_draw_white)
	_layers_drawn = not _white_jobs.is_empty() or not _glow_jobs.is_empty()
	_white_jobs.clear()
	_glow_jobs.clear()
	_chips_shown = 0


## Has the layers draw this frame's work (or wipe last frame's).
func _end_layers() -> void:
	if _white == null:
		return
	_hide_chips(_chips_shown) # those no HUD strip asked for this frame
	if _layers_drawn or not _white_jobs.is_empty():
		_white.queue_redraw()
	if _layers_drawn or not _glow_jobs.is_empty():
		_glow.queue_redraw()


func _draw_white() -> void:
	var from := Time.get_ticks_usec()
	# One texel off screen every time, so the shader is built before the first hit needs it.
	_white.draw_texture_rect(soft_texture(), Rect2(-8.0, -8.0, 1.0, 1.0), false)
	for job: Array in _white_jobs:
		var painter: FighterPainter = job[0]
		painter.draw(_white, job[1], job[2], job[3], job[4], job[5], job[6], Color.WHITE, job[7], job[8], job[9])
	_add_time("hit whites", Time.get_ticks_usec() - from)


func _draw_glow() -> void:
	var from := Time.get_ticks_usec()
	var tex := soft_texture()
	for k in range(0, _glow_jobs.size(), 3):
		var at: Vector2 = _glow_jobs[k]
		var radius: float = _glow_jobs[k + 1]
		_glow.draw_texture_rect(tex, Rect2(at.x - radius, at.y - radius, radius * 2.0, radius * 2.0), false, _glow_jobs[k + 2])
	_add_time("lights", Time.get_ticks_usec() - from)


# ---- the arena's mood: the danger at its sides, and what drifts in its air ----

const DANGER_NEAR := 3.0   # metres from a side's blast line at which its band starts to pulse
const DANGER_WIDTH := 1.6  # metres the band fades over, into the arena
const DANGER_SEEN := 4.0   # a line this far outside the screen still shows at the screen's edge


## The sides you are knocked out past: a red band at each side's blast line, faint at rest and
## pulsing twice a second while anyone is near it. With the follow camera the line itself is
## outside the screen, so the band is drawn at the screen's edge, fainter the further off the line.
func _draw_danger(size: Vector2) -> void:
	var zone := rules.stage.blast_zone
	var lo := Fx.to_float(zone.min_x)
	var hi := Fx.to_float(zone.max_x)
	var near_lo := false
	var near_hi := false
	for f in state.fighters:
		if not f.is_active():
			continue
		var x := Fx.to_float(f.pos_x)
		near_lo = near_lo or x - lo < DANGER_NEAR
		near_hi = near_hi or hi - x < DANGER_NEAR
	_danger_side(lo, 1.0, near_lo, size)
	_danger_side(hi, -1.0, near_hi, size)


func _danger_side(line: float, inward: float, near: bool, size: Vector2) -> void:
	var sx := _origin.x + line * _ppm
	var edge := 0.0 if inward > 0.0 else size.x
	var outside := (edge - sx) * inward # pixels the line is past the screen's edge
	var shown := 1.0
	if outside > 0.0:
		shown = 1.0 - clampf(outside / (DANGER_SEEN * _ppm), 0.0, 1.0)
		sx = edge
	if shown <= 0.0:
		return
	var level := (0.42 + 0.22 * sin(_draws * 0.21)) if near else 0.16
	var deep := Color(DANGER, level * shown)
	var none := Color(DANGER, 0.0)
	var top := _bar_bottom
	var w := DANGER_WIDTH * _ppm * inward
	_grad_quad(Vector2(sx, top), Vector2(sx + w, top), Vector2(sx + w, size.y), Vector2(sx, size.y), deep, none, none, deep)
	if outside <= 0.0:
		# Past the line: out.
		draw_rect(Rect2(minf(edge, sx), top, absf(sx - edge), size.y - top), Color(DANGER, level * shown * 0.85))
		draw_line(Vector2(sx, top), Vector2(sx, size.y), Color(DANGER.lightened(0.25), minf(1.0, level * 2.2) * shown), 3.0)


const AMBIENT_MOTES := 1
const AMBIENT_LEAVES := 2
const AMBIENT_EMBERS := 3
const AMBIENT_FIREFLIES := 4
const AMBIENT_MAX := 36
const AMBIENT_CROWD := 20 # in a crowd of more than BACKDROP_MAX


## Reads the stage's mood once: the colour of the dust fighters raise (its ground, paled), and
## what drifts in its air. An arena may say ("ambient": motes, leaves, embers, fireflies or none in
## arena.json); otherwise by its sky: fireflies under a dark one, embers under a red or orange one,
## leaves under a green one, dust motes in daylight.
func _read_mood() -> void:
	var id := rules.stage.id
	if id == _mood_for:
		return
	_mood_for = id
	_dust_c = Color(0.86, 0.82, 0.74)
	_ambient = 0
	if not _arena_stage():
		return
	var arena := ArtLibrary.arena(id)
	if arena.is_empty():
		return
	var sky := Color(str(arena.get("sky", "#1a1626")))
	var ground := Color(str(arena["ground"])) if arena.has("ground") else sky.darkened(0.55)
	_dust_c = ground.lerp(Color(1.0, 0.97, 0.9), 0.6)
	_ambient = ambient_for(sky, str(arena.get("ambient", "")))
	match _ambient:
		AMBIENT_LEAVES:
			_ambient_c = Color("d9a441").lerp(ground, 0.25)
		AMBIENT_EMBERS:
			_ambient_c = Color("ffb347")
		AMBIENT_FIREFLIES:
			_ambient_c = Color("eaff8a")
		_:
			_ambient_c = Color(1.0, 0.97, 0.86)


## What drifts under this sky (AMBIENT_*, 0 for nothing): what the arena asked for, else by the sky.
static func ambient_for(sky: Color, asked: String) -> int:
	match asked:
		"none":
			return 0
		"motes":
			return AMBIENT_MOTES
		"leaves":
			return AMBIENT_LEAVES
		"embers":
			return AMBIENT_EMBERS
		"fireflies":
			return AMBIENT_FIREFLIES
	if sky.get_luminance() < 0.2:
		return AMBIENT_FIREFLIES
	if sky.s > 0.35 and (sky.h < 0.1 or sky.h > 0.8):
		return AMBIENT_EMBERS
	if sky.s > 0.25 and sky.h > 0.2 and sky.h < 0.5:
		return AMBIENT_LEAVES
	return AMBIENT_MOTES


## What drifts in the arena's air, behind the platforms: a few dozen specks whose places are worked
## out from the clock alone (nothing is kept or made per frame), sliding a little against the
## camera so they sit between the far wall and the fight.
func _draw_ambient(size: Vector2) -> void:
	if not ambient_enabled or _ambient == 0:
		return
	var n := AMBIENT_CROWD if state != null and state.fighters.size() > BACKDROP_MAX else AMBIENT_MAX
	var now := Time.get_ticks_msec() * 0.001
	var top := _bar_bottom
	var tall := size.y - top
	var slide := _cam.x * _ppm * 0.45 / size.x
	var scale := clampf(size.y / 1080.0, 0.6, 1.6)
	var soft := soft_texture()
	for k in n:
		var r1 := _rand01(71, k)
		var r2 := _rand01(113, k)
		var r3 := _rand01(197, k)
		var px := 0.0
		var py := 0.0
		var alpha := 0.0
		var dot := (2.5 + 3.5 * r3) * scale
		match _ambient:
			AMBIENT_LEAVES:
				py = fposmod(r2 + now * (0.035 + 0.03 * r3), 1.0)
				px = fposmod(r1 + now * 0.012 + sin(now * (0.7 + r3) + k) * 0.02 - slide, 1.0)
				alpha = 0.75 * sin(py * PI)
				dot *= 1.8
			AMBIENT_EMBERS:
				py = 1.0 - fposmod(r2 + now * (0.03 + 0.05 * r3), 1.0)
				px = fposmod(r1 + sin(now * (0.9 + r3) + k) * 0.015 - slide, 1.0)
				alpha = py * (0.5 + 0.4 * sin(now * 7.0 * (0.5 + r3) + k))
			AMBIENT_FIREFLIES:
				px = fposmod(r1 + sin(now * 0.21 * (0.5 + r3) + k * 1.7) * 0.05 - slide, 1.0)
				py = 0.25 + 0.7 * fposmod(r2 + cos(now * 0.17 * (0.5 + r1) + k) * 0.06, 1.0)
				alpha = maxf(0.0, sin(now * (0.8 + 1.2 * r3) + k * 2.1)) * 0.9
			_:
				px = fposmod(r1 + now * 0.006 * (0.4 + r3) + sin(now * 0.3 + k) * 0.01 - slide, 1.0)
				py = 1.0 - fposmod(r2 + now * 0.008 * (0.3 + r1), 1.0)
				alpha = (0.22 + 0.3 * r3) * (0.6 + 0.4 * sin(now * (0.6 + r1) + k)) * sin(py * PI)
		if alpha <= 0.02:
			continue
		var at := Vector2(px * size.x, top + py * tall)
		if _ambient == AMBIENT_LEAVES:
			_ci.draw_set_transform(at, now * (1.0 + r3) + k, Vector2(1.0, 0.5))
			_ci.draw_rect(Rect2(-dot * 0.5, -dot * 0.5, dot, dot), Color(_ambient_c.lerp(Color("c7562b"), r1 * 0.6), alpha))
			_ci.draw_set_transform_matrix(Transform2D.IDENTITY)
			continue
		# Soft dots (one small texture, so they batch); embers and fireflies with a hard bright core.
		var glow := dot * (2.6 if _ambient == AMBIENT_FIREFLIES else 1.7)
		_ci.draw_texture_rect(soft, Rect2(at.x - glow, at.y - glow, glow * 2.0, glow * 2.0), false, Color(_ambient_c, alpha))
		if _ambient == AMBIENT_FIREFLIES or _ambient == AMBIENT_EMBERS:
			_ci.draw_rect(Rect2(at.x - dot * 0.3, at.y - dot * 0.3, dot * 0.6, dot * 0.6), Color(1, 1, 1, alpha))


## The arrow over your own fighter while _mark_you runs (the start of the match, and after each of
## your respawns): white, edged dark, bouncing over your name tag, so you find yourself in fifteen.
func _draw_you_marker(size: Vector2) -> void:
	var left := _you_until - _draws
	if left <= 0 or hide_tags or state.match_over:
		return
	var i := _you()
	if i < 0 or i >= state.fighters.size() or not state.fighters[i].is_active() or _seen_alpha(i) <= 0.0:
		return
	var f := state.fighters[i]
	var feet := _screen_point(f.pos_x, f.pos_y)
	var top := float(_tag_tops.get(i, feet.y - HEAD_ABOVE * _ppm))
	var k := 1.3 if _touch_text() else 1.0
	var shown := minf(1.0, left / 14.0)
	var tip := Vector2(clampf(feet.x, 30.0, size.x - 30.0), maxf(_bar_bottom + 50.0 * k, top - 8.0 - absf(sin(_draws * 0.2)) * 16.0 * k))
	var half := 20.0 * k
	var tall := 26.0 * k
	_quad[0] = tip
	_quad[1] = tip + Vector2(-half, -tall)
	_quad[2] = tip + Vector2(0.0, -tall * 0.62)
	_quad[3] = tip + Vector2(half, -tall)
	draw_colored_polygon(_quad, Color(1, 1, 1, shown))
	draw_polyline(_quad, Color(0, 0, 0, 0.85 * shown), 3.0, true)
	draw_line(_quad[3], _quad[0], Color(0, 0, 0, 0.85 * shown), 3.0, true)


## Your fighter's index: a room's you_index, else the fighter tagged YOU or AUTO; -1 with none.
func _you() -> int:
	if you_index >= 0:
		return you_index
	for k in tags.size():
		if tags[k] == "YOU" or tags[k] == "AUTO":
			return k
	return -1


## Outside the painting (rooms v1, 2.5), after the back layers: above the art's top the arena's sky,
## the painting fading into it over its top SKY_FADE metres (an eased fade, so neither end shows a
## line); below the art's bottom its ground colour, darkening by half downwards; past the painted
## sides the "out" zone, the mirrored art dimmed into OUT_DIM over OUT_FADE metres. Arenas without
## skyTop / ground use sky and sky darkened.
func _draw_beyond_art(arena: Dictionary, sky: Color, sky_top: Color, size: Vector2) -> void:
	var ground := Color(str(arena["ground"])) if arena.has("ground") else sky.darkened(0.55)
	var art_top := _level_point(0.0, 0.0).y
	if art_top > 0.0:
		_draw_sky_above(sky_top, art_top, size)
		var fade := SKY_FADE * _ppm
		for k in SKY_FADE_STEPS:
			var t0 := float(k) / SKY_FADE_STEPS
			var t1 := float(k + 1) / SKY_FADE_STEPS
			var y0 := art_top + fade * t0
			var y1 := art_top + fade * t1
			var c0 := Color(sky_top, 1.0 - smoothstep(0.0, 1.0, t0))
			var c1 := Color(sky_top, 1.0 - smoothstep(0.0, 1.0, t1))
			_grad_quad(Vector2(0, y0), Vector2(size.x, y0), Vector2(size.x, y1), Vector2(0, y1), c0, c0, c1, c1)
	var art_bottom := _level_point(0.0, LEVEL_HEIGHT).y
	if art_bottom < size.y:
		var dark := ground.darkened(0.5)
		_grad_quad(Vector2(0, art_bottom - 1.0), Vector2(size.x, art_bottom - 1.0), Vector2(size.x, size.y), Vector2(0, size.y), ground, ground, dark, dark)
	var clear := Color(OUT_DIM, 0.0)
	var band := OUT_FADE * _ppm
	for k in 2:
		var side := k * 2 - 1
		var edge := _origin.x + side * _half_w() * _ppm
		if (side < 0 and edge <= 0.0) or (side > 0 and edge >= size.x):
			continue # the side is off screen
		var outer := edge + side * band
		_grad_quad(Vector2(edge, 0), Vector2(outer, 0), Vector2(outer, size.y), Vector2(edge, size.y), clear, OUT_DIM, OUT_DIM, clear)
		var far := 0.0 if side < 0 else size.x
		if (side < 0 and outer > 0.0) or (side > 0 and outer < size.x):
			_ci.draw_rect(Rect2(minf(outer, far), 0.0, absf(far - outer), size.y), OUT_DIM)


## The sky above the painting, from the screen's top down to y = art_top: skyTop at the painting's
## edge, deepening to sky_deep(skyTop) SKY_GRADIENT metres higher, so the band over a 16:9 or 4:3
## big level reads as sky rather than a flat panel (final round).
func _draw_sky_above(sky_top: Color, art_top: float, size: Vector2) -> void:
	var deep := sky_deep(sky_top)
	var reach := SKY_GRADIENT * _ppm
	var top_y := maxf(0.0, art_top - reach)
	var top_colour := sky_top.lerp(deep, (art_top - top_y) / reach)
	if top_y > 0.0:
		_ci.draw_rect(Rect2(0.0, 0.0, size.x, top_y + 1.0), deep)
	_grad_quad(Vector2(0, top_y), Vector2(size.x, top_y), Vector2(size.x, art_top + 1.0), Vector2(0, art_top + 1.0), top_colour, top_colour, sky_top, sky_top)


## The tone the sky deepens to above the painting: a little darker and more saturated than skyTop,
## as a real sky is overhead.
static func sky_deep(sky_top: Color) -> Color:
	return Color.from_hsv(sky_top.h, clampf(sky_top.s * 1.12, 0.0, 1.0), sky_top.v * 0.8)


## The arena's three hazards in their art, by where each is in its cycle (Hazards): resting,
## warning (it shakes under a "!"), active, cooling down. With hazards off they rest.
func _draw_hazards(font: Font, arena: Dictionary) -> void:
	var stage := rules.stage
	var frame := state.frame if state != null else 0
	var list: Array = arena.get("hazards", [])
	for k in stage.hazard_kinds.size():
		var phase := Hazards.phase_name(frame, k) if rules.hazards and state != null else "idle"
		var zone := _screen_rect(stage.hazard_zones[k])
		var foot := Vector2(zone.get_center().x, zone.end.y)
		var warn := phase == "warning"
		if k < list.size():
			var h: Dictionary = list[k]
			var file: Variant = h.get("states", {}).get(phase, null)
			var tex := ArtLibrary.arena_texture(stage.id, str(file)) if file != null else null
			if tex != null:
				var w := float(h.get("w", 160)) / LEVEL_PX_PER_M * _ppm
				var hh := float(h.get("h", 160)) / LEVEL_PX_PER_M * _ppm
				var shake := sin(frame * 1.7) * _ppm * 0.05 if warn else 0.0
				draw_texture_rect(tex, Rect2(foot.x - w / 2 + shake, foot.y - hh, w, hh), false)
			else:
				draw_rect(zone, Color(DANGER, 0.35 if phase == "active" else 0.12))
		else:
			draw_rect(zone, Color(DANGER, 0.35 if phase == "active" else 0.12))
		if warn and frame % 16 < 10:
			_text(font, "!", foot.x, zone.position.y - 8.0, int(maxf(28.0, _ppm * 0.9)), GOLD)
		elif phase == "active":
			# What it does, at a glance: up for a launch pad, sideways for a pusher, a burst for a striker.
			var c := Color(1, 1, 1, 0.55 + 0.25 * sin(frame * 0.6))
			var mid := zone.get_center()
			match stage.hazard_kinds[k]:
				Hazards.LAUNCH:
					_draw_chevrons(mid, Vector2.UP, c)
				Hazards.PUSH:
					_draw_chevrons(mid, Vector2(stage.hazard_dirs[k], 0), c)
				_:
					_draw_burst(mid, _ppm * 0.9, 8, Color(DANGER, c.a), maxf(3.0, _ppm * 0.07))


## Three chevrons marching along `dir`: which way a launch pad or pusher sends you.
func _draw_chevrons(mid: Vector2, dir: Vector2, color: Color) -> void:
	var side := Vector2(-dir.y, dir.x)
	var step := _ppm * 0.45
	var march := fmod((state.frame if state != null else 0) * 0.06, 1.0) * step
	for n in 3:
		var tip := mid + dir * (step * (n - 1) + march)
		var arm := _ppm * 0.28
		draw_polyline(PackedVector2Array([tip - dir * arm + side * arm, tip, tip - dir * arm - side * arm]), color, maxf(3.0, _ppm * 0.08), true)


## Rays around a point: the plain spark, and the KO burst.
func _draw_burst(at: Vector2, reach: float, rays: int, color: Color, width: float) -> void:
	for r in rays:
		var dir := Vector2.from_angle(TAU * r / rays + 0.3)
		draw_line(at + dir * reach * 0.45, at + dir * reach, color, width, true)


## The KO feed: who knocked out whom, the killer and the victim each in their colour, newest at the
## bottom, fading after 4 s. Under touch it sits in the band under the floor line, between the move
## pad and the right-hand buttons (TouchControls.free_band), where it covers nobody. Otherwise it
## runs down the right side under the scene's top-right buttons (hud_top_inset), on a light plate,
## and a line goes faint while a fighter is behind it (review of rooms v1).
func _draw_feed(font: Font, size: Vector2) -> void:
	if _feed.is_empty():
		return
	var band := TouchControls.free_band(size) if touch_layout else Rect2()
	var in_band := touch_layout and band.size.x >= 160.0
	var y := (band.position.y + 40.0) if in_band else maxf(_bar_bottom, hud_top_inset) + 34.0
	var right := band.end.x - 12.0 if in_band else size.x - BAR_MARGIN - 14.0
	var behind := [] if in_band else _fighter_rects()
	var keep: Array = []
	for e: Dictionary in _feed:
		var age := int(e["age"])
		var fade := 1.0 - clampf((age - 180.0) / 60.0, 0.0, 1.0)
		var killer := int(e["killer"])
		var victim := int(e["victim"])
		var parts: Array = [[_short_name(killer), _color_of(killer).lightened(0.25), true], ["  KO  ", Color.WHITE, false], [_short_name(victim), _color_of(victim).lightened(0.25), true]] \
			if killer >= 0 else [[_short_name(victim), _color_of(victim).lightened(0.25), true], [" fell", Color.WHITE, false]]
		var font_size := FEED_FONT
		var width := _parts_width(font, parts, font_size)
		if in_band:
			# Between the buttons the line must fit the band: names are cut before the type shrinks
			# far, so it never runs into a button (final round).
			var fitted := fit_feed_line(font, parts, band.size.x - 24.0)
			parts = fitted[0]
			font_size = fitted[1]
			width = fitted[2]
		# A new line slides in from the right (polish 1); in the band, between buttons, it fades in.
		var x := right - width + (1.0 - ease_in(age / float(EASE_FRAMES))) * (width + 60.0)
		var alpha := fade
		if in_band:
			x = maxf(right - width, band.position.x + 12.0)
			alpha *= ease_in(age / float(EASE_FRAMES))
		var plate := Rect2(x - 12.0, y - 26.0, width + 24.0, 34.0)
		for r: Rect2 in behind:
			if plate.intersects(r):
				alpha *= 0.35
				break
		draw_rect(plate, Color(0.05, 0.045, 0.07, (0.8 if in_band else 0.5) * alpha))
		for part: Array in parts:
			var c: Color = part[1]
			draw_string(font, Vector2(x, y), str(part[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(c, alpha))
			x += text_width(font, str(part[0]), font_size)
		y += 38.0
		e["age"] = age + 1
		if age + 1 < 240:
			keep.append(e)
	_feed = keep


## A KO feed line ([[text, colour, is a name], ...]) fitted to `room` pixels: at FEED_FONT if it
## fits; else with the names cut to TAG_NAME_MAX letters (short_tag_name); else in smaller type, down
## to FEED_MIN_FONT; else with the names cut shorter, to 3 letters and an ellipsis at least. Returns
## [parts, font size, width].
static func fit_feed_line(font: Font, parts: Array, room: float) -> Array:
	var font_size := FEED_FONT
	var width := _parts_width(font, parts, font_size)
	if width <= room:
		return [parts, font_size, width]
	parts = _cut_names(parts, TAG_NAME_MAX)
	width = _parts_width(font, parts, font_size)
	if width > room:
		font_size = maxi(FEED_MIN_FONT, int(font_size * room / width))
		width = _parts_width(font, parts, font_size)
	var letters := TAG_NAME_MAX - 1
	while width > room and letters >= 3:
		parts = _cut_names(parts, letters)
		width = _parts_width(font, parts, font_size)
		letters -= 1
	return [parts, font_size, width]


## The parts with each name cut to `most` letters (the last one an ellipsis).
static func _cut_names(parts: Array, most: int) -> Array:
	var out: Array = []
	for part: Array in parts:
		var text := str(part[0])
		var is_name := part.size() > 2 and bool(part[2])
		if is_name and text.length() > most:
			text = text.left(most - 1) + "…"
		out.append([text, part[1], is_name])
	return out


static func _parts_width(font: Font, parts: Array, font_size: int) -> float:
	var width := 0.0
	for part: Array in parts:
		width += text_width(font, str(part[0]), font_size)
	return width


## Each active fighter's body and tag on screen this frame (from the feet to HEAD_ABOVE up, 1.2 m
## wide), so overlays can go faint over them.
func _fighter_rects() -> Array:
	var out: Array = []
	if state == null:
		return out
	for f in state.fighters:
		if f.is_active():
			var feet := _screen_point(f.pos_x, f.pos_y)
			out.append(Rect2(feet.x - 0.6 * _ppm, feet.y - HEAD_ABOVE * _ppm, 1.2 * _ppm, HEAD_ABOVE * _ppm))
	return out


## "READY?" then "FIGHT!" over the first two seconds of a match. READY? rides in from the left on a
## slanted band edged in marigold and settles; FIGHT! slams in at more than twice its size on a gold
## band, shudders, and a white ring races out from it (the flash, the jolt and the gold streaks
## are started by _fight_hits on that frame).
func _draw_start_banner(font: Font, size: Vector2) -> void:
	if state.match_over or state.frame >= START_FRAMES:
		return
	var y := size.y * WINNER_Y
	if state.frame < FIGHT_FRAME:
		var e := ease_in(state.frame / float(EASE_FRAMES))
		var out := ease_in((state.frame - (FIGHT_FRAME - 5)) / 5.0) # it leaves to the right just before FIGHT!
		var swell := 1.3 - 0.3 * ease_in(state.frame / 12.0)
		_slant_band(size, y, 104.0, e, out, UiTheme.ACCENT, 1.0)
		var x := size.x * 0.5 - (1.0 - e) * size.x * 0.3 + out * size.x * 0.3
		_text(font, "READY?", x, y, int(72 * swell / 4.0) * 4, Color(1, 1, 1, e * (1.0 - out)))
		return
	var since := state.frame - FIGHT_FRAME
	var t := since / 60.0
	var slam := 2.2 - 1.2 * ease_in(since / 8.0)
	var fade := 1.0 - clampf((t - 0.6) / 0.4, 0.0, 1.0)
	var at := Vector2(size.x * 0.5, y)
	if since >= 8 and since < 20 and shake_enabled:
		at += Vector2(2.0 if since % 2 == 0 else -2.0, 2.0 if since % 4 < 2 else -2.0)
	if since < 26:
		var ring := since / 26.0
		draw_circle(Vector2(size.x * 0.5, y - 40.0), size.x * 0.55 * ease_out(ring), Color(1, 1, 1, 0.5 * (1.0 - ring)), false, 8.0 * (1.0 - ring) + 2.0, true)
	_slant_band(size, y, 150.0, 1.0, 0.0, GOLD, fade)
	# One font size, scaled while it slams in: each size would be its own glyphs, kept for good.
	draw_set_transform(Vector2(at.x, at.y + 14.0), 0.0, Vector2(slam, slam))
	_text_edged(font, "FIGHT!", 0.0, 0.0, 140, Color(1, 1, 1, fade), GOLD.darkened(0.15))
	draw_set_transform_matrix(Transform2D.IDENTITY)


## A dark band across the screen, slanted, edged top and bottom in `edge`: it comes in from the left
## as `arrive` goes 0 to 1 and leaves to the right as `leave` does.
func _slant_band(size: Vector2, baseline_y: float, height: float, arrive: float, leave: float, edge: Color, fade: float) -> void:
	var lean := height * 0.35
	var x0 := -lean + (size.x + 2.0 * lean) * leave
	var x1 := (size.x + lean) * arrive
	if x1 <= x0:
		return
	var top := baseline_y - height * 0.72
	var bottom := top + height
	var fill := Color(UiTheme.PANEL, 0.78 * fade)
	_grad_quad(Vector2(x0 + lean, top), Vector2(x1 + lean, top), Vector2(x1 - lean, bottom), Vector2(x0 - lean, bottom), fill, fill, fill, fill)
	draw_line(Vector2(x0 + lean, top), Vector2(x1 + lean, top), Color(edge, fade), 5.0, true)
	draw_line(Vector2(x0 - lean, bottom), Vector2(x1 - lean, bottom), Color(edge, fade), 5.0, true)


## Big text on a dark band across the screen.
func _banner(font: Font, text: String, size: Vector2, baseline_y: float, font_size: int, color: Color, fade := 1.0) -> void:
	draw_rect(Rect2(0.0, baseline_y - font_size * 0.95, size.x, font_size * 1.3), Color(0.05, 0.045, 0.07, 0.5 * fade))
	_text(font, text, size.x / 2, baseline_y, font_size, color)


# ---- health (polish v1) ----

const HEALTH_FULL := Color("5ee07a")
const HEALTH_MID := Color("ffd23f")
const HP_HOLD_FRAMES := 28     # the health bar's pale part waits this long after a hit, then drains
const HP_DRAIN := 1.4          # health a frame


## What a fighter's number says: its health with health on, else its Josh % (GDD B2).
func vital_text(f: Fighter) -> String:
	return str(health_left(f)) if rules.health > 0 else "%d%%" % f.josh


## Health left, 0 to rules.health.
func health_left(f: Fighter) -> int:
	return clampi(rules.health - f.josh, 0, rules.health)


## Its colour: with health green when full, gold at half, red near none; else white turning red as
## Josh climbs.
func vital_color(f: Fighter) -> Color:
	if rules.health > 0:
		return health_color(float(health_left(f)) / rules.health)
	return Color.WHITE.lerp(DANGER, clampf(f.josh / DANGER_JOSH, 0.0, 1.0))


static func health_color(part: float) -> Color:
	if part > 0.5:
		return HEALTH_MID.lerp(HEALTH_FULL, (part - 0.5) / 0.5)
	return DANGER.lerp(HEALTH_MID, clampf((part - 0.15) / 0.35, 0.0, 1.0))


## A health bar in r: a dark track, the pale part just lost (holding after a hit, then draining),
## the health left in its colour with a light top edge, a dark rim; it pulses when nearly gone.
func _draw_health_bar(r: Rect2, i: int, f: Fighter, alpha: float) -> void:
	var total := float(rules.health)
	var left := float(health_left(f)) / total
	var was := clampf((total - float(_hp_lag.get(i, f.josh))) / total, 0.0, 1.0)
	_ci.draw_rect(r.grow(1.5), Color(0, 0, 0, 0.75 * alpha))
	_ci.draw_rect(r, Color(0.16, 0.13, 0.18, 0.95 * alpha))
	if was > left:
		_ci.draw_rect(Rect2(r.position.x + r.size.x * left, r.position.y, r.size.x * (was - left), r.size.y), Color(1.0, 0.93, 0.8, 0.9 * alpha))
	if left > 0.0:
		var c := health_color(left)
		if left <= 0.25:
			c = c.lerp(Color.WHITE, 0.35 * (0.5 + 0.5 * sin(_draws * 0.35)))
		var fill := Rect2(r.position, Vector2(r.size.x * left, r.size.y))
		_ci.draw_rect(fill, Color(c, alpha))
		_ci.draw_rect(Rect2(fill.position, Vector2(fill.size.x, maxf(1.0, fill.size.y * 0.35))), Color(1, 1, 1, 0.3 * alpha))


## One match frame of the health bars' pale part: it holds after a hit, then drains to the real
## health; healing or a new life snaps it there. The lag is a Josh, trailing below the real one.
func _ease_health(n: int) -> void:
	for i in n:
		var josh := float(state.fighters[i].josh)
		var lag := float(_hp_lag.get(i, josh))
		var hold := int(_hp_hold.get(i, 0))
		if josh <= lag or not state.fighters[i].is_active():
			lag = josh
		elif hold > 0:
			_hp_hold[i] = hold - 1
		else:
			lag = minf(josh, lag + HP_DRAIN)
		_hp_lag[i] = lag


# ---- strikes and knock-outs (polish v1) ----

const HIT_FLASH_FRAMES := 2    # a hit's white flash, before the red of the freeze
const HEAVY_HIT := 14          # damage from which a hit also flashes the screen and punches the camera in
const SOLID_HIT := 8           # damage from which a hit throws sparks
const TRAIL_SPEED := 0.16      # metres a frame: launched faster than this leaves fading copies
const TRAIL_COPIES := 4
const TRAIL_GAP := 1.6         # frames of flight between copies
const DAMAGE_FRAMES := 46
const DAMAGE_JOIN_FRAMES := 24
## A number starts beside the fighter's head (this far to its side and up from the feet) and rises
## about a metre from there, so it stays under the name tags, which sit 2.6 m up.
const DAMAGE_ASIDE := 0.75
const DAMAGE_UP := 1.35
const DAMAGE_TICK_JOIN := 40   # a tick (poison, the ring) joins the number for this long, quietly
const SOUL_FRAMES := 84        # a knocked-out fighter's flash and rise
# ---- the fun pass (fun_5 C): bigger shouts and shakes, the bucket, home runs, bombs, the hole ----
const HIT_SHAKE_MOST := 18.0   # a blow's shake, at most (pixels)
const SHOUT_SHAKE := 14.0      # a sweet spot's shout
const SHOUT_SIZE := 2.0        # a shout word's size (34 px a unit at its peak, in 8 px steps)
const CLANG := Color("ffd23f")
const FEATHER := Color("fff6e6") # the Chicken's pop
const BUCKET_FLY_FRAMES := 30  # the kicked-off bucket's spin trail (the real one is the loose item)
const BANNER_FRAMES := 75      # HOME RUN!
const TWINKLE_FRAMES := 40     # the star where a batted fighter left the screen
const SOOT_FRAMES := 90        # a blackened face after a blast
const SOOT := Color(0.35, 0.3, 0.3)
const SCORCH_FRAMES := 180
const SCORCH_MOST := 6
const MUSHROOM_FRAMES := 40
const SHOCKWAVE_FRAMES := 14
const IMPLODE_FRAMES := 8      # a black hole's last frames before it bursts: a ring racing in
const HOLE_DARK := Color(0.07, 0.02, 0.12)
const HOLE_GLOW := Color("c79bff")
const SOUL_FLASH := 0.12       # the part of it they flash, still standing
const SOUL_RISE := 7.0         # metres they float up
const SOUL_WISPS := 18


## The damage rising off fighter i: a hit within DAMAGE_JOIN_FRAMES of the last adds to its number,
## so a combo counts up ("-7", "-15", "-26") instead of stacking numbers. A tick (poison, a burn,
## the ring: `struck` false) adds to the number quietly for longer, without starting it over. Each
## number takes a place clear of the other fighters' numbers (_damage_lane) and drifts to one side
## as it rises, so two never read as one ("-7" "-7" as "-77"). `heal`: health given back, in green.
func _add_damage(i: int, x: float, y: float, hurt: int, struck := true, heal := false) -> void:
	if not heal:
		var join := DAMAGE_JOIN_FRAMES if struck else DAMAGE_TICK_JOIN
		for fx: Dictionary in _fx:
			if str(fx["kind"]) == "dmg" and int(fx["i"]) == i and not bool(fx["heal"]) and int(fx["age"]) < join:
				fx["amount"] = int(fx["amount"]) + hurt
				if struck:
					fx["age"] = 0
				fx["x"] = x + float(fx["drift"]) * DAMAGE_ASIDE
				fx["y"] = _damage_lane(fx, float(fx["x"]), y + DAMAGE_UP)
				return
	var drift := 1.0 if (i + state.frame / 7) % 2 == 0 else -1.0
	var fx := {"kind": "dmg", "i": i, "x": x + drift * DAMAGE_ASIDE, "y": y + DAMAGE_UP, "age": 0, "life": DAMAGE_FRAMES, "amount": hurt, "size": 1.0,
		"drift": drift, "heal": heal, "edge": HEALTH_FULL.darkened(0.6) if heal else _color_of(i).darkened(0.5)}
	if heal:
		fx["y"] = y + DAMAGE_UP + 0.7
	fx["y"] = _damage_lane(fx, float(fx["x"]), float(fx["y"]))
	_push_fx(fx)


## A height (metres) for a number at (x, y) clear of every other number: a line higher, up to three
## times, while another is within a number's width across and a line up or down. A line is 0.7 m,
## or the number's own height where the camera is far out and the type is big beside the fighters.
func _damage_lane(mine: Dictionary, x: float, y: float) -> float:
	var px := damage_px(int(mine["amount"])) * float(mine["size"]) * (1.25 if _touch_text() else 1.0) * _damage_zoom()
	var line := maxf(0.7, px * 0.9 / maxf(_ppm, 1.0))
	var wide := maxf(1.4, px * 1.9 / maxf(_ppm, 1.0))
	for tries in 3:
		var clash := false
		for fx: Dictionary in _fx:
			if not is_same(fx, mine) and str(fx["kind"]) == "dmg" and absf(float(fx["x"]) - x) < wide and absf(float(fx["y"]) - y) < line * 0.85:
				clash = true
				break
		if not clash:
			break
		y += line
	return y


## A damage number's type size by its amount: four steps.
static func damage_px(amount: int) -> float:
	return 30.0 if amount < 6 else (44.0 if amount < 15 else (60.0 if amount < 25 else 76.0))


## Numbers shrink a little where the camera is far out (a room's whole level), so they stay in
## scale with the fighters.
## In three steps, so the follow camera's easing doesn't ask for a new font size every frame.
func _damage_zoom() -> float:
	var zoom := _ppm / 60.0
	return 0.72 if zoom < 0.8 else (0.86 if zoom < 0.94 else 1.0)


## Fighter i was knocked out: the number still rising off them goes at once, so it doesn't sit on
## the KO burst.
func _fade_damage(i: int) -> void:
	for fx: Dictionary in _fx:
		if str(fx["kind"]) == "dmg" and int(fx["i"]) == i:
			fx["age"] = maxi(int(fx["age"]), int(fx["life"]) - 5)


## Whether a knock-out at (x, y) metres was where the fighter stood, not off an edge: a metre or
## more inside the blast zone.
func _died_in_place(x: float, y: float) -> bool:
	var zone := rules.stage.blast_zone
	return x > Fx.to_float(zone.min_x) + 1.0 and x < Fx.to_float(zone.max_x) - 1.0 and y > Fx.to_float(zone.min_y) + 1.0 and y < Fx.to_float(zone.max_y) - 1.0


## Where a blow landed: a soft dark patch so it reads on a pale wall, a light for a heavy one, and the
## burst of that kind of hit (ImpactFx).
func _draw_impact(fx: Dictionary, at: Vector2, t: float, front: bool) -> void:
	var c: Color = fx["color"]
	var m := maxf(_ppm * float(fx["size"]), IMPACT_MIN_PX)
	var floor_y := float(fx["floor"])
	if t < 0.3 and not front:
		_soft(at, m * 1.1, Color(0.04, 0.03, 0.07, 0.3 * (1.0 - t / 0.3)))
		if bool(fx["heavy"]):
			_light(at, m * 1.6, Color(c.lerp(Color.WHITE, 0.5), 0.7 * (1.0 - t / 0.3)))
	ImpactFx.draw(self, front, str(fx["type"]), at, m, float(fx["dir"]), int(fx["age"]), int(fx["seed"]),
		_origin.y - floor_y * _ppm if floor_y != -INF else INF, c, fx["splash"])


const IMPACT_MIN_PX := 26.0 # a burst still reads in a big room's whole-level view
const CRACK_REACH := 1.2    # metres over the floor within which a crushing blow cracks it


## The damage rising off a fighter, coloured and sized by how hard it was (four sizes; from 15 up
## it pops in big and settles), edged in the fighter's own colour, drifting to its side as it
## rises. Health given back is green, with a plus.
func _draw_damage(font: Font, fx: Dictionary, at: Vector2, t: float) -> void:
	var amount := int(fx["amount"])
	var age := int(fx["age"])
	var heal := bool(fx["heal"])
	var c := Color.WHITE if amount < 10 else (GOLD if amount < 22 else DANGER.lightened(0.1))
	if heal:
		c = HEALTH_FULL.lightened(0.15)
	var base := damage_px(amount) * _damage_zoom()
	var pop := 1.0
	if age < 6:
		pop = 1.6 if amount >= 15 or heal else 1.2
		if age >= 3:
			pop = 1.0 + (pop - 1.0) * 0.5
	# In steps of 4: every size (with its two outlines) is glyphs the font keeps for good.
	var font_size := maxi(12, int(base * pop * float(fx["size"]) * (1.25 if _touch_text() else 1.0) / 4.0 + 0.5) * 4)
	var fade := 1.0 - clampf((t - 0.6) / 0.4, 0.0, 1.0)
	var text := ("-%d" % amount) if rules.health > 0 else ("+%d%%" % amount)
	if heal:
		text = "+%d" % amount
	var edge: Color = fx["edge"]
	_text_edged(font, text, at.x + float(fx["drift"]) * ease_out(t) * _ppm * 0.6, at.y - ease_out(t) * _ppm * 0.75, font_size, Color(c, fade), edge)


## A fighter knocked out where they stood: a white flash where they are, then their body floats up
## into the sky, thinning, glowing and fading, in a column of light, shedding wisps.
func _draw_soul(fx: Dictionary, at: Vector2, t: float) -> void:
	var i := int(fx["i"])
	var c: Color = fx["color"]
	var up := clampf((t - SOUL_FLASH) / (1.0 - SOUL_FLASH), 0.0, 1.0)
	var rise := up * up * SOUL_RISE * _ppm
	var feet := at - Vector2(0.0, rise)
	var age := int(fx["age"])
	# A pool of shade around them for the first moments, so the pale body reads in a crowd.
	if age < 22:
		_soft(at + Vector2(0.0, -0.9 * _ppm), 2.6 * _ppm, Color(0.03, 0.02, 0.06, 0.5 * (1.0 - age / 22.0)))
	# The light column, from where they stood up past the top of the screen.
	var glow := (1.0 - up) * minf(1.0, t / SOUL_FLASH)
	if glow > 0.01:
		var half := _ppm * (0.55 + 0.35 * up)
		var pale := c.lerp(Color.WHITE, 0.6)
		_grad_quad(Vector2(at.x - half, at.y), Vector2(at.x + half, at.y), Vector2(at.x + half * 0.4, -50.0), Vector2(at.x - half * 0.4, -50.0),
			Color(pale, 0.34 * glow), Color(pale, 0.34 * glow), Color(pale, 0.0), Color(pale, 0.0))
	# A ring on the ground where they fell.
	if t < 0.45:
		var ring := t / 0.45
		draw_set_transform(at, 0.0, Vector2(1.0, 0.3))
		draw_circle(Vector2.ZERO, _ppm * (0.4 + 1.6 * ring), Color(c.lightened(0.3), 0.8 * (1.0 - ring)), false, maxf(3.0, _ppm * 0.1), true)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	# The body.
	var painter := _painter(i) if i < fighter_characters.size() else null
	if painter != null:
		var px := _ppm / ART_PX_PER_M
		var tint := Color(2.6, 2.6, 2.6) if t < SOUL_FLASH else Color.WHITE.lerp(Color(1.35, 1.45, 1.7), minf(1.0, up * 2.0))
		var stretch := Vector2(1.1, 0.92) if t < SOUL_FLASH else Vector2(1.0 - 0.5 * up, 1.0 + 0.45 * up)
		var sway := Vector2(sin(up * 9.0) * 0.12 * _ppm * up, 0.0)
		if t < SOUL_FLASH and shake_enabled:
			sway.x += 4.0 if age % 2 == 0 else -4.0 # the killing blow's shudder
		painter.draw(self, feet + sway, px, int(fx["facing"]), str(fx["clip"]), int(fx["frame"]), 1.0 - up * up * up, tint, stretch)
		if t < SOUL_FLASH:
			_white_job(painter, feet + sway, px, int(fx["facing"]), str(fx["clip"]), int(fx["frame"]), 0.9, stretch)
	# Wisps peeling off and drifting up faster than the body.
	var seed := i * 97 + 11
	for k in SOUL_WISPS:
		var start := _rand01(seed, k) * 0.5
		var w := (up - start) / (1.0 - start)
		if w <= 0.0 or w >= 1.0:
			continue
		var ox := (_rand01(seed + 3, k) - 0.5) * 1.3 * _ppm
		var oy := _rand01(seed + 5, k) * 1.8 * _ppm
		var lift := w * (2.5 + 3.5 * _rand01(seed + 7, k)) * _ppm
		var drift := sin(w * 6.0 + k) * 0.25 * _ppm
		var p := at + Vector2(ox + drift, -oy - lift - rise * 0.6)
		var r := _ppm * (0.05 + 0.1 * _rand01(seed + 9, k)) * (1.0 - w * 0.6)
		DiscArt.fill(self, p, r * 2.2, Color(c.lerp(Color.WHITE, 0.5), 0.18 * (1.0 - w)))
		DiscArt.fill(self, p, r, Color(1, 1, 1, 0.85 * (1.0 - w)))


## A steady pseudo-random number in [0, 1) for (seed, k): the same every frame, so effects don't flicker.
static func _rand01(seed: int, k: int) -> float:
	var v := sin(float(seed) * 12.9898 + float(k) * 78.233) * 43758.5453
	return v - floorf(v)


static func ease_out(t: float) -> float:
	return 1.0 - (1.0 - t) * (1.0 - t)


# ---- platform supports (polish v1) ----

const POST_W := 0.26           # metres
const POST_INSET := 0.5        # from each end of a platform
const POST_REACH := 7.0        # a support with further to go than this fades out...
const POST_FADE := 3.0         # ...over its last this many metres
const BRACE := 0.9             # the knee braces: this far down the post, and in along the platform
const PLATFORM_SHADOW := 0.45  # metres of soft shadow under a platform

static var _piece_colours := {}


## The colour of platform `index`'s art, for its supports: the average of its middle tile (worked
## out once per arena piece), or the plain platform colour.
func _support_colour(arena: Dictionary, index: int) -> Color:
	var kinds: Array = arena.get("platforms", [])
	if index >= kinds.size():
		return PLATFORM_COLOR
	var key := "%s/%s" % [rules.stage.id, kinds[index]]
	if _piece_colours.has(key):
		return _piece_colours[key]
	var colour := PLATFORM_COLOR
	var piece: Dictionary = arena.get("pieces", {}).get(kinds[index], {})
	var tex: Texture2D = ArtLibrary.arena_texture(rules.stage.id, str(piece.get("middle", ""))) if not piece.is_empty() else null
	if tex == null:
		return colour # not decoded yet: try again next frame
	var img := tex.get_image()
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		img.resize(8, 8, Image.INTERPOLATE_BILINEAR)
		var r := 0.0
		var g := 0.0
		var b := 0.0
		var weight := 0.0
		for y in 8:
			for x in 8:
				var p := img.get_pixel(x, y)
				r += p.r * p.a
				g += p.g * p.a
				b += p.b * p.a
				weight += p.a
		if weight > 0.5:
			colour = Color(r / weight, g / weight, b / weight)
	_piece_colours[key] = colour
	return colour


## Under every raised platform, before the platforms are drawn: a soft shadow on the scenery, and
## posts in the platform's own colours down to whatever is under them (the next platform, or the
## ground), with knee braces, so the platforms stand in the level instead of floating over it. A
## post with a long way down fades out into the scenery.
func _add_platform_supports(mesh: StageMesh, arena: Dictionary) -> void:
	var platforms := rules.stage.platforms
	for i in platforms.size():
		var p: FxRect = platforms[i]
		var top := Fx.to_float(p.max_y)
		if top < 0.3:
			continue # the floor
		var r := _screen_rect(p)
		var base := _support_colour(arena, i) if not arena.is_empty() else PLATFORM_COLOR
		var body := base.darkened(0.3)
		var rim := base.darkened(0.65)
		var light := base.lightened(0.18)
		var under := r.position.y + maxf(r.size.y, 0.3 * _ppm)
		var sh := PLATFORM_SHADOW * _ppm
		mesh.quad(Vector2(r.position.x + 4.0, under), Vector2(r.end.x - 4.0, under), Vector2(r.end.x - 4.0 - sh * 0.5, under + sh), Vector2(r.position.x + 4.0 + sh * 0.5, under + sh),
			Color(0, 0, 0, 0.26), Color(0, 0, 0, 0.26), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0))
		var left := Fx.to_float(p.min_x)
		var width := Fx.to_float(p.max_x - p.min_x)
		var xs: Array[float] = []
		if width < 2.2:
			xs.append(left + width / 2.0)
		else:
			xs.append(left + POST_INSET)
			xs.append(left + width - POST_INSET)
			if width > 9.0:
				xs.append(left + width / 2.0)
		var hw := POST_W * _ppm / 2.0
		for x in xs:
			var below := surface_under(rules.stage, x, Fx.to_float(p.min_y), i)
			var drop := top - below
			var faded := drop > POST_REACH
			var reach := POST_REACH if faded else drop
			var sx := _origin.x + x * _ppm
			var y0 := r.position.y + 2.0
			var y1 := _origin.y - (top - reach) * _ppm
			var yf := _origin.y - (top - reach + POST_FADE) * _ppm
			_add_post(mesh, Rect2(sx - hw, y0, hw * 2.0, y1 - y0), yf, faded, body, rim, light)
			# A knee brace from the post up to the platform's underside, towards its middle.
			if xs.size() > 1 and reach > BRACE * 1.5 and absf(x - (left + width / 2.0)) > 0.5:
				var inward := 1.0 if x < left + width / 2.0 else -1.0
				var from := Vector2(sx, under + BRACE * _ppm * 0.9)
				var to := Vector2(sx + inward * BRACE * _ppm, under - 1.0)
				mesh.line(from, to, rim, maxf(3.0, POST_W * _ppm * 0.62))
				mesh.line(from, to, body, maxf(2.0, POST_W * _ppm * 0.42))
			# A small shadow where the post meets what it stands on.
			if not faded:
				mesh.disc(Vector2(sx, y1), hw * 2.2, hw * 2.2 * 0.3, Color(0, 0, 0, 0.22))


## One post down to rect's end: dark rim, body, a lit left edge; when `faded`, from fade_y down it
## fades out.
func _add_post(mesh: StageMesh, rect: Rect2, fade_y: float, faded: bool, body: Color, rim: Color, light: Color) -> void:
	if rect.size.y <= 1.0:
		return
	if not faded:
		mesh.rect(rect.grow_individual(1.5, 0.0, 1.5, 0.0), rim)
		mesh.rect(rect, body)
		mesh.rect(Rect2(rect.position, Vector2(rect.size.x * 0.28, rect.size.y)), light)
		return
	var solid := Rect2(rect.position, Vector2(rect.size.x, maxf(0.0, fade_y - rect.position.y)))
	if solid.size.y > 1.0:
		_add_post(mesh, solid, 0.0, false, body, rim, light)
	var a := Vector2(rect.position.x - 1.5, fade_y)
	var b := Vector2(rect.end.x + 1.5, rect.end.y)
	mesh.quad(a, Vector2(b.x, a.y), b, Vector2(a.x, b.y), body, body, Color(body, 0.0), Color(body, 0.0))


## The top (metres) of the highest thing under x below height y: another platform spanning x, or
## the ground (0). `skip` is the platform asking.
static func surface_under(stage: StageDefinition, x: float, y: float, skip: int) -> float:
	var best := 0.0
	for j in stage.platforms.size():
		if j == skip:
			continue
		var o: FxRect = stage.platforms[j]
		var top := Fx.to_float(o.max_y)
		if top < y - 0.05 and top > best and x >= Fx.to_float(o.min_x) and x <= Fx.to_float(o.max_x):
			best = top
	return best
