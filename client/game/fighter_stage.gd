class_name FighterStage
extends Control
## A fighter standing large on a screen: the title menu's hero, the winner beside the result. It
## fills its height (ArtPreview draws its fighter much smaller than its box), breathes a little so
## it is never a still picture, plays its pose and now and then another move, and pops when the
## fighter changes or pop() is called. Drawn with a FighterPainter, which is only read from. With
## `tappable` on, a tap emits `pressed` and the fighter dips like a button.

signal pressed

## The fighter's height in the pack's art pixels that the box's height is fitted to (a standing
## round fighter is about 150 tall; raised arms need the rest).
const ART_HEIGHT := 178.0
## The widest a pose gets, in the same pixels.
const ART_WIDTH := 215.0
## The feet stand this far down the box.
const FEET := 0.93
## A breath: this much taller and narrower, every BREATH_SEC.
const BREATH := 0.014
const BREATH_SEC := 2.6
const POP_SEC := 0.3
## Every so often the fighter plays one of these instead of its pose, once.
const EXTRA_CLIPS := ["taunt", "victory_a", "idle_fidget_a"]
const EXTRA_EVERY_SEC := 7.0

var fighter_id := "":
	set(value):
		if value != fighter_id:
			fighter_id = value
			_painter = null
			if is_inside_tree():
				pop()
## The move it stands in ("select_pose", "victory_a", "defeat", "idle").
var clip := "select_pose"
## Plays EXTRA_CLIPS now and then (the menu's hero); off, only `clip`.
var lively := true
## Moves to play one after another, round and round, in place of `clip` (a winner celebrating:
## victory_a, victory_b, taunt). Ones the fighter doesn't have are skipped.
var cycle := PackedStringArray()
## A disc under the feet in this colour (clear for none).
var disc := Color(UiTheme.ACCENT, 0.4)
var tappable := false:
	set(value):
		tappable = value
		mouse_filter = Control.MOUSE_FILTER_STOP if value else Control.MOUSE_FILTER_IGNORE
## Drawn mirrored (facing left).
var facing := 1
## Dimmed and a little grey (a loser).
var dim := false

var _painter: FighterPainter
var _frame := 0
var _pop_msec := -100000
var _down := false
var _extra := ""
var _extra_from := 0
var _next_extra_msec := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if tappable else Control.MOUSE_FILTER_IGNORE
	_next_extra_msec = Time.get_ticks_msec() + int(EXTRA_EVERY_SEC * 1000.0)


## A scale punch: up from small, a little past its size, and back.
func pop() -> void:
	_pop_msec = Time.get_ticks_msec()
	_frame = 0
	_extra = ""


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or fighter_id == "":
		return
	_frame += 1
	if lively and _extra == "" and Time.get_ticks_msec() >= _next_extra_msec:
		_next_extra_msec = Time.get_ticks_msec() + int(EXTRA_EVERY_SEC * 1000.0)
		var pick: String = EXTRA_CLIPS[(_frame / 7) % EXTRA_CLIPS.size()]
		if _painter != null and not ArtLibrary.clip(_painter.character_id, pick).is_empty():
			_extra = pick
			_extra_from = _frame
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if not tappable or b == null or b.button_index != MOUSE_BUTTON_LEFT:
		return
	if b.pressed:
		_down = true
	elif _down:
		_down = false
		pop()
		UiFx.ui_sound("pop")
		pressed.emit()
	accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_down = false


## The size factor of the pop `age` seconds after it began: 0.6 up past 1 and back to 1.
static func pop_scale(age: float) -> float:
	if age < 0.0 or age >= POP_SEC:
		return 1.0
	var t := age / POP_SEC
	return 1.0 + 0.16 * sin(PI * t) * (1.0 - t) - 0.4 * pow(1.0 - t, 4.0)


func _draw() -> void:
	if fighter_id == "":
		return
	if _painter == null:
		_painter = FighterPainter.new(fighter_id)
	var feet := Vector2(size.x / 2.0, size.y * FEET)
	# Fitted to the box's height, and to its width too (a victory pose throws the arms wide).
	var px := minf(size.y * FEET / ART_HEIGHT, size.x / ART_WIDTH)
	if disc.a > 0.0:
		draw_set_transform(feet, 0.0, Vector2(1.0, 0.28))
		draw_circle(Vector2.ZERO, minf(size.x * 0.42, 150.0 * px), disc)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	if not _painter.is_ready():
		return
	var breath := sin(Time.get_ticks_msec() / 1000.0 * TAU / BREATH_SEC) * BREATH
	var k := pop_scale((Time.get_ticks_msec() - _pop_msec) / 1000.0) * (0.95 if _down else 1.0)
	var stretch := Vector2(1.0 - breath, 1.0 + breath) * k
	var move := clip
	var frame := _frame
	if not cycle.is_empty():
		# Walk the moves by their lengths, looping the lot.
		var total := 0
		for name in cycle:
			total += int(ArtLibrary.clip(_painter.character_id, name).get("d", 0))
		if total > 0:
			var at := _frame % total
			for name in cycle:
				var d := int(ArtLibrary.clip(_painter.character_id, name).get("d", 0))
				if at < d:
					move = name
					frame = at
					break
				at -= d
	elif _extra != "":
		var extra := ArtLibrary.clip(_painter.character_id, _extra)
		if extra.is_empty() or _frame - _extra_from >= int(extra.get("d", 1)):
			_extra = ""
		else:
			move = _extra
			frame = _frame - _extra_from
	_painter.draw(self, feet, px, facing, move, frame, 1.0, Color(0.72, 0.72, 0.78) if dim else Color.WHITE, stretch)
