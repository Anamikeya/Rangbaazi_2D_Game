class_name UiFx
extends RefCounted
## Shared feel for the menus and panels (presentation only, nothing here reaches the sim):
##   press feel: every button dips while held and pops back on release (wire, from main.gd's
##     node_added hook, so no screen has to ask for it);
##   sounds by role: a primary button confirms, Back and risky answers sound lower, chips tick
##     higher, sliders tick as they move (ui_sound; the SoundDirector's own ui(kind) when it has one);
##   screen entrances: a short fade and rise (enter), never blocking input;
##   keyboard and gamepad focus: controls registered with focus_ready take focus only while keys or
##     a pad are in use (set_focusable), so a touch screen never shows a focus ring;
##   haptics: short pulses on a phone (haptic), behind Settings' Vibration.

## The SoundDirector (main.gd sets it). Untyped on purpose: its newer calls are looked up by name.
static var sound: Node
## The last input was keys or a pad: registered controls take focus, and screens grab it.
static var focusable := false
## Everything lands at once (the scene smoke and tests measure layouts right after opening).
static var instant := false

const GROUP := &"ui_focus"
const ENTER_SEC := 0.18
const ENTER_RISE := 34.0
const PRESS_SEC := 0.05
const POP_SEC := 0.16
## A slider ticks at most this often while it moves.
const SLIDE_TICK_MSEC := 45

## What ui_sound plays where the SoundDirector has no ui(kind) yet: [sound, dB, pitch].
const FALLBACK := {
	"click": ["click", -6.0, 1.0],
	"back": ["click", -6.0, 0.75],
	"toggle": ["click", -7.0, 1.25],
	"confirm": ["pickup", -7.0, 1.2],
	"slide": ["click", -14.0, 1.0],
	"tick": ["click", -12.0, 1.4],
	"error": ["hurt", -9.0, 0.8],
	"whoosh": ["jump", -9.0, 0.8],
	"pop": ["click", -8.0, 1.5],
}
const ROOM_FALLBACK := {
	"join": ["pickup", -6.0, 0.9],
	"leave": ["land", -10.0, 0.7],
	"start": ["guts", -5.0, 1.0],
}
## Button labels that go back or away: they sound like Back.
const BACK_WORDS := ["Back", "Cancel", "Close", "No", "Stay", "Menu", "Leave room", "Leave match", "Quit game"]

## Pulse lengths in milliseconds. "tap" is a touch button going down; the rest are match events.
const HAPTIC_MS := {"tap": 10, "pickup": 12, "hit": 14, "hurt": 26, "heavy": 40, "error": 30, "start": 60, "ko": 110}
## The last pulse asked for and how many were sent, for tests.
static var last_haptic := ""
static var haptics_sent := 0
static var _haptic_msec := -1000
static var _haptic_ms := 0
static var _slide_msec := -1000


# ---- sounds ----

## A menu sound by role: "click", "back", "toggle", "slide", "error", "confirm", "tick", "whoosh",
## "pop". `ratio` (0 to 1) pitches a slider's tick by where it is.
static func ui_sound(kind: String, ratio := -1.0) -> void:
	if sound == null or not is_instance_valid(sound):
		return
	if sound.has_method("ui"):
		sound.call("ui", kind)
		return
	var f: Array = FALLBACK.get(kind, FALLBACK["click"])
	var pitch := float(f[2])
	if ratio >= 0.0:
		pitch = lerpf(0.9, 1.4, clampf(ratio, 0.0, 1.0))
	sound.call("play", f[0], f[1], pitch)


## A lobby event: "join", "leave", "chat", "start".
static func room_event(kind: String) -> void:
	if sound == null or not is_instance_valid(sound):
		return
	if sound.has_method("room_event"):
		sound.call("room_event", kind)
	elif ROOM_FALLBACK.has(kind):
		var f: Array = ROOM_FALLBACK[kind]
		sound.call("play", f[0], f[1], f[2])


## A short jingle by name, where the SoundDirector has one.
static func sting(kind: String) -> void:
	if sound != null and is_instance_valid(sound) and sound.has_method("sting"):
		sound.call("sting", kind)


# ---- haptics ----

## A short vibration on a phone or tablet: "tap" (a touch button), "hit" (yours landed), "hurt" (you
## were hit), "heavy", "ko", "pickup", "start", "error". Does nothing with Settings' Vibration off,
## and nothing on a desktop. A weaker pulse never cuts a stronger one short.
static func haptic(kind: String) -> void:
	var ms := int(HAPTIC_MS.get(kind, 0))
	if ms <= 0 or not GameSettings.haptics:
		return
	var now := Time.get_ticks_msec()
	if now - _haptic_msec < _haptic_ms and ms <= _haptic_ms:
		return
	_haptic_msec = now
	_haptic_ms = ms
	last_haptic = kind
	haptics_sent += 1
	if TouchControls.handheld():
		Input.vibrate_handheld(ms)


# ---- press feel ----

## Gives a new node its feel: buttons dip, pop and sound by role; sliders tick. Call for every node
## added to the tree (main.gd's node_added hook).
static func wire(node: Node) -> void:
	var button := node as BaseButton
	if button != null:
		if button.has_meta(&"ui_wired"):
			return
		button.set_meta(&"ui_wired", true)
		button.button_down.connect(func() -> void: _press(button, true))
		button.button_up.connect(func() -> void: _press(button, false))
		button.pressed.connect(func() -> void: ui_sound(sound_of(button)))
		return
	var slider := node as Slider
	if slider != null and not slider.has_meta(&"ui_wired"):
		slider.set_meta(&"ui_wired", true)
		slider.drag_started.connect(func() -> void: slider.set_meta(&"ui_drag", true))
		slider.drag_ended.connect(func(_changed: bool) -> void: slider.set_meta(&"ui_drag", false))
		slider.value_changed.connect(func(_v: float) -> void:
			# Only a hand on it ticks: a value set from code (the lobby syncing) is silent.
			if not bool(slider.get_meta(&"ui_drag", false)) and not slider.has_focus():
				return
			var now := Time.get_ticks_msec()
			if now - _slide_msec >= SLIDE_TICK_MSEC:
				_slide_msec = now
				ui_sound("slide", slider.ratio))


## The sound a button makes: its "ui_sound" meta (make_primary: "confirm"; make_danger: "back"), a
## chip's "toggle", "back" for Back, Cancel and the like, else "click".
static func sound_of(button: BaseButton) -> String:
	if button.has_meta(&"ui_sound"):
		return str(button.get_meta(&"ui_sound"))
	if button.toggle_mode:
		return "toggle"
	var b := button as Button
	if b != null and BACK_WORDS.has(b.text):
		return "back"
	return "click"


## How small a button of this width gets while held: about 12 px in from each side, so a wide card
## and a small chip move alike.
static func press_scale(width: float) -> float:
	return clampf(1.0 - 24.0 / maxf(width, 1.0), 0.9, 0.985)


static func _press(button: BaseButton, down: bool) -> void:
	if instant or button.has_meta(&"ui_no_scale") or not button.is_inside_tree() or button.disabled:
		return
	button.pivot_offset = button.size / 2.0
	var t := _fresh_tween(button, &"ui_press")
	if down:
		t.tween_property(button, "scale", Vector2.ONE * press_scale(button.size.x), PRESS_SEC)
	else:
		# The release pop: a little past its size, then settling.
		var over := 1.0 + (1.0 - press_scale(button.size.x)) * 0.6
		t.tween_property(button, "scale", Vector2.ONE * over, POP_SEC * 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		t.tween_property(button, "scale", Vector2.ONE, POP_SEC * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A one-off pop for something that just changed or arrived (a new lobby chip, "Copied!").
static func pop(c: Control, from := 0.6) -> void:
	if instant or not c.is_inside_tree():
		return
	c.pivot_offset = c.size / 2.0
	c.scale = Vector2.ONE * from
	var t := _fresh_tween(c, &"ui_press")
	t.tween_property(c, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A sideways shake (an error, a press that can't work).
static func shake(c: Control, px := 10.0) -> void:
	if instant or not c.is_inside_tree():
		return
	var t := _fresh_tween(c, &"ui_shake")
	var x := c.position.x
	for i in 3:
		t.tween_property(c, "position:x", x + px, 0.04)
		t.tween_property(c, "position:x", x - px, 0.04)
	t.tween_property(c, "position:x", x, 0.03)


# ---- screens ----

## A screen (a full-rect root under its own layer) arrives: a fade and a short rise over ENTER_SEC.
## It is visible and takes input from the first frame.
static func enter(c: Control, rise := ENTER_RISE) -> void:
	if instant or not c.is_inside_tree():
		c.modulate.a = 1.0
		return
	var t := _fresh_tween(c, &"ui_enter").set_parallel(true)
	c.modulate.a = 0.0
	t.tween_property(c, "modulate:a", 1.0, ENTER_SEC).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if rise != 0.0:
		c.position.y = rise
		t.tween_property(c, "position:y", 0.0, ENTER_SEC).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## A part of a screen arrives a moment after the rest: a fade and a pop about its middle, `delay`
## seconds in (the title menu's cards, one after another).
static func arrive(c: Control, delay: float, from := 0.9) -> void:
	if instant or not c.is_inside_tree():
		c.modulate.a = 1.0
		return
	var t := _fresh_tween(c, &"ui_enter")
	c.modulate.a = 0.0
	t.tween_interval(maxf(0.0, delay))
	t.tween_callback(func() -> void:
		c.pivot_offset = c.size / 2.0
		c.scale = Vector2.ONE * from)
	t.tween_property(c, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(c, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static func _fresh_tween(c: Node, key: StringName) -> Tween:
	var old: Variant = c.get_meta(key) if c.has_meta(key) else null
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	var t := c.create_tween()
	c.set_meta(key, t)
	return t


# ---- focus ----

## Registers a control for keyboard and pad use: it takes focus only while keys or a pad are the
## input in use. Returns it.
static func focus_ready(c: Control) -> Control:
	c.add_to_group(GROUP)
	c.focus_mode = Control.FOCUS_ALL if focusable else Control.FOCUS_NONE
	return c


## Keys or a pad came into use (on) or a finger or the mouse did (off).
static func set_focusable(tree: SceneTree, on: bool) -> void:
	if on == focusable:
		return
	focusable = on
	if tree == null:
		return
	var mode := Control.FOCUS_ALL if on else Control.FOCUS_NONE
	for n in tree.get_nodes_in_group(GROUP):
		(n as Control).focus_mode = mode
	if not on:
		tree.root.gui_release_focus()


## Gives c the focus if keys or a pad are in use and it can take it. True if it did.
static func grab(c: Control) -> bool:
	if not focusable or c == null or not c.is_visible_in_tree() or c.focus_mode == Control.FOCUS_NONE:
		return false
	var b := c as BaseButton
	if b != null and b.disabled:
		return false
	c.grab_focus()
	return true
