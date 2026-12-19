class_name FighterPainter
extends RefCounted
## Draws one fighter from the art pack's cutout animation (docs/design/animation-brief-for-chatgpt.md,
## and the handoff's sampling rules): picks the move from the fighter's state, samples its keyframes
## at the fighter's own action frame (so hit-stop freezes the pose and a rollback redraws it exactly),
## swaps faces and drawn extras by slot, composes child parts on their parent, and adds the live
## springs for hats, antennae and drips. Reads the GameState only; never changes it.
##
## Coordinates: the art's logical pixels, origin at the feet, y down on screen (negative y is up),
## facing right; the arena gives the screen position of the feet and how big a logical pixel is.

const EASINGS := ["linear", "step", "in", "out", "in_out", "out_back", "out_elastic"]
const SLAM_HANG := 10 # ground slam startup (combat spec v0.1)
const BIG_JOSH := 60 # past this, a hit launches the fighter tumbling
const MOVE_CLIPS := {
	MoveData.Id.JAB: "jab", MoveData.Id.NEUTRAL_HEAVY: "neutral_heavy", MoveData.Id.SIDE_HEAVY: "side_heavy",
	MoveData.Id.UP_HEAVY: "up_heavy", MoveData.Id.DOWN_HEAVY: "down_heavy",
}

## Weapon attacks borrow a fist move's poses, stretched so the clip's strike lands on the weapon's
## release frame. Which clip a weapon borrows is in the weapon table (WeaponInfo.clip, by the row
## whose move it is); a throw borrows the jab. This is each of those clips' strike frame.
const CLIP_STRIKE := {"jab": 4, "neutral_heavy": 14, "side_heavy": 16, "down_heavy": 12}
const THROW_CLIP := "jab"
## Standing still (and posing in the fighter picker), the pack holds the fists up at eye height,
## where beside a round head they read as eyebrows. In these clips a fist stays at least
## GUARD_BELOW art pixels below the middle of the head, keeping GUARD_KEEP of any rise above that.
const GUARD_CLIPS := ["idle", "idle_fidget_a", "idle_fidget_b", "select_pose"]
## The art pack's other faces (smug, happy, effort, hurt, dizzy) are each fighter's own face with a
## stock expression pasted on top: a second pair of eyes or brows and a second mouth. Until the
## pack redraws them, every clip shows the fighter's own face. Set true to use the pack's faces.
const PACK_FACES := false
## The pack's two spring pieces per fighter ("detail" and "secondary": a leaf, a hair lock, a tie
## tip) are mostly stock teardrops and domes pinned to the head at fixed spots, so they sit over an
## eye, an ear or an antenna; the head art already has its own hat. Set true to draw them again.
const PACK_EXTRAS := false
const GUARD_BELOW := 30.0
const GUARD_KEEP := 0.15
const FIDGET_AFTER := 300 # frames standing still before an idle fidget
const HARD_LANDING := 0.22 # metres per frame of fall speed

## Match result for pick(): nothing yet, this fighter won, or it lost.
enum Result { NONE, WON, LOST }

# ---- Life on top of the clips (animation 2 to 13): squash and stretch, lean, tumble, turns, the
# run cycle by distance, entrances and celebrations. All of it is drawing only, worked out from
# the fighter's state and the frame, with a little memory per painter (below) that starts afresh
# with a match. The amounts are pure static functions, tested in tests/test_anim_juice.gd. ----
const ART_PX_PER_M := 72.0     # the art's logical pixels to a metre (ArenaView.ART_PX_PER_M)
const BODY_CENTRE := 90.0      # art pixels above the feet: what a tumble turns about
const MAX_GAP := 8             # frames a draw may skip and motion still carries on (rooms skip frames)
const RESET_GAP := 30          # a jump in the frame bigger than this is a new match: memory starts afresh
const SPRING_STEPS := 4        # the most a spring is stepped for one draw
const SQUASH_STIFF := 0.25
const SQUASH_DAMP := 0.35
const LAND_SQUASH_MIN := 0.08
const LAND_SQUASH_MAX := 0.28
const JUMP_STRETCH := 0.1
const AIR_STRETCH_MAX := 0.12
const STRETCH_MOST := 1.3       # however the effects stack, the body is never pulled further than this
const LEAN_MAX := 0.18         # radians, at a full run
const TUMBLE_SPEED := 0.25     # metres a frame: launched faster than this tumbles whatever the Josh
const TUMBLE_MIN := 0.16       # radians a frame
const TUMBLE_MAX := 0.42
const TURN_FRAMES := 5         # a turn in a run or in the air: the body pinches flat and opens the other way
const TURN_PINCH := 0.25
const INTRO_LATEST := 12       # a painter first seen later than this match frame makes no entrance
const DROP_FRAMES := 10        # the drop in at the start
const DROP_PX := 150.0
const DROP_STAGGER := 3        # frames between one fighter's drop and the next's (five waves)
const RESULT_HOLD := 14        # frames a fighter caught busy holds its last pose before the result's
const RESULT_GRAVITY := 1.1    # art pixels a frame, each frame: one caught in the air comes down first
const HOP_FRAMES := 16         # the hop that opens each celebration
const HOP_PX := 18.0
const DODGE_STRETCH_FRAMES := 4
const REACT_THEN_TUMBLE := 7   # frames a launched fighter keeps the pose of the hit before it tumbles
## How much of attack_pose()'s gather and snap a weapon's swing gets (0.5 for the rest).
const SWING_WEIGHT := {"weapon_smash": 1.5, "weapon_swing": 1.1, "weapon_slash": 1.0, "weapon_sweep": 0.9, "weapon_throw": 0.8, "weapon_thrust": 0.9}
const GUTS_POP_FRAMES := 12
## Flattened by a hammer (a stun by a row whose effect is flatten): a pancake, eased in, trembling
## at the end, then let up with an accordion pop.
const PANCAKE := Vector2(1.9, 0.18)
const PANCAKE_IN := 3
const PANCAKE_TREMBLE := 10   # the last frames of the stun, which tremble
const POP_FRAMES := 18
const POP_KEYS := [[0, 0.18], [4, 1.45], [9, 0.8], [13, 1.12], [18, 1.0]] # frame, height
const VICTORY_CLIPS := ["victory_a", "victory_b", "taunt"]

var character_id := "shahn"
## Where the front hand was drawn last (screen pixels), for the weapon it holds.
var hand_position := Vector2.ZERO
var hand_valid := false
## Where the head was drawn last (screen pixels), for stars and sweat drawn around it.
var head_position := Vector2.ZERO
var head_valid := false
## Which fighter of the match this is (0 for a painter in a menu): staggers its loops and its entrance.
var index := 0
## The match is on this fighter's own arena: it makes its longer entrance.
var home := false
## Art pixels from the feet down to the ground under a fighter the end of the match caught in the
## air (0 on the ground, -1 with nothing below): the arena sets it before pick(), and they come down
## to celebrate.
var result_drop := 0.0
## True on the sim frame a running foot comes down (for a footstep sound).
var footfall := false
## What pose() worked out for this frame, for draw(): the body's stretch, its turn about its middle
## (a tumble), its lean about the feet, an offset in art pixels (x to the right of the screen, y
## down), which way to draw it facing (a turn takes a few frames to come round), how solid, and how
## much of a white flash it wants (0 to 1).
var fx_stretch := Vector2.ONE
var fx_spin := 0.0
var fx_lean := 0.0
var fx_offset := Vector2.ZERO
var fx_facing := 1
var fx_alpha := 1.0
var fx_flash := 0.0
## What kind of hit landed last (HitReact.TYPES), which the arena sets before observe().
var hit_type := HitReact.DEFAULT
## The way that hit sends it (x right, y up; zero if not known), set with it.
var hit_way := Vector2.ZERO
## The stretch of a fighter flung by a hit: the way (screen, unit length) and how far along it
## (0 for none). It is about the body's middle and doesn't turn with a tumble, so draw() adds it.
var fx_way := Vector2.UP
var fx_along := 0.0
var fx_from := BODY_CENTRE # art pixels above the feet the stretch is measured from
## True while the fighter is launched and turning over (stars go round its head).
var tumbling := false
var _phase := 0
var _first_frame := -1
var _intro_ok := false
var _intro_drop := false # it started on the ground, so the painter drops it in
var _intro_from := -1    # the frame its entrance clip starts: when it first stands
var _sq := 0.0
var _sq_v := 0.0
var _lean := 0.0
var _sway_x := 0.0
var _sway_y := 0.0
var _run_phase := 0.0
var _stride := 0.0
var _spin := 0.0
var _spin_dir := 0.0
var _spin_rate := 0.0
var _launched := false
var _prev_facing := 0
var _turn_at := -100
var _dodge_clip := ""
var _hit_from := -100   # the frame of the hit being taken
var _hit_free := -1      # the frame it was let go (-1 while it is still frozen)
var _hit_power := 0.0
var _hit_dir := Vector2.ZERO
var _hit_kind := HitReact.DEFAULT
var _prev_hits := -1
var _prev_josh := 0
var _prev_armor := 0
var _armor_at := -100
var _celebrating := -1
var _victory: Array[String] = []
var _victory_lengths := PackedInt32Array()
var _victory_read := false
var _half := 0.0
var _rig: Dictionary = {}
# Live springs: part -> [angle, angular velocity].
var _springs: Dictionary = {}
var _last_x := 0.0
var _last_y := 0.0
var _have_last := false
var _vx := 0.0 # metres per frame, from the fighter's positions (the server doesn't send velocity)
var _vy := 0.0
var _last_frame := -1
# One-shot moves the sim doesn't know about (landing, jumping, respawning, fidgets): the clip
# playing now and the frame it started on.
var _shot := ""
var _shot_start := 0
var _shot_air := false
var _prev_action := -1
var _prev_grounded := false
var _prev_hit_stop := 0
var _prev_running := false
var _still_frames := 0
var _fidget_b := false
var _result_start := -1
var _flat_from := -1   # the frame a hammer flattened it (-1: not flat)
var _flat_end := -100  # the frame it was let up again
# The rig's parts that have a spring (made on first use; "-" alone when it has none).
var _spring_parts: Array[String] = []


func _init(id: String, fighter_index := 0) -> void:
	character_id = id
	index = fighter_index
	_rig = ArtLibrary.character(id)
	if _rig.is_empty() and id != "shahn":
		character_id = "shahn"
		_rig = ArtLibrary.character("shahn")
	_phase = loop_phase(id, fighter_index)
	_run_phase = float(_phase)


func is_ready() -> bool:
	return not _rig.is_empty()


## Tracks the fighter's motion once per sim frame (velocity, springs). Call before draw.
func observe(f: Fighter, frame: int) -> void:
	if frame == _last_frame:
		return
	var x := Fx.to_float(f.pos_x)
	var y := Fx.to_float(f.pos_y)
	# A draw may come a few frames after the last (a room skips frames): motion carries on across
	# the gap. A bigger jump, or the frame going back a long way, is another match.
	var gap := frame - _last_frame
	var steady := _have_last and gap >= 1 and gap <= MAX_GAP
	if not _have_last or gap > RESET_GAP or gap < -RESET_GAP:
		_forget(f, frame)
	var fall_speed := -_vy
	var old_vy := _vy
	var moved := absf(x - _last_x)
	if steady:
		_vx = (x - _last_x) / gap
		_vy = (y - _last_y) / gap
	else:
		_vx = 0.0
		_vy = 0.0
	_last_x = x
	_last_y = y
	_have_last = true
	_last_frame = frame
	var steps := clampi(gap, 1, SPRING_STEPS)
	if PACK_EXTRAS: # the springs only turn the split pieces, which are not drawn without them
		for n in steps:
			_step_springs()
	if steady:
		_watch(f, frame, fall_speed, old_vy)
		_step_life(f, frame, steps, fall_speed, moved)
	else:
		_shot = ""
		_settle()
	# Flattened by a hammer: when it started, and when it ended (the accordion pop counts from there).
	var flat := is_flat(f)
	if flat and _flat_from < 0:
		_flat_from = frame
	elif not flat and _flat_from >= 0:
		_flat_from = -1
		_flat_end = frame if f.is_active() and f.action != Fighter.Action.HITSTUN else -100
	_prev_action = f.action
	_prev_grounded = f.grounded
	_prev_hit_stop = f.hit_stop
	_prev_running = f.grounded and absf(_vx) > 0.03
	_prev_facing = f.facing
	_prev_armor = f.armor_frames
	_prev_hits = f.hit_count
	_prev_josh = f.josh


## A new match (or the first sight of this fighter): nothing is remembered. One seen standing at
## the very start makes an entrance.
func _forget(f: Fighter, frame: int) -> void:
	_settle()
	_first_frame = frame
	_intro_ok = frame <= INTRO_LATEST and f.action == Fighter.Action.IDLE
	_intro_drop = _intro_ok and f.grounded
	_intro_from = frame + drop_delay(index) if _intro_drop else -1
	_run_phase = float(_phase)
	_still_frames = 0
	_result_start = -1
	_celebrating = -1
	_turn_at = -100
	_hit_from = -100
	_hit_free = -1
	_prev_hits = -1
	_armor_at = -100
	_flat_from = -1
	_flat_end = -100


## Motion lost (the frame jumped): every spring at rest.
func _settle() -> void:
	_sq = 0.0
	_sq_v = 0.0
	_lean = 0.0
	_sway_x = 0.0
	_sway_y = 0.0
	_spin = 0.0
	_spin_dir = 0.0
	_spin_rate = 0.0
	_launched = false
	tumbling = false
	_dodge_clip = ""
	footfall = false
	_hit_from = -100
	_hit_free = -1


## Once a sim frame (or once for the few a draw skipped): the squash spring and its kicks on
## landing and jumping, the lean into a run, the weapon's sway, the run cycle by the ground
## covered, the tumble of a launch, and the marks pose() counts from.
func _step_life(f: Fighter, frame: int, steps: int, fall_speed: float, moved: float) -> void:
	var idle := f.action == Fighter.Action.IDLE
	if _intro_ok:
		# An arena may start its fighters in the air: the entrance waits for them to land.
		if not idle or absf(_vx) > 0.01 or (_intro_from >= 0 and not f.grounded):
			_intro_ok = false
		elif _intro_from < 0 and f.grounded:
			_intro_from = frame
		elif _intro_drop and frame - _intro_from >= DROP_FRAMES and frame - _intro_from < DROP_FRAMES + steps:
			_sq = -0.16 # the drop in lands
			_sq_v = 0.0
	# Landing squashes whatever the fighter is doing (struck down, mid-attack); a jump stretches.
	if f.grounded and not _prev_grounded:
		_sq = -land_squash(fall_speed)
		_sq_v = 0.0
	elif not f.grounded and _prev_grounded and _vy > 0.1:
		_sq = JUMP_STRETCH
		_sq_v = 0.0
	var lean_to := 0.0
	if idle or f.action == Fighter.Action.DODGE:
		lean_to = lean_for(_vx) * (1.0 if f.grounded else 0.6)
	for n in steps:
		_sq_v = (_sq_v - _sq * SQUASH_STIFF) * (1.0 - SQUASH_DAMP)
		_sq += _sq_v
		_lean = lerpf(_lean, lean_to, 0.25)
		_sway_x = lerpf(_sway_x, clampf(-_vx * 2.5, -0.6, 0.6), 0.2)
		_sway_y = lerpf(_sway_y, clampf(_vy * 1.2, -0.5, 0.5), 0.2)
	# The run cycle moves on by the ground covered, so the feet don't slide and a slowed fighter
	# steps slowly. (A jump in place, like a gate, is not a stride.)
	footfall = false
	if idle and f.grounded and absf(_vx) > 0.03 and absf(_vx) < 0.6:
		var before := int(_run_phase / _half_cycle())
		_run_phase += moved * ART_PX_PER_M / _stride_px()
		footfall = int(_run_phase / _half_cycle()) != before
	# Launched: tumbling over and over the faster it flies (a lighter knock only tips it back).
	var launched := f.action == Fighter.Action.HITSTUN and f.hit_stop == 0 and not f.grounded
	var speed := sqrt(_vx * _vx + _vy * _vy)
	if launched:
		if not _launched:
			_spin_dir = 0.0
			tumbling = false
		if _spin_dir == 0.0 and absf(_vx) > 0.02:
			_spin_dir = signf(_vx)
		if f.josh >= BIG_JOSH or speed > TUMBLE_SPEED:
			tumbling = true
		if tumbling:
			_spin_rate = _spin_dir * tumble_rate(speed)
			_spin += _spin_rate * steps
		else:
			_spin = lerpf(_spin, clampf(_vx * 1.5, -0.6, 0.6), 0.35)
	else:
		tumbling = false
		_spin_rate = 0.0
		if f.grounded:
			_spin = 0.0
		elif _spin != 0.0:
			_spin = wrapf(_spin, -PI, PI) * pow(0.6, steps)
			if absf(_spin) < 0.01:
				_spin = 0.0
	_launched = launched
	if f.action != Fighter.Action.DODGE:
		_dodge_clip = ""
	# A blow: what kind and how hard, for the crush (pose() counts from here). One that doesn't
	# freeze it (a bullet of a burst) only rattles it.
	var held := f.hit_stop > 0 and f.frozen_by_hit
	var another := _prev_hits >= 0 and f.hit_count != _prev_hits and f.josh > _prev_josh
	if held and (_prev_hit_stop == 0 or f.hit_stop > _prev_hit_stop or another):
		_hit_from = frame
		_hit_free = -1
		_hit_power = HitReact.power(f.hit_stop, hit_type)
		_hit_dir = hit_way
		_hit_kind = hit_type
	elif another and not held:
		_hit_from = frame
		_hit_free = frame
		_hit_power = HitReact.CHIP_POWER
		_hit_dir = hit_way
		_hit_kind = "pop"
	elif _hit_free < 0 and (not held or frame - _hit_from > HitReact.FREEZE_MOST):
		_hit_free = frame
	# Whatever it does next of its own accord ends the wobble.
	if _hit_free >= 0 and (f.action == Fighter.Action.ATTACK or f.action == Fighter.Action.DODGE or not f.is_active()):
		_hit_from = -100
	if f.armor_frames > 0 and _prev_armor == 0:
		_armor_at = frame


## Art pixels the planted foot covers in one frame of this fighter's own run cycle.
func _stride_px() -> float:
	if _stride <= 0.0:
		var clip := ArtLibrary.clip(character_id, "run_loop")
		_stride = stride_of(clip.get("tracks", {}).get("frontFoot", []), int(clip.get("d", 36)))
	return _stride


func _half_cycle() -> float:
	if _half <= 0.0:
		_half = maxf(1.0, float(int(ArtLibrary.clip(character_id, "run_loop").get("d", 36))) / 2.0)
	return _half


## The fighter's speed as the painter saw it, metres a frame (x right, y up). The sim's own
## velocity isn't sent for the others in a room.
func velocity() -> Vector2:
	return Vector2(_vx, _vy)


## Radians a frame the body is turning over while launched (0 otherwise), for the copies trailing it.
func tumble_step() -> float:
	return _spin_rate if tumbling else 0.0


## How far a held weapon trails: back when running, up when falling (radians to add to its angle,
## for one facing `facing`), with a slow bob while standing.
func sway(facing: int, frame: int) -> float:
	return clampf(_sway_x * facing + _sway_y, -0.7, 0.7) + 0.04 * sin((frame + _phase) * 0.07)


# ---- the amounts, as pure functions ----

## Where in its loops a fighter starts, so a crowd doesn't breathe and run in step.
static func loop_phase(id: String, fighter_index: int) -> int:
	return absi(id.hash()) % 97 + fighter_index * 23


static func land_squash(fall_speed: float) -> float:
	return clampf(fall_speed * 1.4, LAND_SQUASH_MIN, LAND_SQUASH_MAX)


## Taller and thinner the faster it rises or falls: (x, y) to scale by.
static func air_stretch(vy: float) -> Vector2:
	var a := 1.0 + clampf(absf(vy) * 0.6, 0.0, AIR_STRETCH_MAX)
	return Vector2(1.0 / a, a)


## The squash spring's value as a stretch: negative is squashed (wide and short), positive tall.
static func squash_stretch(sq: float) -> Vector2:
	return Vector2(1.0 - sq * 0.8, 1.0 + sq)


## Radians to lean, towards the way it moves (positive is to the right of the screen).
static func lean_for(vx: float) -> float:
	return clampf(vx * 1.3, -LEAN_MAX, LEAN_MAX)


static func tumble_rate(speed: float) -> float:
	# 25 degrees a frame at 0.3 m/f and over (the fun pass's hitstun spin).
	return clampf(TUMBLE_MAX * minf(1.0, speed / 0.3), TUMBLE_MIN, TUMBLE_MAX)


## Flattened by a hammer: stunned by a row whose effect is flatten (a room is sent stun_weapon too).
static func is_flat(f: Fighter) -> bool:
	return f.action == Fighter.Action.STUNNED and f.stun_weapon > 0 and f.stun_weapon < WeaponTable.COUNT \
		and WeaponTable.ROWS[f.stun_weapon][WeaponTable.C_EFFECT] == WeaponTable.EFFECT_FLATTEN


## The pancake's (x, y) scale `since` frames into the flattening.
static func pancake(since: int) -> Vector2:
	return Vector2.ONE.lerp(PANCAKE, clampf(float(since + 1) / PANCAKE_IN, 0.0, 1.0))


## The accordion pop `since` frames after it is let up: (x, y) scale, Vector2.ONE once it is over.
static func pop_scale(since: int) -> Vector2:
	if since < 0 or since >= POP_FRAMES:
		return Vector2.ONE
	var y := 1.0
	for k in range(1, POP_KEYS.size()):
		var b: Array = POP_KEYS[k]
		if since <= int(b[0]):
			var a: Array = POP_KEYS[k - 1]
			var t := float(since - int(a[0])) / float(int(b[0]) - int(a[0]))
			y = lerpf(float(a[1]), float(b[1]), t * t * (3.0 - 2.0 * t))
			break
	# Wide as it is flat, thin as it is tall.
	var x := 1.0 + (1.0 - y) * 1.1 if y < 1.0 else 1.0 / y
	return Vector2(x, y)


## True while a hammer holds it flat (for the X eyes).
func flattened() -> bool:
	return _flat_from >= 0


## A turn's width through its frames, signed: -1 is the old way at full width, +1 the new; it
## never gets thinner than TURN_PINCH.
static func turn_scale(since: int) -> float:
	if since < 0 or since >= TURN_FRAMES:
		return 1.0
	var s := lerpf(-1.0, 1.0, (since + 0.5) / TURN_FRAMES)
	return (-1.0 if s < 0.0 else 1.0) * maxf(TURN_PINCH, absf(s))


## An attack's body: [x stretch, y stretch, lean forward (radians), lunge forward (art px)].
## It gathers through the startup (taller, leaning back), snaps long and low on the strike, held
## harder while its own hit freezes it, and settles through the recovery. `k` scales it (a jab is
## half).
static func attack_pose(af: int, startup: int, active: int, recovery: int, k: float, landing: bool) -> Array:
	if af < startup:
		var e := float(af) / maxf(1.0, startup)
		e *= e
		return [1.0 - 0.06 * k * e, 1.0 + 0.06 * k * e, -0.08 * k * e, -5.0 * k * e]
	var hit := 1.3 if landing else 1.0
	if af < startup + active:
		return [1.0 + 0.14 * k * hit, 1.0 - 0.1 * k * hit, 0.07 * k * hit, 10.0 * k * hit]
	var t := clampf(float(af - startup - active) / maxf(1.0, recovery), 0.0, 1.0)
	var left := (1.0 - _ease(5, minf(1.0, t * 2.0))) * hit
	return [1.0 + 0.14 * k * left, 1.0 - 0.1 * k * left, 0.07 * k * left, 10.0 * k * left]


## Frames after the start that fighter `fighter_index` drops in (five waves, so 15 don't land as one).
static func drop_delay(fighter_index: int) -> int:
	return (fighter_index % 5) * DROP_STAGGER


## The drop in at `age` frames: [art px above its place, how solid (0 to 1)].
static func drop_in(age: int) -> Array:
	if age < 0:
		return [DROP_PX, 0.0]
	if age >= DROP_FRAMES:
		return [0.0, 1.0]
	var t := float(age) / DROP_FRAMES
	return [DROP_PX * (1.0 - t * t), minf(1.0, t * 3.0 + 0.2)]


## Frames a fall of `drop` art pixels takes once the match is over (0 for none).
static func fall_frames(drop: float) -> int:
	return ceili(sqrt(2.0 * drop / RESULT_GRAVITY)) if drop > 0.0 else 0


## Art pixels still to fall, `t` frames into that fall.
static func fall_left(drop: float, t: int) -> float:
	return maxf(0.0, drop - 0.5 * RESULT_GRAVITY * t * t) if drop > 0.0 else 0.0


## The hop that opens a celebration clip: art px off the ground, `local` frames into the clip.
static func hop(local: int) -> float:
	return HOP_PX * sin(PI * local / HOP_FRAMES) if local >= 0 and local < HOP_FRAMES else 0.0


## Which of the celebration clips is playing `t` frames in, and its frame: [index, frame]. The
## clips (`lengths`) play one after the other, round and round, from the one at `first`.
static func victory_at(t: int, lengths: PackedInt32Array, first: int) -> Array:
	var total := 0
	for d in lengths:
		total += d
	if lengths.is_empty() or total <= 0:
		return [0, t]
	var left := posmod(t, total)
	var k := posmod(first, lengths.size())
	for n in lengths.size():
		if left < lengths[k]:
			break
		left -= lengths[k]
		k = (k + 1) % lengths.size()
	return [k, left]


## Art pixels a run cycle's planted foot covers a frame: the front foot's reach over half the clip.
static func stride_of(keys: Array, length: int) -> float:
	if keys.is_empty() or length <= 1:
		return 6.67
	var low := INF
	var high := -INF
	for k: Array in keys:
		low = minf(low, float(k[1]))
		high = maxf(high, float(k[1]))
	return maxf(2.0, (high - low) / (length / 2.0))


## Starts the one-shot moves: landing (soft or hard), the jump and air jump, coming back after a
## KO, a parry landing, starting and stopping a run, and a fidget after standing still a while.
func _watch(f: Fighter, frame: int, fall_speed: float, old_vy: float) -> void:
	var idle := f.action == Fighter.Action.IDLE
	var running := f.grounded and absf(_vx) > 0.03
	if _prev_action == Fighter.Action.RESPAWNING and f.is_active():
		_start("respawn", frame, true)
	elif idle and f.grounded and not _prev_grounded:
		_start("land_hard" if fall_speed >= HARD_LANDING else "land_soft", frame, false)
	elif idle and not f.grounded and _prev_grounded and _vy > 0.1:
		_start("ground_jump", frame, true)
	elif idle and not f.grounded and not _prev_grounded and _vy - old_vy > 0.1 and _prev_action == Fighter.Action.IDLE:
		_start("air_jump", frame, true)
	elif idle and f.hit_stop > 0 and _prev_hit_stop == 0 and not f.frozen_by_hit and _prev_action == Fighter.Action.DODGE:
		_start("parry_success", frame, not f.grounded)
	elif idle and running and not _prev_running and _prev_grounded and _shot == "":
		_start("run_start", frame, false)
	elif idle and f.grounded and not running and _prev_running:
		_start("skid_stop", frame, false)
	elif idle and _prev_action == Fighter.Action.IDLE and _prev_facing != 0 and f.facing != _prev_facing:
		# Turning round: standing, the pack's own turn; in a run or in the air the body pinches
		# flat and opens the other way (pose()).
		if f.grounded and not running and _shot == "":
			_start("turn_around", frame, false)
		else:
			_turn_at = frame
	if idle and f.grounded and not running:
		_still_frames += 1
		if _still_frames >= FIDGET_AFTER and _shot == "":
			_start("idle_fidget_b" if _fidget_b else "idle_fidget_a", frame, false)
			_fidget_b = not _fidget_b
			_still_frames = 0
	else:
		_still_frames = 0


func _start(clip_name: String, frame: int, in_air: bool) -> void:
	if ArtLibrary.clip(character_id, clip_name).is_empty():
		return
	_shot = clip_name
	_shot_start = frame
	_shot_air = in_air


## The move and frame to show for this fighter: [clip name, frame]. `result` is how the match
## ended for it (Result), so winners celebrate and the rest slump. `rules` gives weapon moves
## their timing.
func pick(f: Fighter, frame: int, result: int = Result.NONE, rules: MatchRules = null) -> Array:
	var af := f.action_frame
	_celebrating = -1
	if result != Result.NONE:
		# The match is over and the state may stand still: one caught in the air comes down first
		# (result_drop), one caught busy holds its pose a moment, and then everyone left plays the
		# result, wherever they are. Winners go round their celebrations; the rest slump.
		if _result_start < 0:
			_result_start = frame
		var t := frame - _result_start
		var wait := 0
		if not f.grounded:
			wait = maxi(RESULT_HOLD, fall_frames(result_drop))
		elif f.action != Fighter.Action.IDLE:
			wait = RESULT_HOLD
		if t >= wait:
			_celebrating = t - wait
			if result == Result.LOST:
				return ["defeat", _celebrating]
			return _victory_pose(_celebrating)
		if not f.grounded and result_drop > 0.0 and f.action != Fighter.Action.HITSTUN:
			return ["falling_loop", frame + _phase]
	else:
		_result_start = -1
	# Struck: the pose of that kind of hit, held while it is frozen and then flung out of it. One
	# turning over goes on to the tumble once it is clear of the blow.
	if _reacting(frame):
		if _hit_free < 0:
			return [_react_clip(f), clampi(frame - _hit_from, 0, HitReact.HOLD_LAST)]
		var since := frame - _hit_free
		if f.action == Fighter.Action.HITSTUN and not (tumbling and since >= REACT_THEN_TUMBLE):
			return [_react_clip(f), HitReact.HOLD_LAST + 1 + since]
	match f.action:
		Fighter.Action.ATTACK:
			if f.move == MoveData.Id.GROUND_SLAM:
				if af < SLAM_HANG:
					return ["ground_slam_hang", af]
				if not f.grounded and af < 49:
					return ["ground_slam_plunge", af - SLAM_HANG]
				return ["ground_slam_impact", maxi(0, af - 49)]
			var weapon_clip := THROW_CLIP if f.move == MoveData.Id.WEAPON_THROW else WeaponInfo.clip(Weapons.row_of_move(f.move))
			var style := "throw" if f.move == MoveData.Id.WEAPON_THROW else HitReact.style(Weapons.row_of_move(f.move))
			if style != "" and rules != null and not Simulation.guarding(f):
				var m := rules.tuning.moves.get_move(f.move)
				return ["weapon_" + style, HitReact.swing_frame(af, m.startup, m.active, m.recovery)]
			if CLIP_STRIKE.has(weapon_clip) and rules != null:
				return _weapon_pose(f, rules, weapon_clip)
			return [MOVE_CLIPS.get(f.move, "jab"), af]
		Fighter.Action.DODGE:
			if not f.grounded:
				return ["dodge_air", af]
			# Chosen on the dodge's second frame (the first still has the speed from before it)
			# and kept, so the clip doesn't swap half way.
			if _dodge_clip == "" or af <= 2:
				_dodge_clip = "dodge_dash" if absf(_vx) > 0.04 else "dodge_spot"
			return [_dodge_clip, af]
		Fighter.Action.HITSTUN:
			if f.hit_stop > 0 and f.frozen_by_hit:
				return ["hit_impact_heavy" if f.hit_stop >= 7 else "hit_impact_light", 0]
			if not f.grounded and f.josh >= BIG_JOSH:
				return ["launch_tumble", frame]
			return ["hitstun", af]
		Fighter.Action.STUNNED:
			if _flat_from >= 0:
				return [HitReact.react_name("crush", false), HitReact.HOLD_LAST] # splayed flat
			return ["parried_stun", af]
	# A one-shot keeps playing while the fighter stays as it was when it started (in the air or on
	# the ground) and until its clip runs out.
	if _shot != "" and f.action == Fighter.Action.IDLE:
		var played := frame - _shot_start
		var length := int(ArtLibrary.clip(character_id, _shot).get("d", 1))
		var fits := (not f.grounded) if _shot_air and _shot != "respawn" and _shot != "parry_success" else (f.grounded or _shot_air)
		var run_breaks := absf(_vx) > 0.03 and (_shot.begins_with("land") or _shot.begins_with("idle_fidget") or _shot == "skid_stop" or _shot == "turn_around")
		if played >= 0 and played < length and fits and not run_breaks:
			return [_shot, played]
		_shot = ""
	elif f.action != Fighter.Action.IDLE:
		_shot = ""
	if not f.grounded:
		return ["rising" if _vy > 0.02 else ("apex" if _vy > -0.04 else "falling_loop"), frame + _phase]
	if absf(_vx) > 0.03:
		return ["run_loop", int(_run_phase)]
	# The entrance, for a fighter that has stood where it started since the match began; anything
	# it does ends it at once.
	if _intro_ok and _intro_from >= 0 and f.action == Fighter.Action.IDLE:
		var intro := "entrance_home" if home and not ArtLibrary.clip(character_id, "entrance_home").is_empty() else "entrance"
		var age := frame - _intro_from
		var length := int(ArtLibrary.clip(character_id, intro).get("d", 0))
		if age < length:
			return [intro, maxi(0, age)]
		_intro_ok = false
	return ["idle", frame + _phase]


## True from a hit until its wobble has died away.
func _reacting(frame: int) -> bool:
	return _hit_from >= 0 and frame >= _hit_from and (_hit_free < 0 or frame - _hit_free < HitReact.TAIL)


## The reaction's clip: turned round when the blow came from behind.
func _react_clip(f: Fighter) -> String:
	return HitReact.react_name(_hit_kind, _hit_dir.x * f.facing > 0.0)


## The winners' celebration `t` frames in: their victory clips and their taunt, one after the
## other and round again, each fighter starting on a different one.
func _victory_pose(t: int) -> Array:
	if not _victory_read:
		_victory_read = true
		for clip_name: String in VICTORY_CLIPS:
			var clip := ArtLibrary.clip(character_id, clip_name)
			if not clip.is_empty():
				_victory.append(clip_name)
				_victory_lengths.append(maxi(1, int(clip.get("d", 1))))
	if _victory.is_empty():
		return ["idle", t]
	var at := victory_at(t, _victory_lengths, _phase)
	return [_victory[at[0]], at[1]]


## Works out this frame's life on top of the clip (the fx_ values), for draw(). Call after pick().
## `hit_dir` is the way the blow freezing it sends it (x right, y up; zero if not known).
func pose(f: Fighter, frame: int, rules: MatchRules, clip_name: String, clip_frame: int, result: int = Result.NONE, hit_dir := Vector2.ZERO) -> void:
	var s := squash_stretch(_sq)
	var lean := _lean
	var off := Vector2.ZERO
	fx_spin = _spin
	fx_facing = f.facing
	fx_alpha = 1.0
	fx_flash = 0.0
	fx_along = 0.0
	var hit := Vector2.ONE
	if not f.grounded and f.action != Fighter.Action.HITSTUN and result == Result.NONE:
		s *= air_stretch(_vy)
	match f.action:
		Fighter.Action.ATTACK:
			if f.move != MoveData.Id.GROUND_SLAM and rules != null and not Simulation.guarding(f):
				var m := rules.tuning.moves.get_move(f.move)
				if m != null:
					var k := 0.5 if f.move == MoveData.Id.JAB else 1.0
					if Weapons.row_of_move(f.move) != 0:
						k = float(SWING_WEIGHT.get(clip_name, 0.5))
					var a := attack_pose(f.action_frame, m.startup, m.active, m.recovery, k, f.hit_stop > 0 and not f.frozen_by_hit)
					s *= Vector2(a[0], a[1])
					lean += float(a[2]) * f.facing
					off.x += float(a[3]) * f.facing
		Fighter.Action.DODGE:
			if f.action_frame < DODGE_STRETCH_FRAMES:
				var left := 1.0 - float(f.action_frame) / DODGE_STRETCH_FRAMES
				if clip_name == "dodge_spot":
					s *= Vector2(1.0 - 0.15 * left, 1.0 + 0.12 * left)
				else:
					s *= Vector2(1.0 + 0.15 * left, 1.0 - 0.1 * left)
	# Struck (HitReact): crushed and held while frozen, then sprung out along its flight and wobbling
	# to rest. In the air that stretch follows the flight, not the turning body (fx_along).
	if _reacting(frame):
		if _hit_free < 0:
			if hit_dir != Vector2.ZERO:
				_hit_dir = hit_dir
			hit = HitReact.held(_hit_kind, _hit_power, frame - _hit_from)
			off.x += signf(_hit_dir.x) * HitReact.push(_hit_kind) * _hit_power
			lean += signf(_hit_dir.x) * HitReact.tip(_hit_kind) * _hit_power
		else:
			var a := HitReact.wobble(_hit_kind, _hit_power, frame - _hit_free)
			var way := Vector2(_vx, _vy)
			if way.length() < 0.05:
				way = _hit_dir
			if HitReact.springs_up(_hit_kind) or way == Vector2.ZERO:
				way = Vector2.UP
			if f.grounded or (f.action != Fighter.Action.HITSTUN and not tumbling):
				# On its feet: upright, so it doesn't sink into the floor.
				var both := HitReact.along_across(a)
				hit = Vector2(both.y, both.x) if absf(way.y) > absf(way.x) else both
			else:
				fx_way = Vector2(way.x, -way.y).normalized()
				fx_along = a
				# One springing up off the floor grows from its feet, or they would go through it.
				fx_from = 0.0 if HitReact.springs_up(_hit_kind) else BODY_CENTRE
	# A turn in a run or in the air.
	var turned := frame - _turn_at
	if turned >= 0 and turned < TURN_FRAMES and f.action == Fighter.Action.IDLE:
		var w := turn_scale(turned)
		s.x *= absf(w)
		if w < 0.0:
			fx_facing = -f.facing
	# Guts on its way: a shiver that quickens; the armour arriving: a pop.
	if f.guts_timer > 0 and rules != null:
		var near := 1.0 - float(f.guts_timer) / maxf(1.0, rules.guts_delay_frames)
		var every := maxi(2, 8 - int(near * 6.0))
		off.x += (1.5 if (frame / every) % 2 == 0 else -1.5) * (0.4 + near)
		s.y *= 1.0 + 0.03 * near * sin(frame * (0.3 + 0.5 * near))
	var armoured := frame - _armor_at
	if armoured >= 0 and armoured < GUTS_POP_FRAMES and f.armor_frames > 0:
		var pop := 1.0 - float(armoured) / GUTS_POP_FRAMES
		s *= 1.0 + 0.22 * pop * pop
	# The start: dropping in, one wave after another.
	if _intro_ok and _intro_drop:
		var drop := drop_in(frame - _intro_from)
		off.y -= float(drop[0])
		fx_alpha = float(drop[1])
	# The result: coming down if caught in the air, landing with a squash, a hop into each
	# celebration, and breath in a pose that would otherwise stand dead still.
	if result != Result.NONE and _result_start >= 0:
		var t := frame - _result_start
		if not f.grounded and result_drop > 0.0:
			var landed := t - fall_frames(result_drop)
			off.y += result_drop - fall_left(result_drop, t)
			fx_spin = 0.0 if landed >= 0 else _spin
			if landed >= 0 and landed < 10:
				s *= squash_stretch(-0.2 * (1.0 - landed / 10.0) * (1.0 - landed / 10.0))
		if _celebrating >= 0:
			fx_spin = 0.0
			if result == Result.WON:
				off.y -= hop(clip_frame)
				if clip_frame >= HOP_FRAMES and clip_frame < HOP_FRAMES + 6 and (f.grounded or result_drop > 0.0):
					s *= squash_stretch(-0.1 * (1.0 - (clip_frame - HOP_FRAMES) / 6.0))
			else:
				s.y *= 1.0 + 0.03 * sin((frame + _phase) * 0.06)
	elif clip_name == "idle":
		s.y *= 1.0 + 0.012 * sin((frame + _phase) * 0.09) # breath
	s = Vector2(clampf(s.x, 0.1, STRETCH_MOST), clampf(s.y, 0.5, STRETCH_MOST))
	if _flat_from >= 0 and is_flat(f):
		# Flattened by a hammer: a pancake on the floor, whatever the hit's wobble was doing, and a
		# tremble in its last frames.
		s = pancake(frame - _flat_from)
		fx_along = 0.0
		lean = 0.0
		var held: int = WeaponTable.ROWS[f.stun_weapon][WeaponTable.C_EFFECT_N]
		if held - f.action_frame <= PANCAKE_TREMBLE:
			off.x += 2.0 if frame % 2 == 0 else -2.0
	else:
		if hit != Vector2.ONE:
			# A hit may pull the body further than anything else does.
			s = Vector2(clampf(s.x * hit.x, 0.1, HitReact.MOST), clampf(s.y * hit.y, HitReact.LEAST, HitReact.MOST))
		var popped := frame - _flat_end
		if popped >= 0 and popped < POP_FRAMES:
			s *= pop_scale(popped) # let up: the accordion pop
	fx_stretch = s
	fx_lean = lean
	fx_offset = off


## A weapon attack's pose: a fist move's clip, with its wind-up stretched to end on the weapon's
## release frame and its follow-through stretched over the weapon's recovery.
func _weapon_pose(f: Fighter, rules: MatchRules, clip_name: String) -> Array:
	var clip := ArtLibrary.clip(character_id, clip_name)
	var length := int(clip.get("d", 1))
	var strike := int(CLIP_STRIKE[clip_name])
	var m := rules.tuning.moves.get_move(f.move)
	var af := float(f.action_frame)
	var cf := af * strike / maxf(1.0, m.startup)
	if af > m.startup:
		cf = strike + (af - m.startup) * (length - strike) / maxf(1.0, m.total_frames() - m.startup)
	return [clip_name, clampi(int(cf), 0, length - 1)]


## Draws the fighter on `canvas` with its feet at `feet` (screen pixels), `px` screen pixels per
## logical art pixel, facing +1 right or -1 left. Optional move override for menus (e.g. "idle").
## `stretch` scales the drawing about the feet (1, 1: as painted), for effects like a knocked-out
## fighter thinning as they rise.
## `spin` turns it about its middle and `lean` about its feet (radians, clockwise on screen).
func draw(canvas: CanvasItem, feet: Vector2, px: float, facing: int, clip_name: String, frame: int, alpha := 1.0, tint := Color.WHITE, stretch := Vector2.ONE, spin := 0.0, lean := 0.0) -> void:
	hand_valid = false
	head_valid = false
	if _rig.is_empty():
		return
	var clip := _clip(clip_name)
	if clip.is_empty():
		clip = _clip("idle")
		clip_name = "idle"
	var d := maxi(1, int(clip.get("d", 1)))
	var f := frame % d if bool(clip.get("loop", false)) else clampi(frame, 0, d - 1)
	var base := Transform2D(0.0, Vector2(px * facing * stretch.x, px * stretch.y), 0.0, feet)
	if spin != 0.0 or lean != 0.0:
		var middle := Vector2(0.0, -BODY_CENTRE * px * stretch.y)
		base = Transform2D(lean, feet) * Transform2D(spin, middle) * Transform2D(0.0, Vector2(px * facing * stretch.x, px * stretch.y), 0.0, -middle)
	if fx_along != 0.0:
		base = stretch_along(fx_way, fx_along, feet + Vector2(0.0, -fx_from * px)) * base
	# However flat the body is crushed, the hands and feet keep more of their own shape.
	var limb := Vector2(1.0 / sqrt(maxf(0.1, stretch.x)), 1.0 / sqrt(maxf(0.1, stretch.y)))
	var ease_limbs := stretch.y < 0.8 or stretch.x < 0.8
	var plan := _plan(clip_name, clip, f)
	if not ease_limbs and _springs.is_empty():
		# The usual case: each part's transform was composed once with the plan.
		for e: Array in plan:
			if e[5]:
				continue
			var mm: Transform2D = base * (e[9] as Transform2D)
			var mark: int = e[10]
			if mark == 1:
				hand_position = mm.origin
				hand_valid = true
			elif mark == 2:
				head_position = mm.origin
				head_valid = true
			var t: Texture2D = e[6]
			if t == null:
				continue
			canvas.draw_set_transform_matrix(mm)
			canvas.draw_texture_rect(t, e[7], false, Color(tint.r, tint.g, tint.b, float(e[8]) * alpha))
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	var world: Dictionary = {}
	for e: Array in plan:
		var part: String = e[0]
		var pose: Array = e[1]
		var sprung := _spring_angle(part) if not _springs.is_empty() else 0.0
		var local: Transform2D = e[2] if sprung == 0.0 else Transform2D(pose[2] + sprung, Vector2(pose[3], pose[4]), 0.0, Vector2(pose[0], pose[1]))
		if ease_limbs and LIMBS.has(part):
			local = Transform2D(Vector2(local.x.x * limb.x, local.x.y * limb.y), Vector2(local.y.x * limb.x, local.y.y * limb.y), local.origin)
		var parent: String = e[3]
		var m: Transform2D = ((world[parent] if world.has(parent) else e[4]) * local) if parent != "" else local
		world[part] = m
		if e[5]:
			continue # a spring piece the pack's extras would draw (PACK_EXTRAS)
		if part == "frontHand":
			hand_position = (base * m).origin
			hand_valid = true
		elif part == "head":
			head_position = (base * m).origin
			head_valid = true
		var tex: Texture2D = e[6]
		if tex == null:
			continue
		canvas.draw_set_transform_matrix(base * m)
		canvas.draw_texture_rect(tex, e[7], false, Color(tint.r, tint.g, tint.b, float(e[8]) * alpha))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


const LIMBS := ["frontHand", "backHand", "frontFoot", "backFoot"]


## Stretches about `middle` by 1 + a along `way` (unit length) and gives up as much across it.
static func stretch_along(way: Vector2, a: float, middle: Vector2) -> Transform2D:
	var both := HitReact.along_across(a)
	var d := both.x - both.y
	var m := Transform2D(Vector2(both.y + d * way.x * way.x, d * way.x * way.y), Vector2(d * way.x * way.y, both.y + d * way.y * way.y), Vector2.ZERO)
	m.origin = middle - m * middle
	return m


## What draw() does for frame f of a clip, worked out once and kept (rooms v1, polish 6: fifteen
## fighters sampled their keyframes from dictionaries on every frame): per part in draw order,
## [part, pose, its local transform without a spring, parent, the parent's own transform for when
## the parent isn't drawn, skipped, texture, rect, opacity]. Everything but the springs depends only
## on the clip and the frame. A frame whose textures haven't all loaded isn't kept.
var _plans: Dictionary = {}
var _planned := 0
const PLAN_LIMIT := 6000


# The clips this painter has asked ArtLibrary for, by name (only found ones are kept).
var _clips: Dictionary = {}
var _clips_of := ""


func _clip(clip_name: String) -> Dictionary:
	if _clips_of != character_id:
		_clips.clear()
		_clips_of = character_id
	var c: Dictionary = _clips.get(clip_name, {})
	if c.is_empty():
		c = ArtLibrary.clip(character_id, clip_name)
		if not c.is_empty():
			_clips[clip_name] = c
	return c


func _plan(clip_name: String, clip: Dictionary, f: int) -> Array:
	var per: Dictionary = _plans.get(clip_name, {})
	if per.has(f):
		return per[f]
	var parts: Dictionary = _rig["parts"]
	var guard := GUARD_CLIPS.has(clip_name)
	var guard_y := 0.0
	if guard:
		guard_y = float(_sample(clip, "head", f, parts.get("head", {}))[1]) + GUARD_BELOW
	var out: Array = []
	var complete := true
	for part: String in _draw_order(clip, f, parts):
		var spec: Dictionary = parts.get(part, {})
		if spec.is_empty():
			continue
		var pose := _sample(clip, part, f, spec)
		if guard and (part == "frontHand" or part == "backHand") and pose[1] < guard_y:
			pose[1] = guard_y + (pose[1] - guard_y) * GUARD_KEEP
		var local := Transform2D(pose[2], Vector2(pose[3], pose[4]), 0.0, Vector2(pose[0], pose[1]))
		var parent := str(spec.get("parent", ""))
		var parent_own := _part_transform(clip, parent, f, parts) if parent != "" else Transform2D.IDENTITY
		var skipped := not PACK_EXTRAS and spec.has("spring")
		var tex: Texture2D = null
		var rect := Rect2()
		if not skipped:
			var slot := _slot(clip, part, f, spec)
			var textures: Dictionary = spec.get("textures", {})
			if part == "head" and not PACK_FACES:
				slot = "" # the head's own face, below
			if not textures.has(slot):
				slot = str(spec.get("texture", "normal"))
			var file: Variant = textures.get(slot, null)
			if file != null:
				tex = ArtLibrary.character_texture(character_id, str(file))
				complete = complete and tex != null
				var w := float(spec.get("width", 32))
				var h := float(spec.get("height", 32))
				var pivot: Dictionary = spec.get("pivot", {"x": 0.5, "y": 0.5})
				var geo: Dictionary = spec.get("textureGeometry", {}).get(slot, {})
				if not geo.is_empty():
					w = float(geo.get("width", w))
					h = float(geo.get("height", h))
					pivot = geo.get("pivot", pivot)
				rect = Rect2(-w * float(pivot["x"]), -h * float(pivot["y"]), w, h)
		out.append([part, pose, local, parent, parent_own, skipped, tex, rect, clampf(pose[5], 0.0, 1.0)])
	# Each part's transform composed with its parent's, as draw() would without springs or eased
	# limbs, and whether it is the hand or the head (draw() reports where those are).
	var world := {}
	for e: Array in out:
		var m: Transform2D = e[2]
		if e[3] != "":
			m = (world[e[3]] if world.has(e[3]) else e[4]) * m
		world[e[0]] = m
		e.append(m)
		e.append(1 if e[0] == "frontHand" else (2 if e[0] == "head" else 0))
	if complete:
		if _planned >= PLAN_LIMIT:
			_plans.clear()
			_planned = 0
		per[f] = out
		_plans[clip_name] = per
		_planned += 1
	return out


## [x, y, rotation, scaleX, scaleY, opacity] of a part at a frame: keys eased with the next key's
## easing; rest_offset clips add the rig's rest position; parts without keys stand at rest.
func _sample(clip: Dictionary, part: String, f: int, spec: Dictionary) -> Array:
	var rest: Dictionary = spec.get("rest", {})
	var keys: Array = clip.get("tracks", {}).get(part, [])
	if keys.is_empty():
		return [float(rest.get("x", 0)), float(rest.get("y", 0)), float(rest.get("rotation", 0)),
			float(rest.get("scaleX", 1)), float(rest.get("scaleY", 1)), float(rest.get("opacity", 1))]
	var a: Array = keys[0]
	var b: Array = []
	for k: Array in keys:
		if int(k[0]) <= f:
			a = k
		else:
			b = k
			break
	var v := [float(a[1]), float(a[2]), float(a[3]), float(a[4]), float(a[5]), float(a[6])]
	if not b.is_empty() and int(b[0]) > int(a[0]) and int(a[0]) <= f:
		var t := float(f - int(a[0])) / float(int(b[0]) - int(a[0]))
		var e := _ease(int(b[7]), t)
		for i in 6:
			v[i] = lerpf(float(a[i + 1]), float(b[i + 1]), e)
	if int(clip.get("pm", 0)) == 1:
		v[0] += float(rest.get("x", 0))
		v[1] += float(rest.get("y", 0))
	return v


func _part_transform(clip: Dictionary, part: String, f: int, parts: Dictionary) -> Transform2D:
	var p := _sample(clip, part, f, parts.get(part, {}))
	return Transform2D(p[2], Vector2(p[3], p[4]), 0.0, Vector2(p[0], p[1]))


func _slot(clip: Dictionary, part: String, f: int, spec: Dictionary) -> String:
	var slot := str(spec.get("texture", "normal"))
	for k: Array in clip.get("tex", {}).get(part, []):
		if int(k[0]) <= f:
			slot = str(k[1])
	return slot


func _draw_order(clip: Dictionary, f: int, parts: Dictionary) -> Array:
	var chosen: Array = []
	for o: Array in clip.get("order", []):
		if int(o[0]) <= f:
			chosen = o[1]
	var order: Array = chosen.duplicate()
	# Parts the clip's order doesn't name (CPU-less rigs, extras) go in by their z.
	var rest: Array = []
	for p: String in parts.keys():
		if not order.has(p):
			rest.append(p)
	rest.sort_custom(func(a: String, b: String) -> bool: return float(parts[a].get("z", 0)) < float(parts[b].get("z", 0)))
	if order.is_empty():
		return rest
	for p: String in rest:
		order.append(p)
	return order


static func _ease(i: int, t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	match i:
		1: return 0.0 # step: hold until the key
		2: return t * t
		3: return 1.0 - (1.0 - t) * (1.0 - t)
		4: return t * t * (3.0 - 2.0 * t)
		5:
			var c1 := 1.70158
			var c3 := c1 + 1.0
			return 1.0 + c3 * pow(t - 1.0, 3) + c1 * pow(t - 1.0, 2)
		6:
			if t == 0.0 or t == 1.0:
				return t
			return pow(2.0, -10.0 * t) * sin((t * 10.0 - 0.75) * TAU / 3.0) + 1.0
	return t


## Springs on split pieces: they lean against the fighter's motion and wobble back, stiff or loose
## by the rig's settings (stiffness and bounce, 0 to 1).
func _step_springs() -> void:
	if _spring_parts.is_empty() and not _rig.is_empty():
		_spring_parts = ["-"] # none found yet: marks the list as made
		for part: String in _rig.get("parts", {}).keys():
			if not (_rig["parts"][part].get("spring", {}) as Dictionary).is_empty():
				_spring_parts.append(part)
	for part: String in _spring_parts:
		if part == "-":
			continue
		var spring: Dictionary = _rig["parts"][part]["spring"]
		var s: Array = _springs.get(part, [0.0, 0.0])
		var stiffness := 0.04 + 0.3 * float(spring.get("stiffness", 0.5))
		var damping := 0.04 + 0.3 * (1.0 - float(spring.get("bounce", 0.5)))
		var target := clampf(-_vx * 2.5 + _vy * 1.2, -0.7, 0.7)
		s[1] = s[1] * (1.0 - damping) + (target - s[0]) * stiffness
		s[0] = clampf(s[0] + s[1], -0.9, 0.9)
		_springs[part] = s


func _spring_angle(part: String) -> float:
	return float(_springs.get(part, [0.0, 0.0])[0])
