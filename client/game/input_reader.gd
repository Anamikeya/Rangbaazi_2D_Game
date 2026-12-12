class_name InputReader
## Turns keys and gamepads into the sim's Buttons (port of Controls/InputBindings.cs). The key
## actions are registered in code instead of project.godot, so every binding lives here and
## remapping can be added in one place later.
##
##   P1 keyboard: A / D move, W up, S down, Space jump, J light, K heavy, L dodge, U throw weapon,
##     I combo (light and heavy together: the fist flurry)
##   P2 keyboard: arrows move and aim, Numpad 0 jump, 1 light, 2 heavy, 3 dodge, 4 throw weapon,
##     5 combo
##   Gamepads: left stick or d-pad, A jump, X light, Y heavy, RB dodge, LB throw weapon, B combo. P1 has the first
##     connected pad and P2 the second; with one person on this device (online, or practice
##     against the CPU) P1 has every pad, so a pad still works when the OS lists a non-pad
##     device first (some Android phones report their fingerprint sensor as a joypad).
##   One person at this device (online, rooms, practice against the CPU): the arrows move and aim
##     as well, W and the Up arrow also jump, and Z / X / C / V are Kick / Heavy / Dodge / Throw
##     beside the arrows (read(.., .., true): the `solo` keys), so someone who reaches for the
##     arrow keys on a laptop can play. Two people at one keyboard keep their own keys.
##   Menu and practice keys: F2 P2 CPU / human, F3 CPU level, F4 Guts on / off,
##     F5 or R restart (rematch online), Esc back to the menu. Pad: Start pauses (the match menu),
##     Back goes back.
##   Quick taps: note(event) remembers every fighter key or pad button pressed since the last
##     take_tapped(), so a tap shorter than a sim tick still reaches the sim (see InputFilter).
##
## Reading only: nothing here touches GameState. The touch controls (TouchControls) are read
## separately and OR'ed into P1's buttons by the scene.

const PLAYERS := 2

const RESTART := &"rb_restart"
const TOGGLE_CPU := &"rb_toggle_cpu"
const CPU_LEVEL := &"rb_cpu_level"
const TOGGLE_GUTS := &"rb_toggle_guts"
const BACK := &"rb_back"
## A pad's Start: opens and closes the match menu (it used to restart at once).
const PAUSE := &"rb_pause"

## Sim buttons and their action-name suffixes. KEYS and PAD_BUTTONS use the same order.
const BUTTONS := [
	Buttons.LEFT, Buttons.RIGHT, Buttons.UP, Buttons.DOWN,
	Buttons.JUMP, Buttons.LIGHT, Buttons.HEAVY, Buttons.DODGE, Buttons.DROP_WEAPON,
	Buttons.LIGHT | Buttons.HEAVY, # one key for both on the same frame, which fingers rarely manage
]
const SUFFIXES := ["left", "right", "up", "down", "jump", "light", "heavy", "dodge", "throw", "combo"]

## Default physical keys (layout-independent) for P1 and P2, in BUTTONS order.
const KEYS := [
	[KEY_A, KEY_D, KEY_W, KEY_S, KEY_SPACE, KEY_J, KEY_K, KEY_L, KEY_U, KEY_I],
	[KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_KP_0, KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5],
]

## Pad buttons in BUTTONS order (the d-pad for the four directions).
const PAD_BUTTONS := [
	JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN,
	JOY_BUTTON_A, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_B,
]

## One person at the keyboard: more keys for the same fighter, in BUTTONS order (0: none). The
## arrows move and aim; Z / X / C / V sit under the left hand of someone steering with them.
const SOLO_KEYS := [KEY_NONE, KEY_NONE, KEY_NONE, KEY_NONE, KEY_NONE, KEY_Z, KEY_X, KEY_C, KEY_V, KEY_NONE]
## One person at the keyboard: these keys jump as well as aim up.
const SOLO_JUMP_KEYS := [KEY_W, KEY_UP]
const SOLO_JUMP := &"solo_up_jump"

## Stick past this counts as held (same dead zone as the C# bindings).
const DEAD_ZONE := 0.4

## _actions[player][i] is the key action for BUTTONS[i]; filled by register().
static var _actions: Array = []
## The solo keys' actions, in BUTTONS order (&"" where there is none).
static var _solo: Array[StringName] = []
## Buttons pressed since the last take_tapped(): by each player's keys, by the solo keys, and by
## each pad (device -> buttons).
static var _tapped_keys := PackedInt32Array([0, 0])
static var _tapped_solo := 0
static var _tapped_pads: Dictionary[int, int] = {}


## Adds the actions and their default keys to the InputMap. Safe to call more than once.
static func register() -> void:
	if not _actions.is_empty():
		return
	for p in PLAYERS:
		var names: Array[StringName] = []
		for i in BUTTONS.size():
			var action := StringName("p%d_%s" % [p + 1, SUFFIXES[i]])
			names.append(action)
			if not InputMap.has_action(action):
				InputMap.add_action(action)
			InputMap.action_add_event(action, _key_event(KEYS[p][i]))
		_actions.append(names)

	for i in BUTTONS.size():
		var solo := StringName("solo_%s" % SUFFIXES[i]) if SOLO_KEYS[i] != KEY_NONE else &""
		_solo.append(solo)
		if solo != &"":
			_add_global(solo, [SOLO_KEYS[i]])
	_add_global(SOLO_JUMP, SOLO_JUMP_KEYS)

	_add_global(RESTART, [KEY_F5, KEY_R])
	_add_global(PAUSE, [], JOY_BUTTON_START)
	_add_global(TOGGLE_CPU, [KEY_F2])
	_add_global(CPU_LEVEL, [KEY_F3])
	_add_global(TOGGLE_GUTS, [KEY_F4])
	_add_global(BACK, [KEY_ESCAPE], JOY_BUTTON_BACK)


## This player's held keys and pad buttons as Buttons flags (unknown bits masked off).
## every_pad: P1 reads every connected pad (only one person plays on this device).
## solo: P1 also reads player 2's keys (the arrows, the numpad) and the solo keys.
static func read(player: int, every_pad := false, solo := false) -> int:
	if player < 0 or player >= PLAYERS:
		return Buttons.NONE
	register()
	var b := _held_keys(player)
	if solo and player == 0:
		b |= _held_keys(1)
		for i in BUTTONS.size():
			if _solo[i] != &"" and Input.is_action_pressed(_solo[i]):
				b |= BUTTONS[i]
		if Input.is_action_pressed(SOLO_JUMP):
			b |= Buttons.JUMP
	var pads := Input.get_connected_joypads()
	pads.sort()
	if every_pad and player == 0:
		for device: int in pads:
			b |= _read_pad(device)
	elif player < pads.size():
		b |= _read_pad(pads[player])
	return b & Buttons.KNOWN


static func _held_keys(player: int) -> int:
	var names: Array[StringName] = _actions[player]
	var b := Buttons.NONE
	for i in BUTTONS.size():
		if Input.is_action_pressed(names[i]):
			b |= BUTTONS[i]
	return b


## Remembers a fighter key or pad button going down (call for every input event), so a press let go
## again before the next sim tick is not lost: take_tapped() hands it over.
static func note(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey:
		register()
		for p in PLAYERS:
			var names: Array[StringName] = _actions[p]
			for i in BUTTONS.size():
				if event.is_action(names[i]):
					_tapped_keys[p] |= BUTTONS[i]
		for i in BUTTONS.size():
			if _solo[i] != &"" and event.is_action(_solo[i]):
				_tapped_solo |= BUTTONS[i]
		if event.is_action(SOLO_JUMP):
			_tapped_solo |= Buttons.JUMP
	elif event is InputEventJoypadButton:
		var pad := event as InputEventJoypadButton
		var i := PAD_BUTTONS.find(pad.button_index)
		if i >= 0:
			_tapped_pads[pad.device] = int(_tapped_pads.get(pad.device, 0)) | (BUTTONS[i] as int)


## The buttons this player pressed since the last call (still down or not), with the same players,
## pads and solo keys as read(); then forgets them.
static func take_tapped(player: int, every_pad := false, solo := false) -> int:
	if player < 0 or player >= PLAYERS:
		return Buttons.NONE
	var b := _tapped_keys[player]
	_tapped_keys[player] = 0
	if player == 0:
		if solo:
			b |= _tapped_keys[1] | _tapped_solo
			_tapped_keys[1] = 0
		_tapped_solo = 0 # two people playing: the solo keys' taps are nobody's, and must not pile up
	if not _tapped_pads.is_empty():
		var pads := Input.get_connected_joypads()
		pads.sort()
		for device: int in _tapped_pads.keys():
			var at := pads.find(device)
			if (every_pad and player == 0) or at == player:
				b |= _tapped_pads[device]
				_tapped_pads.erase(device)
			elif at < 0 or at >= PLAYERS:
				_tapped_pads.erase(device) # nobody's pad
	return b & Buttons.KNOWN


## Forgets every remembered press (a new match, the window losing focus).
static func clear_tapped() -> void:
	_tapped_keys[0] = 0
	_tapped_keys[1] = 0
	_tapped_solo = 0
	_tapped_pads.clear()


## Lets go of every fighter key, e.g. when the window loses focus while a key is held and its
## release would never arrive. The next real press presses it again.
static func release_all() -> void:
	for names: Array[StringName] in _actions:
		for action in names:
			Input.action_release(action)
	for action in _solo:
		if action != &"":
			Input.action_release(action)
	if InputMap.has_action(SOLO_JUMP):
		Input.action_release(SOLO_JUMP)
	clear_tapped()


## The default physical key for BUTTONS[index] of a player (the scene smoke test presses these).
static func key_for(player: int, index: int) -> Key:
	return KEYS[player][index]


## One pad's buttons: left stick or d-pad, A / X / Y / RB.
static func _read_pad(device: int) -> int:
	var b := Buttons.NONE
	for i in BUTTONS.size():
		if Input.is_joy_button_pressed(device, PAD_BUTTONS[i]):
			b |= BUTTONS[i]
	var x := Input.get_joy_axis(device, JOY_AXIS_LEFT_X)
	var y := Input.get_joy_axis(device, JOY_AXIS_LEFT_Y) # down is positive on pads
	if x < -DEAD_ZONE:
		b |= Buttons.LEFT
	elif x > DEAD_ZONE:
		b |= Buttons.RIGHT
	if y < -DEAD_ZONE:
		b |= Buttons.UP
	elif y > DEAD_ZONE:
		b |= Buttons.DOWN
	return b


## A binding for a physical key from any keyboard (device -1 matches every device).
static func _key_event(key: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.device = -1
	e.physical_keycode = key
	return e


## A menu / debug action on these keys and, optionally, a button on any pad.
static func _add_global(action: StringName, keys: Array, pad_button: int = -1) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k: Key in keys:
		InputMap.action_add_event(action, _key_event(k))
	if pad_button >= 0:
		var b := InputEventJoypadButton.new()
		b.device = -1 # all devices
		b.button_index = pad_button as JoyButton
		InputMap.action_add_event(action, b)
