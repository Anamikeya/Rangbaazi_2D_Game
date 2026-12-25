class_name TouchControls
extends Control
## On-screen controls for phones and tablets.
##   Left thumb: a Left / Right pad in the bottom-left corner. Above and below it are the Up and
##     Down zones, drawn as half-moons the width of the pad with a big arrow each: slide the thumb
##     up off the pad, or tap the upper half-moon, to hold Up; the same below for Down (the lower
##     one runs to the screen's bottom edge, so the recovery is easy to hit). They aim a heavy
##     (Up + Heavy is the recovery, Down + Heavy the slam) or an air dodge. Up / Down count only
##     outside the pad's band, so a thumb drifting a little while it steers never presses them.
##   Right thumb: two big buttons, Kick (the light attack) and Jump; Heavy and Dodge beside them;
##     a fixed Combo (Kick and Heavy at once: the flurry) at the right edge; and, only while a
##     weapon is in hand, Throw beside Kick with the weapon on it and a gold ring. Kick always says
##     "Kick"; armed, it shows the weapon and what it does with it as a small caption. For a
##     strongman (Veer, Dewashish: special powers v1) with empty hands the same button is there as
##     "Grab", with a dark wedge while the grab cools down, and says "Throw" in gold while they
##     carry someone.
##   Everything drawn at rest stays in the band under floor_clear_y, where the arena's floor sits,
##   so no control covers the floor or anyone standing on it.
## The scene ORs buttons() into P1's buttons, so touch, keys and pad can be used together.
##
## Multi-touch: each finger (touch index) is tracked on its own, so a thumb can hold the move pad
## while the other presses Heavy. A finger that lands on the move pad keeps steering it wherever it
## slides until it lifts; a finger on the buttons can slide from one button to another.
##
## Drawn to read over any sky (rooms v1, fix 6): a dark translucent fill, the accent colour while
## pressed, and labels with a dark outline.
##
## Settings' "Touch buttons: Small / Medium / Large" and "Opacity: Low / Medium / High" (rooms v1,
## fix 20) are read here: GameSettings.touch_scale multiplies every size and every distance from the
## corners below (the constants are Medium), and GameSettings.touch_alpha the fills and rings. The
## floor line (floor_clear_y) follows, so the arena moves with the buttons.
##
## Feel and state (audit: input-touch-1, -2, -4, -8, -9):
##   a button dips while held, pops back on release and sends a ring out on the press, with a short
##     vibration on a phone (UiFx.haptic "tap");
##   Dodge shows its cooldown as a dark wedge that drains, and flashes when it is back; pressed too
##     early it shakes instead of dipping. Kick shows the weapon's charges left, its ring red on the
##     last one and "Throw it" once it is empty. The Up arrow greys while the recovery is spent, and
##     pulses gold with Heavy ("Up + Heavy") while you are off the stage and still have it
##     (show_fighter, which only reads the fighter the scene hands it);
##   a tap shorter than a sim tick is kept for the scene (take_tapped, see InputFilter);
##   everything keeps clear of the notch, the camera cut-out and the rounded corners on a phone
##     (UiTheme.safe_insets: zero on a desktop and in a browser).
##
## Lives in its own CanvasLayer, full screen, and ignores the mouse (mouse_filter IGNORE), so it
## never blocks the HUD buttons. Reading only: it never touches GameState.

## What a finger is on.
const NOTHING := -2
const MOVE := -1

## The move pad: a round Left button and a round Right button side by side.
const MOVE_RADIUS := 112.0
const MOVE_GAP := 36.0
## Centre of the Left button, measured from the bottom-left corner. Raised (from 230) so the Down
## half-moon under the pad is DOWN_ZONE_MIN tall or more (rooms v1, fix 18).
const MOVE_FROM_CORNER := Vector2(192, 240)
## A finger counts as on the move pad this far left or right of its buttons, anywhere below them
## to the screen's edge (the Down zone)...
const MOVE_REACH := 70.0
## ...and this far above them: the Up zone.
const UP_ZONE := 120.0
## The Down zone is at least this tall (from the pad's bottom to the screen's edge).
const DOWN_ZONE_MIN := 100.0
## A finger this close to the middle of the pad (between the two buttons) presses neither way.
const MOVE_DEAD := 24.0
## The Up / Down arrows: from tip to base at least this long.
const ARROW_SIZE := 54.0
## Buttons are hit a little outside their circles.
const BUTTON_REACH := 1.18

const COMBO := Buttons.LIGHT | Buttons.HEAVY

## Right-side buttons: sim buttons, label, radius, centre measured from the bottom-right corner.
## Every one sits in the band under the floor line (BAND_HEIGHT, as tall as the move pad reaches),
## so nothing drawn covers the floor or anyone standing on it (rooms v1, fix 5, as built): Kick
## (first: tests read it) in the corner, Jump to its left; Dodge and Heavy in the band's upper row,
## in the gaps beside Jump, Dodge the nearer to Kick (it is the parry, timed to a hit, so the thumb
## has the shortest way to it: final round); Combo at the right edge over Kick; Throw under Dodge,
## beside Kick, shown only while armed (fix 17). Combo and Throw are at least 112 px across at
## Medium (Android's 48 dp touch target, with BUTTON_REACH, at the phone's density).
const PAD_BUTTONS := [
	[Buttons.LIGHT, "Kick", 116.0, Vector2(240, 170)],
	[Buttons.JUMP, "Jump", 100.0, Vector2(560, 118)],
	[Buttons.HEAVY, "Heavy", 74.0, Vector2(700, 272)],
	[Buttons.DODGE, "Dodge", 74.0, Vector2(420, 272)],
	[COMBO, "Combo", 66.0, Vector2(76, 284)],
	[Buttons.DROP_WEAPON, "Throw", 56.0, Vector2(396, 64)],
]
## The height of the band the controls are drawn in, from the screen's bottom at Medium: the move
## pad's top (MOVE_FROM_CORNER.y + MOVE_RADIUS). No button rises above it.
const BAND_HEIGHT := 352.0

const FILL := Color(0.05, 0.045, 0.07, 0.38)
const FILL_PRESSED := Color(0.949, 0.663, 0.0, 0.6) # UiTheme.ACCENT at 0.6
const RING := Color(1, 1, 1, 0.55)
const LABEL := Color(1, 1, 1, 0.92)
const LABEL_OUTLINE := Color(0, 0, 0, 0.7)
const OUTLINE_SIZE := 6
## The smallest a button's label shrinks to (label_fit).
const LABEL_MIN := 20
const ZONE_FILL := Color(0.05, 0.045, 0.07, 0.22)

const ARMED_RING := Color(1, 0.82, 0.25, 0.9)
## Kick's ring on a weapon's last charge, and an empty one.
const LAST_RING := Color(1.0, 0.42, 0.38, 0.95)
## The wedge over Dodge while it cools down.
const COOL_FILL := Color(0, 0, 0, 0.5)
## Press feel, in seconds: the dip while held, the pop on release, the ring a press sends out, the
## shake of a press that can't work, and Dodge's flash when it is back.
const DIP_SEC := 0.05
const DIP_SCALE := 0.92
const POP_SEC := 0.14
const POP_SCALE := 1.06
const RIPPLE_SEC := 0.18
const SHAKE_SEC := 0.12
const READY_SEC := 0.25
## The Up arrow's own small disc in the notch at the top of the pad (as a fraction of the pad's
## radius), so it reads as a control at rest.
const UP_DISC := 0.4
const POWER_OFF := 0
const POWER_GRAB := 1
const POWER_THROW := 2
const POWER_LABELS: Array[String] = ["Throw", "Grab", "Throw"]
## The weapon's verb under "Kick" while armed.
const CAPTION_SIZE := 28

## The local fighter's weapon (Weapons id, 0 for none), set by the scene: Kick shows it and what it
## does with it, and Throw shows only while there is one.
var weapon := 0:
	set(value):
		if value != weapon:
			weapon = value
			queue_redraw()

## Dodge's cooldown still to run, 1 (just used) to 0 (ready), and whether it can't be used at all
## now (the air dodge is spent).
var dodge_wait := 0.0
var dodge_spent := false
## The weapon's charges left and when full (0 and 0 unarmed).
var ammo := 0
var ammo_full := 0
## The special power on the Throw button (special powers v1): POWER_OFF, or with empty hands
## POWER_GRAB (press to grab) and POWER_THROW (carrying: press to throw); and the grab's cooldown
## still to run, 1 to 0 (1 too while a reach or a throw is still playing out).
var power_mode := POWER_OFF
var power_wait := 0.0
## The recovery (Up + Heavy) is spent until you land: the Up arrow greys.
var up_spent := false
## Off the stage with the recovery still in hand: the Up arrow and Heavy pulse gold.
var up_prompt := false

## Shown but asleep: drawn dimmed, pressing nothing (under the how-to-play callouts, fix 27).
var frozen := false:
	set(value):
		if value != frozen:
			frozen = value
			release_all()
			modulate = Color(1, 1, 1, 0.6 if value else 1.0)

## touch index -> NOTHING, MOVE or an index into PAD_BUTTONS.
var _targets: Dictionary[int, int] = {}
## touch index -> where the finger is now, for fingers on the move pad.
var _move_fingers: Dictionary[int, Vector2] = {}
## Buttons pressed since the scene last took them (take_tapped), held or not.
var _tapped := 0
## Per PAD_BUTTONS index: when it was last pressed and let go (msec; far in the past for never),
## and whether that press could do nothing (Dodge on cooldown).
var _pressed_msec := PackedInt64Array()
var _released_msec := PackedInt64Array()
var _dead_press := PackedByteArray()
var _dodge_ready_msec := -100000
var _power_ready_msec := -100000
var _seen_recovery := false
var _stage: StageDefinition
var _stage_left := 0.0
var _stage_right := 0.0
var _stage_floor := 0.0


## Whether this device wants on-screen controls: a touchscreen, a phone or tablet (app or
## browser), or --touch on the command line (to test them on a desktop).
static func wanted() -> bool:
	return forced() or handheld() or DisplayServer.is_touchscreen_available()


static func forced() -> bool:
	return OS.get_cmdline_user_args().has("--touch") or OS.get_cmdline_args().has("--touch")


## A phone or tablet (app or browser). Elsewhere, e.g. a laptop with a touchscreen, the scene
## hides the controls while keys or a pad are in use.
static func handheld() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_changed.connect(release_all)
	_ensure_marks()


func _ensure_marks() -> void:
	if _pressed_msec.size() == PAD_BUTTONS.size():
		return
	_pressed_msec.resize(PAD_BUTTONS.size())
	_released_msec.resize(PAD_BUTTONS.size())
	_dead_press.resize(PAD_BUTTONS.size())
	_pressed_msec.fill(-100000)
	_released_msec.fill(-100000)


## Redraws while something on the controls is moving (a press settling, Dodge cooling down, the
## Up + Heavy prompt), and only then.
func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if dodge_wait > 0.0 or power_wait > 0.0 or up_prompt or _animating(Time.get_ticks_msec()):
		queue_redraw()


func _animating(now: int) -> bool:
	if now - _dodge_ready_msec < int(READY_SEC * 1000.0):
		return true
	for i in _pressed_msec.size():
		if now - _pressed_msec[i] < 260 or now - _released_msec[i] < 260:
			return true
	return false


## Shows the local fighter's state on the buttons: the weapon in hand and its charges, Dodge's
## cooldown, the recovery spent, and the Up + Heavy prompt off the stage. Reads only; null clears.
## `count_use`: the person did the recovery themselves on these controls, so it counts towards
## dropping the prompt (GameSettings.up_hints_left). `power` is the fighter's special power
## (rules.power_of): a strongman's Throw button is Grab, then Throw.
func show_fighter(f: Fighter, rules: MatchRules, count_use := false, power := Powers.NONE) -> void:
	if f == null or rules == null or not f.is_active():
		weapon = 0
		_set_power(POWER_OFF, 0.0)
		_set_state(0.0, false, 0, 0, false, false)
		return
	weapon = f.weapon
	var mode := power_mode_of(f, power)
	_set_power(mode, power_wait_of(f) if mode == POWER_GRAB else 0.0)
	var cool := float(f.dodge_cooldown) / maxf(1.0, float(rules.tuning.dodge_cooldown_frames))
	var have := f.weapon > 0 and f.weapon < WeaponTable.COUNT
	var airborne := not f.grounded
	# The recovery just went: one use nearer to not needing the prompt.
	if count_use and f.recovery_used and not _seen_recovery and GameSettings.up_hints_left > 0:
		GameSettings.up_hints_left -= 1
		GameSettings.save()
	_seen_recovery = f.recovery_used
	var prompt := airborne and not f.recovery_used and f.root_frames == 0 and GameSettings.up_hints_left > 0 \
		and f.action == Fighter.Action.IDLE and _off_stage(f, rules.stage)
	_set_state(clampf(cool, 0.0, 1.0), airborne and f.air_dodge_used, f.weapon_supply if have else 0,
		Weapons.supply_of(f.weapon) if have else 0, airborne and f.recovery_used, prompt)


func _set_state(cool: float, spent: bool, charges: int, full: int, no_up: bool, prompt: bool) -> void:
	if dodge_wait > 0.0 and cool <= 0.0:
		_dodge_ready_msec = Time.get_ticks_msec()
	if cool == dodge_wait and spent == dodge_spent and charges == ammo and full == ammo_full and no_up == up_spent and prompt == up_prompt:
		return
	dodge_wait = cool
	dodge_spent = spent
	ammo = charges
	ammo_full = full
	up_spent = no_up
	up_prompt = prompt
	queue_redraw()


## What the Throw button is for fighter `f` with special power `power`: POWER_OFF with a weapon in
## hand (Throw throws it: the sim's rule too) or without a power; POWER_THROW while someone is in
## their hands; else POWER_GRAB.
static func power_mode_of(f: Fighter, power: int) -> int:
	if power == Powers.NONE or f.weapon != Weapons.NONE:
		return POWER_OFF
	return POWER_THROW if f.holding > 0 and f.action == Fighter.Action.GRAB else POWER_GRAB


## How much of the wait before the next grab is left, 1 to 0: 1 while a reach or a throw is still
## playing out, then the cooldown running down.
static func power_wait_of(f: Fighter) -> float:
	if f.action == Fighter.Action.GRAB:
		return 1.0
	return clampf(float(f.power_cooldown) / float(Powers.COOLDOWN_FRAMES), 0.0, 1.0)


func _set_power(mode: int, wait: float) -> void:
	if mode == power_mode and wait == power_wait:
		return
	if power_mode == POWER_GRAB and mode == POWER_GRAB and power_wait > 0.0 and wait <= 0.0:
		_power_ready_msec = Time.get_ticks_msec()
	power_mode = mode
	power_wait = wait
	queue_redraw()


## Whether the fighter is past the stage's sides or under its lowest floor (where only the
## recovery gets you back).
func _off_stage(f: Fighter, stage: StageDefinition) -> bool:
	if stage == null or stage.platforms.is_empty():
		return false
	if stage != _stage:
		_stage = stage
		_stage_left = INF
		_stage_right = -INF
		_stage_floor = INF
		for p in stage.platforms:
			_stage_left = minf(_stage_left, Fx.to_float(p.min_x))
			_stage_right = maxf(_stage_right, Fx.to_float(p.max_x))
			_stage_floor = minf(_stage_floor, Fx.to_float(p.max_y))
	var x := Fx.to_float(f.pos_x)
	return x < _stage_left - 0.3 or x > _stage_right + 0.3 or Fx.to_float(f.pos_y) < _stage_floor - 0.2


## Whether a weapon is in hand (Throw shows, Kick shows the weapon).
func armed() -> bool:
	return weapon > 0 and weapon < WeaponTable.COUNT


## The size factor from Settings (1 = Medium, the constants above).
static func scale_k() -> float:
	return GameSettings.touch_scale


## PAD_BUTTONS[i]'s radius at the current size.
static func radius_of(i: int) -> float:
	return float(PAD_BUTTONS[i][2]) * scale_k()


## The move pad's buttons' radius at the current size.
static func move_radius() -> float:
	return MOVE_RADIUS * scale_k()


## A colour with its opacity scaled by Settings' "Opacity" (never past opaque).
static func _faded(c: Color) -> Color:
	return Color(c, minf(1.0, c.a * GameSettings.touch_alpha))


## Every held button, as Buttons flags. Nothing while hidden or frozen.
func buttons() -> int:
	if not is_visible_in_tree() or frozen:
		return Buttons.NONE
	var b := Buttons.NONE
	for index: int in _targets:
		var target: int = _targets[index]
		if target == MOVE:
			b |= _move_buttons(_move_fingers[index])
		elif target >= 0 and _shown(target):
			b |= PAD_BUTTONS[target][0] as int
	return b & Buttons.KNOWN


## The buttons pressed since the last call, still held or not (a tap shorter than a sim tick), then
## forgets them. Nothing while hidden or frozen.
func take_tapped() -> int:
	var b := _tapped
	_tapped = 0
	if not is_visible_in_tree() or frozen:
		return Buttons.NONE
	return b & Buttons.KNOWN


## Lets go of everything, e.g. when hidden or when the app loses focus mid-touch.
func release_all() -> void:
	_targets.clear()
	_move_fingers.clear()
	_tapped = 0
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release_all()


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and not frozen:
		handle(event)


## Tracks a finger from a touch or drag event. The scene also hands over the touch that made it
## show the controls, which arrived while they were still hidden.
func handle(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		var pos := _local(touch.position)
		if touch.pressed and not touch.canceled:
			# A press for an index we still track means its release never came: start over.
			var target := _target_at(pos)
			_targets[touch.index] = target
			if target == MOVE:
				_move_fingers[touch.index] = pos
				_tapped |= _move_buttons(pos)
			else:
				_move_fingers.erase(touch.index)
			if target >= 0:
				_mark_press(target)
			if target != NOTHING:
				UiFx.haptic("tap")
		else:
			var was: int = _targets.get(touch.index, NOTHING)
			if was >= 0:
				_mark_release(was)
			_targets.erase(touch.index)
			_move_fingers.erase(touch.index)
		queue_redraw()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if not _targets.has(drag.index):
			return
		var pos := _local(drag.position)
		if _targets[drag.index] == MOVE:
			_move_fingers[drag.index] = pos
		else:
			var before: int = _targets[drag.index]
			var now := _button_at(pos) # slide between buttons; off them presses nothing
			_targets[drag.index] = now
			if now != before:
				if before >= 0:
					_mark_release(before)
				if now >= 0:
					_mark_press(now)
					UiFx.haptic("tap")
		queue_redraw()


## A finger came down on button i: remembered for the scene (take_tapped) and for the press feel.
func _mark_press(i: int) -> void:
	_ensure_marks()
	var button: int = PAD_BUTTONS[i][0]
	_tapped |= button
	_pressed_msec[i] = Time.get_ticks_msec()
	_dead_press[i] = 1 if (button == Buttons.DODGE and (dodge_wait > 0.0 or dodge_spent)) \
		or (button == Buttons.DROP_WEAPON and not armed() and power_mode == POWER_GRAB and power_wait > 0.0) else 0


func _mark_release(i: int) -> void:
	_ensure_marks()
	_released_msec[i] = Time.get_ticks_msec()


## How big button i is drawn now (1 at rest): it dips while held and pops back on release.
func press_scale(i: int, held: bool, now: int) -> float:
	if _pressed_msec.size() != PAD_BUTTONS.size():
		return 1.0
	if held:
		if _dead_press[i] != 0:
			return 1.0
		return lerpf(1.0, DIP_SCALE, clampf((now - _pressed_msec[i]) / (DIP_SEC * 1000.0), 0.0, 1.0))
	var t := (now - _released_msec[i]) / (POP_SEC * 1000.0)
	if t < 0.0 or t >= 1.0:
		return 1.0
	# Up from the dip past its size, then back: one smooth hump.
	return lerpf(DIP_SCALE, 1.0, minf(1.0, t * 2.5)) + (POP_SCALE - 1.0) * sin(PI * t)


## Event position (viewport coordinates) in this control's coordinates.
func _local(viewport_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * viewport_pos


# ---- layout ----

## Where a finger presses this button, in this control's coordinates (the viewport's, as it fills
## the screen). Left / Right: the centre of that half of the move pad. Up / Down: the middle of the
## half-moon above or below the pad (which presses only Up or Down). Kick and Heavy at once: Combo.
## The others: the centre of their circle. For tests.
func point_for(button: int) -> Vector2:
	for i in PAD_BUTTONS.size():
		if PAD_BUTTONS[i][0] == button:
			return _button_center(i)
	match button:
		Buttons.LEFT:
			return _left_center()
		Buttons.RIGHT:
			return _right_center()
		Buttons.UP:
			return _move_middle() + Vector2(0, -(MOVE_RADIUS + UP_ZONE * 0.5) * scale_k())
		Buttons.DOWN:
			return _move_middle() + Vector2(0, move_radius() + _down_zone() * 0.5)
	assert(false, "No touch control for button %d" % button)
	return Vector2.ZERO


## The screen y the floor sits on under touch (rooms v1, 2.4): the highest top of anything drawn at
## rest, the move pad and every button (Throw too, though it shows only while armed), in a view of
## this size (728 at 1080 tall at Medium), so the floor and everyone standing on it are above the
## controls. The Up zone is above it but drawn only while held, under the thumb (its arrow sits in
## the pad's top). ArenaView reads it, so moving or resizing these buttons (Settings' touch size
## too) moves the arena with them.
static func floor_clear_y(view: Vector2) -> float:
	var top := view.y
	for c: Array in drawn_circles(view):
		top = minf(top, (c[0] as Vector2).y - float(c[1]))
	return top


## The free part of the band under the floor line, between the move pad's reach and the leftmost
## right-hand button, in a view of this size: the arena's KO feed goes here under touch, so it
## covers nobody.
static func free_band(view: Vector2) -> Rect2:
	var k := scale_k()
	var safe := UiTheme.safe_insets()
	var left := safe.x + (MOVE_FROM_CORNER.x + MOVE_RADIUS * 3.0 + MOVE_GAP + MOVE_REACH) * k + 16.0
	var right := view.x
	for b: Array in PAD_BUTTONS:
		right = minf(right, view.x - safe.z - ((b[3] as Vector2).x + float(b[2])) * k - 16.0)
	var top := floor_clear_y(view)
	return Rect2(left, top, maxf(0.0, right - left), view.y - top)


## Every circle drawn at rest in a view of this size, [centre, radius]: the move pad's two and each
## button's (Throw included).
static func drawn_circles(view: Vector2) -> Array:
	var k := scale_k()
	var left := pad_corner(view)
	var out: Array = [[left, MOVE_RADIUS * k], [left + Vector2((MOVE_RADIUS * 2 + MOVE_GAP) * k, 0), MOVE_RADIUS * k]]
	for i in PAD_BUTTONS.size():
		out.append([button_corner(i, view), float(PAD_BUTTONS[i][2]) * k])
	return out


## The Left button's centre in a view of this size: MOVE_FROM_CORNER from the bottom-left corner,
## in from the screen's cut-outs (UiTheme.safe_insets; zero off a phone).
static func pad_corner(view: Vector2) -> Vector2:
	var safe := UiTheme.safe_insets()
	return Vector2(safe.x + MOVE_FROM_CORNER.x * scale_k(), view.y - safe.w - MOVE_FROM_CORNER.y * scale_k())


## PAD_BUTTONS[i]'s centre in a view of this size, in from the cut-outs likewise.
static func button_corner(i: int, view: Vector2) -> Vector2:
	var safe := UiTheme.safe_insets()
	return view - Vector2(safe.z, safe.w) - (PAD_BUTTONS[i][3] as Vector2) * scale_k()


## The screen rectangles the controls cover in a view of this size (each button's circle as its
## square, the pad with its zones), so markers can keep out of them.
static func covered_rects(view: Vector2) -> Array[Rect2]:
	var k := scale_k()
	var out: Array[Rect2] = []
	var left := pad_corner(view)
	var pad_w := (MOVE_RADIUS * 4.0 + MOVE_GAP) * k
	var top := left.y - (MOVE_RADIUS + UP_ZONE) * k
	out.append(Rect2(left.x - MOVE_RADIUS * k, top, pad_w, view.y - top))
	for i in PAD_BUTTONS.size():
		var r: float = float(PAD_BUTTONS[i][2]) * k
		var c := button_corner(i, view)
		out.append(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0))
	return out


func _left_center() -> Vector2:
	return pad_corner(size)


func _right_center() -> Vector2:
	return _left_center() + Vector2((MOVE_RADIUS * 2 + MOVE_GAP) * scale_k(), 0)


## Halfway between the Left and Right buttons.
func _move_middle() -> Vector2:
	return (_left_center() + _right_center()) / 2


## The Up arrow at rest: between the pad's two circles near their tops, its tip under the floor line.
func up_arrow_at() -> Vector2:
	return _move_middle() + Vector2(0, -move_radius() * 0.6)


## How tall the Down zone is: from the pad's bottom to the screen's edge.
func _down_zone() -> float:
	return maxf(DOWN_ZONE_MIN, size.y - (_move_middle().y + move_radius()))


func _button_center(i: int) -> Vector2:
	return button_corner(i, size)


## Whether button i is on screen now: Throw only while armed, or for a strongman's grab.
func _shown(i: int) -> bool:
	return PAD_BUTTONS[i][0] != Buttons.DROP_WEAPON or throw_shown()


## Whether the Throw button is on screen: a weapon in hand, or a strongman with empty hands.
func throw_shown() -> bool:
	return armed() or power_mode != POWER_OFF


## Where a finger landing counts as on the move pad: around both buttons, with the Up zone above
## and the Down zone below, to the screen's edge.
func _move_area() -> Rect2:
	var k := scale_k()
	var top_left := _left_center() - Vector2(MOVE_RADIUS + MOVE_REACH, MOVE_RADIUS + UP_ZONE) * k
	var bottom_right := _right_center() + Vector2((MOVE_RADIUS + MOVE_REACH) * k, move_radius() + _down_zone())
	return Rect2(top_left, bottom_right - top_left)


func _target_at(pos: Vector2) -> int:
	var b := _button_at(pos)
	if b != NOTHING:
		return b
	if _move_area().has_point(pos):
		return MOVE
	return NOTHING


## The nearest shown button whose (slightly enlarged) circle holds pos, else NOTHING.
func _button_at(pos: Vector2) -> int:
	var best := NOTHING
	var best_distance := INF
	for i in PAD_BUTTONS.size():
		if not _shown(i):
			continue
		var d := pos.distance_to(_button_center(i))
		var radius := radius_of(i)
		if d <= radius * BUTTON_REACH and d < best_distance:
			best = i
			best_distance = d
	return best


## Directions pressed by a finger at pos on the move pad: Left or Right by which half it is over,
## Up or Down once it is above or below the pad's buttons (y down on screen, up in the sim).
func _move_buttons(pos: Vector2) -> int:
	var b := Buttons.NONE
	var middle := _move_middle()
	var dead := MOVE_DEAD * scale_k()
	if pos.x < middle.x - dead:
		b |= Buttons.LEFT
	elif pos.x > middle.x + dead:
		b |= Buttons.RIGHT
	if pos.y < middle.y - move_radius():
		b |= Buttons.UP
	elif pos.y > middle.y + move_radius():
		b |= Buttons.DOWN
	return b


# ---- drawing ----

## How long drawing the controls took (microseconds) since the scene last read it, for the [perf] line.
static var draw_usec := 0


func _draw() -> void:
	var from := Time.get_ticks_usec()
	_draw_controls()
	draw_usec += Time.get_ticks_usec() - from


func _draw_controls() -> void:
	var font := ThemeDB.fallback_font
	var held := buttons()

	# The Up and Down half-moons, the width of the pad, each with a big arrow (lit while held). The
	# Up one rises above the floor line, so at rest only its arrow shows, in the notch at the top of
	# the pad; the half-moon itself is drawn only while held (under the thumb).
	var k := scale_k()
	var mr := move_radius()
	var fill := _faded(FILL)
	var ring_colour := _faded(RING)
	var middle := _move_middle()
	var half_w := (MOVE_RADIUS * 2.0 + MOVE_GAP * 0.5) * k
	for v: Array in [[-1.0, UP_ZONE * k, Buttons.UP], [1.0, _down_zone(), Buttons.DOWN]]:
		var dir: float = v[0]
		var depth: float = v[1]
		var lit := (held & (v[2] as int)) != 0
		if dir < 0.0 and not lit:
			continue # at rest the Up arrow has its own small disc, drawn over the pad below
		var base_y := middle.y + dir * mr * 0.55
		var tall := dir * (depth + mr * 0.45)
		var shape := ["moon", half_w, tall]
		var points := _moon.bind(half_w, tall)
		var place := Transform2D(0.0, Vector2(middle.x, base_y))
		FlatShapes.fill(self, shape, points, place, FILL_PRESSED if lit else _faded(ZONE_FILL))
		FlatShapes.outline(self, shape, points, 3.0, place, Color(ring_colour, ring_colour.a * 0.6))
		var arrow_at := middle + Vector2(0, dir * (mr + depth * 0.5))
		_draw_arrow(arrow_at, Vector2(0, dir), ARROW_SIZE * k / 1.6, Color.WHITE if lit else LABEL, true)

	# Move pad: two circles with a big arrow each, and a knob under each finger.
	for half: Array in [[_left_center(), Vector2.LEFT, Buttons.LEFT], [_right_center(), Vector2.RIGHT, Buttons.RIGHT]]:
		var c: Vector2 = half[0]
		var lit := (held & (half[2] as int)) != 0
		DiscArt.fill(self, c, mr, FILL_PRESSED if lit else fill)
		FlatShapes.ring(self, c, mr, 4.0, ring_colour)
		_draw_arrow(c, half[1], mr * 0.42, LABEL, true)
	for index: int in _move_fingers:
		DiscArt.fill(self, _move_fingers[index], mr * 0.3, FILL_PRESSED)
	var now := Time.get_ticks_msec()
	var pulse := 0.5 + 0.5 * sin(now / 1000.0 * TAU * 2.0)
	if (held & Buttons.UP) == 0:
		# The Up arrow at rest: a small disc of its own in the notch at the top of the pad, so it
		# reads as a control (it stays under the floor line). Grey while the recovery is spent; gold
		# and pulsing, with "Up + Heavy", while you are off the stage and still have it.
		var at := up_arrow_at()
		var disc := mr * UP_DISC
		DiscArt.fill(self, at, disc, Color(0.05, 0.045, 0.07, minf(1.0, 0.62 * GameSettings.touch_alpha)))
		var up_ring := ring_colour
		var up_colour := LABEL
		if up_spent:
			up_ring = Color(ring_colour, ring_colour.a * 0.4)
			up_colour = Color(1, 1, 1, 0.3)
		elif up_prompt:
			up_ring = Color(ARMED_RING, 0.5 + 0.5 * pulse)
			up_colour = ARMED_RING
			FlatShapes.ring(self, at, disc + 6.0 + 8.0 * pulse, 5.0, Color(ARMED_RING, 0.35 * (1.0 - pulse)), disc + 10.0)
		FlatShapes.ring(self, at, disc, 3.0, up_ring)
		_draw_arrow(at + Vector2(0, disc * 0.08), Vector2.UP, disc * 0.62, up_colour, true)
		if up_prompt:
			_label(font, Vector2(middle.x, at.y - disc - 16.0), "Up + Heavy", maxi(UiTheme.SMALL, int(34 * k)), ARMED_RING)

	# Action buttons.
	var armed_now := armed()
	for i in PAD_BUTTONS.size():
		if not _shown(i):
			continue
		var center := _button_center(i)
		var button: int = PAD_BUTTONS[i][0]
		var lit := (held & button) == button
		var rest := radius_of(i)
		var radius := rest * press_scale(i, lit, now)
		var since_press := (now - _pressed_msec[i]) / 1000.0 if i < _pressed_msec.size() else 1000.0
		var dead := i < _dead_press.size() and _dead_press[i] != 0
		if dead and since_press < SHAKE_SEC:
			# A press that can't work (Dodge still cooling down) shakes instead of dipping.
			center.x += sin(since_press / SHAKE_SEC * TAU * 2.0) * 5.0 * k
		var cooling := button == Buttons.DODGE and (dodge_wait > 0.0 or dodge_spent)
		# A strongman's Grab (the Throw button with empty hands), and Throw while they carry.
		var power_now := power_mode if button == Buttons.DROP_WEAPON and not armed_now else POWER_OFF
		var grab_cooling := power_now == POWER_GRAB and power_wait > 0.0
		cooling = cooling or grab_cooling
		DiscArt.fill(self, center, radius, FILL_PRESSED if lit and not dead else fill)
		var ring := ring_colour
		var last_charge := armed_now and ammo_full > 0 and ammo <= 1
		if armed_now and (button == Buttons.LIGHT or button == Buttons.DROP_WEAPON):
			ring = LAST_RING if last_charge and button == Buttons.LIGHT else ARMED_RING
		elif button == Buttons.HEAVY and up_prompt:
			ring = Color(ARMED_RING, 0.5 + 0.5 * pulse)
		elif power_now == POWER_THROW:
			ring = ARMED_RING # someone in the hands: gold, as with a weapon
		elif cooling:
			ring = Color(ring_colour, ring_colour.a * 0.45)
		FlatShapes.ring(self, center, radius, 4.0 if button != Buttons.DROP_WEAPON else 5.0, ring, rest)
		if grab_cooling:
			FlatShapes.wedge(self, center, radius - 1.5, power_wait, COOL_FILL)
		elif cooling:
			# The cooldown as a dark wedge that drains clockwise.
			var part := 1.0 if dodge_spent and dodge_wait <= 0.0 else dodge_wait
			FlatShapes.wedge(self, center, radius - 1.5, part, COOL_FILL)
		elif power_now == POWER_GRAB:
			var ready := (now - _power_ready_msec) / (READY_SEC * 1000.0)
			if ready >= 0.0 and ready < 1.0:
				FlatShapes.ring(self, center, radius + 10.0 * ready, 5.0, Color(1, 1, 1, 0.8 * (1.0 - ready)), rest)
		elif button == Buttons.DODGE:
			var back := (now - _dodge_ready_msec) / (READY_SEC * 1000.0)
			if back >= 0.0 and back < 1.0:
				FlatShapes.ring(self, center, radius + 10.0 * back, 5.0, Color(1, 1, 1, 0.8 * (1.0 - back)), rest)
		# The ring a press sends out.
		if since_press >= 0.0 and since_press < RIPPLE_SEC and not dead:
			var out := since_press / RIPPLE_SEC
			FlatShapes.ring(self, center, rest * lerpf(1.0, 1.35, out), 4.0, Color(1, 1, 1, 0.5 * (1.0 - out)), rest)
		var text: String = PAD_BUTTONS[i][1]
		if power_now != POWER_OFF:
			text = POWER_LABELS[power_now]
		var font_size := maxi(30, int(radius * 0.34)) # the small buttons' labels stay readable
		var text_y := font_size * 0.35
		if armed_now and (button == Buttons.LIGHT or button == Buttons.DROP_WEAPON):
			# The weapon in hand on Kick (with what Kick does with it) and on Throw.
			var tex := ArtLibrary.weapon_texture(weapon)
			if tex != null:
				var w := radius * 1.05
				var h := w * tex.get_height() / maxf(1.0, tex.get_width())
				var most := radius * (0.62 if button == Buttons.LIGHT else 0.7)
				if h > most:
					w *= most / h
					h = most
				var lift := radius * (0.42 if button == Buttons.LIGHT else 0.22)
				draw_texture_rect(tex, Rect2(center + Vector2(-w / 2, -h / 2 - lift), Vector2(w, h)), false, Color(1, 1, 1, 0.95))
			if button == Buttons.LIGHT:
				text_y = radius * 0.2
				# Empty, Kick throws it (the sim's rule): say so in place of the verb.
				var empty := ammo_full > 0 and ammo <= 0
				_label(font, center + Vector2(0, radius * 0.62), EMPTY_VERB if empty else WeaponInfo.verb(weapon), CAPTION_SIZE,
					LAST_RING if empty else ARMED_RING)
				if ammo_full > 1 and ammo > 0:
					_draw_charges(font, center + Vector2(radius * 0.72, -radius * 0.72), k, last_charge)
			else:
				text_y = radius * 0.72
				font_size = 26
		font_size = label_fit(font, text, font_size, radius, text_y)
		_label(font, center + Vector2(0, text_y), text, font_size, Color(LABEL, 0.45) if cooling else ARMED_RING if power_now == POWER_THROW else LABEL)


## What Kick says under its name once the weapon in hand is empty (Kick throws it then).
const EMPTY_VERB := "Throw it"


## The weapon's charges left, in a small badge on Kick's shoulder (red on the last one).
func _draw_charges(font: Font, at: Vector2, k: float, last: bool) -> void:
	var r := 26.0 * k
	DiscArt.fill(self, at, r, Color(0.05, 0.045, 0.07, 0.9))
	FlatShapes.ring(self, at, r, 3.0, LAST_RING if last else ARMED_RING)
	var text := str(mini(ammo, 99))
	var font_size := int(30 * k) if text.length() < 2 else int(24 * k)
	_label(font, at + Vector2(0, font_size * 0.36), text, font_size, Color.WHITE)


## The font size at which `text`, its baseline text_y below a button's centre, fits inside the
## circle of that radius with its outline (the chord at the text's middle, less a margin): font_size
## or smaller, never under LABEL_MIN (final round: Combo and Throw ran past their rims).
static func label_fit(font: Font, text: String, font_size: int, radius: float, text_y: float) -> int:
	var middle := text_y - font_size * 0.35
	var chord := 2.0 * sqrt(maxf(0.0, radius * radius - middle * middle)) - 2.0 * OUTLINE_SIZE - 8.0
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if width <= chord or width <= 0.0:
		return font_size
	return maxi(LABEL_MIN, int(font_size * chord / width))


## A label centred on x with its baseline at y, outlined so it reads over a light sky.
func _label(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := at - Vector2(width / 2, 0)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, OUTLINE_SIZE, LABEL_OUTLINE)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## The verb's font size under Kick while armed (tests check every verb fits the button).
static func verb_font_size() -> int:
	return CAPTION_SIZE


## A filled triangle centred on c, pointing along dir, `half` from its centre to its tip, with a
## dark rim when `rim` is set.
func _draw_arrow(c: Vector2, dir: Vector2, half: float, color: Color, rim := false) -> void:
	var place := Transform2D(dir, Vector2(-dir.y, dir.x), c)
	var shape := ["arrow", half]
	var points := _arrow.bind(half)
	FlatShapes.fill(self, shape, points, place, color)
	if rim:
		FlatShapes.outline(self, shape, points, 2.5, place, LABEL_OUTLINE)


## An arrowhead pointing along +x.
static func _arrow(half: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(half, 0.0), Vector2(-half * 0.6, half * 0.9), Vector2(-half * 0.6, -half * 0.9)])


## A half-moon about the middle of its flat side: `tall` up (negative) or down.
static func _moon(half_w: float, tall: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for step in 25:
		var a := PI * step / 24.0
		pts.append(Vector2(-cos(a) * half_w, sin(a) * tall))
	return pts
