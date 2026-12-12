class_name SettingsScreen
extends Control
## Settings: the two volume sliders, then one row per option with every choice in view (ChoiceRow):
## the camera, the frame rate, screen shake, flashes, vibration (phones), the touch buttons' size and
## opacity with a live sample button beside them, and in debug builds only, the hitboxes and the
## debug line (rooms v1, fix 20; audit ui-ux-13, input-touch-12: plain labels, shake and flashes
## apart, a sound sample when the Effects slider is let go). A tap picks and saves at once
## (GameSettings); nothing cycles and nothing opens. Android's back and Esc close it through the
## scene's one back chain (main.gd _close_top_overlay, which calls close()).

signal closed
## The Effects slider was let go: main.gd plays a sample at the new volume.
signal effects_sample

var _camera: ChoiceRow
var _fps: ChoiceRow
var _effects: ChoiceRow
var _flashes: ChoiceRow
var _haptics: ChoiceRow
var _first: Control
var _done: Button
var _sample: TouchSample
var _margin: MarginContainer
var _touch_size: ChoiceRow
var _touch_alpha: ChoiceRow
var _hitboxes: ChoiceRow
var _debug: ChoiceRow

const ON_OFF := ["On", "Off"]
const ROW_HEIGHT := 76.0
const LABEL_WIDTH := 380.0


## Whether the Vibration row shows: only where there is something to vibrate.
static func haptics_row() -> bool:
	return TouchControls.handheld() or TouchControls.forced()


## Whether the developer rows (hitboxes, debug info) show: in debug builds only, never to players.
static func developer_rows() -> bool:
	return OS.is_debug_build()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.build()
	var backdrop := ColorRect.new()
	# Opaque: Settings also opens over a running match, which must not ghost through.
	backdrop.color = Color(UiTheme.BACKDROP, UiTheme.BACKDROP_SOLID)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_margin)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.custom_minimum_size = Vector2(1320, 0)
	center.add_child(column)

	# The pickers' heading style (CHOOSE THE ARENA), the same on every screen.
	column.add_child(UiTheme.heading("SETTINGS"))

	_first = _volume_slider(column, "Music volume", func() -> float: return GameSettings.music_volume,
		func(v: float) -> void: GameSettings.music_volume = v)
	var effects_slider := _volume_slider(column, "Effects volume", func() -> float: return GameSettings.effects_volume,
		func(v: float) -> void: GameSettings.effects_volume = v)
	# Let go of the Effects slider and a hit plays at the new volume (the music is its own sample).
	effects_slider.drag_ended.connect(func(_changed: bool) -> void: effects_sample.emit())

	_camera = _row(column, "Camera", ["Follow me", "Whole arena"], func(i: int) -> void:
		GameSettings.follow_camera = i == 0)
	_camera.tooltip_text = "Rooms and battle royale always show the whole arena"
	_fps = _row(column, "Frame rate", ["60", "30 (saves battery)"], func(i: int) -> void:
		GameSettings.max_fps = GameSettings.FPS_CHOICES[i])
	_effects = _row(column, "Screen shake", ON_OFF, func(i: int) -> void: GameSettings.effects = i == 0)
	_flashes = _row(column, "Flashes", ON_OFF, func(i: int) -> void: GameSettings.flashes = i == 0)
	if haptics_row():
		_haptics = _row(column, "Vibration", ON_OFF, func(i: int) -> void:
			GameSettings.haptics = i == 0
			UiFx.haptic("heavy")) # feel it as you turn it on
	# The two touch rows share a live sample button on their right: its size and how solid it is.
	var touch_rows := HBoxContainer.new()
	touch_rows.add_theme_constant_override("separation", 20)
	column.add_child(touch_rows)
	var touch_column := VBoxContainer.new()
	touch_column.add_theme_constant_override("separation", 8)
	touch_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	touch_rows.add_child(touch_column)
	_touch_size = _row(touch_column, "Touch button size", ["Small", "Medium", "Large"], func(i: int) -> void:
		GameSettings.touch_scale = GameSettings.TOUCH_SCALES[i]
		_sample.queue_redraw())
	_touch_alpha = _row(touch_column, "Touch button opacity", ["Low", "Medium", "High"], func(i: int) -> void:
		GameSettings.touch_alpha = GameSettings.TOUCH_ALPHAS[i]
		_sample.queue_redraw())
	_sample = TouchSample.new()
	touch_rows.add_child(_sample)
	if developer_rows():
		_hitboxes = _row(column, "Show hitboxes", ON_OFF, func(i: int) -> void: GameSettings.show_hitboxes = i == 0)
		_debug = _row(column, "Debug info", ON_OFF, func(i: int) -> void: GameSettings.show_debug = i == 0)

	var back := Button.new()
	back.text = "Done"
	UiFx.focus_ready(back)
	_done = back
	back.custom_minimum_size = Vector2(0, 96)
	back.add_theme_font_size_override("font_size", 44)
	UiTheme.make_primary(back)
	back.pressed.connect(close)
	column.add_child(back)
	_refresh()


func open() -> void:
	_refresh()
	UiTheme.apply_safe_margins(_margin, 40.0, 10.0, 10.0)
	show()
	UiFx.enter(self)


## Keys and pads start on the first slider.
func focus_default() -> void:
	UiFx.grab(_first)


## Hides the screen (Done, Android's back, Esc).
func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


## The rows shown, for tests: [title, ...].
func row_titles() -> PackedStringArray:
	var out := PackedStringArray()
	for row in [_camera, _fps, _effects, _flashes, _haptics, _touch_size, _touch_alpha, _hitboxes, _debug]:
		if row != null:
			out.append(((row as ChoiceRow).get_child(0) as Label).text)
	return out


## One option: its name, and a chip for each choice. Picking saves and applies at once.
func _row(parent: Control, title: String, options: Array, change: Callable) -> ChoiceRow:
	var row := ChoiceRow.make(title, options, 0, func(i: int) -> void:
		change.call(i)
		GameSettings.save()
		GameSettings.apply(), LABEL_WIDTH, ROW_HEIGHT if not developer_rows() else ROW_HEIGHT - 10.0) # two more rows to fit
	parent.add_child(row)
	return row


## A labelled volume slider, 0 to 100%; it saves and takes effect as it moves.
func _volume_slider(parent: Control, title: String, getter: Callable, setter: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	var label := Label.new()
	label.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	label.add_theme_font_size_override("font_size", 36)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 5
	slider.value = roundf(float(getter.call()) * 100.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(0, 84)
	UiFx.focus_ready(slider)
	label.text = "%s  %d%%" % [title, int(slider.value)]
	slider.value_changed.connect(func(v: float) -> void:
		setter.call(v / 100.0)
		label.text = "%s  %d%%" % [title, int(v)]
		GameSettings.apply_audio()
		GameSettings.save())
	row.add_child(slider)
	return slider


func _refresh() -> void:
	if _fps == null:
		return
	_camera.select(0 if GameSettings.follow_camera else 1)
	_fps.select(maxi(0, GameSettings.FPS_CHOICES.find(GameSettings.max_fps)))
	_effects.select(0 if GameSettings.effects else 1)
	_flashes.select(0 if GameSettings.flashes else 1)
	if _haptics != null:
		_haptics.select(0 if GameSettings.haptics else 1)
	_touch_size.select(_index_of(GameSettings.touch_scale, GameSettings.TOUCH_SCALES))
	_touch_alpha.select(_index_of(GameSettings.touch_alpha, GameSettings.TOUCH_ALPHAS))
	if _hitboxes != null:
		_hitboxes.select(0 if GameSettings.show_hitboxes else 1)
		_debug.select(0 if GameSettings.show_debug else 1)


static func _index_of(value: float, choices: Array) -> int:
	for i in choices.size():
		if is_equal_approx(float(choices[i]), value):
			return i
	return 1


## A sample touch button beside the two touch rows: drawn at Settings' size and opacity as the chips
## are tapped, the way TouchControls draws its own (a dark fill, a white ring, an outlined label).
class TouchSample extends Control:
	func _init() -> void:
		# Room for the Large button (Dodge's radius at the largest size) and its ring.
		var most := 74.0 * float(GameSettings.TOUCH_SCALES[GameSettings.TOUCH_SCALES.size() - 1]) * 2.0 + 12.0
		custom_minimum_size = Vector2(most, most)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var c := size / 2.0
		var r := 74.0 * GameSettings.touch_scale
		# A patch of sky behind it, so the opacity shows against something.
		draw_style_box(_sky(), Rect2(Vector2.ZERO, size))
		draw_circle(c, r, TouchControls._faded(TouchControls.FILL))
		draw_circle(c, r, TouchControls._faded(TouchControls.RING), false, 4.0, true)
		var font_size := maxi(30, int(r * 0.34))
		var w := font.get_string_size("Dodge", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var at := c + Vector2(-w / 2.0, font_size * 0.35)
		draw_string_outline(font, at, "Dodge", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, TouchControls.OUTLINE_SIZE, TouchControls.LABEL_OUTLINE)
		draw_string(font, at, "Dodge", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, TouchControls.LABEL)

	static func _sky() -> StyleBoxFlat:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("6fa8d6")
		box.set_corner_radius_all(UiTheme.RADIUS)
		return box
