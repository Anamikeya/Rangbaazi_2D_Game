extends SceneTree
## Stages real grabs and throws (special powers v1) and saves each as a strip of frames, to judge
## how the held fighter sits in the hands, the lift, the carry, the release and the burst. Needs a
## window (not --headless):
##   godot --path client -s ../tools/shot_throws.gd -- <output folder> [<thrower>,<thrower>,...] [<victim>]
## The throwers default to veer and dewashish. For each, one picture per case: thrown to the right,
## thrown to the left (the victim is "you", so the MASH! prompt shows), a grab that misses, and a
## victim who mashes free. A strip is every third frame from the press to 24 frames after the
## release, and each of the six frames round the release.

const CASES: Array[String] = ["right", "left", "miss", "escape"]
const CELL := Vector2i(400, 300)
const VIEW_M := Vector2(10.0, 7.5) # the part of the arena a cell shows, centred on the thrower
const ACROSS := 8
const PRESS_AT := 30
const CARRY_FRAMES := 26 # walked with the victim overhead before the throw
const AFTER := 24
const GIVE_UP := 420

var _out := ""
var _throwers: Array = ["veer", "dewashish"]
var _victim := "shahn"
var _view: ArenaView
var _state: GameState
var _rules: MatchRules
var _n := -1
var _tick := 0
var _carried := 0
var _released := -1
var _ended := -1
var _frames: Array[Image] = []
var _ticks := PackedInt32Array()
var _log := PackedStringArray()


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir()
	if args.size() > 1:
		_throwers = Array(args[1].split(","))
	if args.size() > 2:
		_victim = args[2]
	DirAccess.make_dir_recursive_absolute(_out)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	process_frame.connect(_step)
	_next()


func _thrower() -> String:
	return _throwers[_n / CASES.size()]


func _case() -> String:
	return CASES[_n % CASES.size()]


func _next() -> void:
	_n += 1
	if _view != null:
		_view.queue_free()
		_view = null
	if _n >= _throwers.size() * CASES.size():
		quit(0)
		return
	var cast := PackedStringArray([_thrower(), _victim])
	_rules = MatchRules.new().with_health()
	_rules.stage = StageDefinition.by_id("rooftops", StageDefinition.SIZE_NORMAL)
	_rules.powers = RoomSession.powers_of(cast)
	_state = Simulation.create_initial_state(_rules, 2, 11)
	_state.frame = 100
	_view = ArenaView.new()
	_view.rules = _rules
	_view.state = _state
	_view.show_hitboxes = false
	_view.show_banner = false
	_view.fighter_characters = cast
	_view.names = PackedStringArray([_thrower().capitalize(), _victim.capitalize()])
	if _case() == "left" or _case() == "escape":
		_view.you_index = 1
	root.add_child(_view)
	_tick = 0
	_carried = 0
	_released = -1
	_ended = -1
	_frames.clear()
	_ticks = PackedInt32Array()
	_log = PackedStringArray()
	var a := _state.fighters[0]
	var b := _state.fighters[1]
	var way := -1 if _case() == "left" else 1
	var gap := 3.2 if _case() == "miss" else 1.0
	a.pos_x = Fx.ratio(-50 * way, 100)
	b.pos_x = a.pos_x + Fx.ratio(int(gap * 100.0), 100) * way
	a.facing = way
	b.facing = -way
	b.josh = 30


func _step() -> void:
	if _view == null or _n >= _throwers.size() * CASES.size():
		return
	var a := _state.fighters[0]
	var b := _state.fighters[1]
	# What is on screen now is the last tick's picture.
	if _tick > PRESS_AT:
		_frames.append(_cell())
		_ticks.append(_tick - 1)
	if (_ended >= 0 and _tick - _ended > AFTER) or _tick > GIVE_UP:
		_finish()
		return
	var press := 0
	var victim := 0
	if _tick == PRESS_AT:
		press = Buttons.DROP_WEAPON
	if a.action == Fighter.Action.GRAB and a.grab_phase == Powers.PHASE_CARRY:
		_carried += 1
		press = Buttons.RIGHT if a.facing > 0 else Buttons.LEFT
		if _carried == CARRY_FRAMES and _case() != "escape":
			press |= Buttons.DROP_WEAPON
		if _case() == "escape" and _tick % 4 < 2:
			victim = Buttons.JUMP if _tick % 8 < 4 else Buttons.LIGHT
	var was := [a.grab_phase, a.holding, b.thrown_by, a.action]
	Simulation.advance(_state, _rules, PackedInt32Array([press, victim]))
	_view.queue_redraw()
	if a.grab_phase != was[0] or a.holding != was[1] or b.thrown_by != was[2] or a.action != was[3]:
		_log.append("tick %d: phase %d, holding %d, victim thrown %d, thrower action %d" % [_tick, a.grab_phase, a.holding, b.thrown_by, a.action])
	if _released < 0 and b.thrown_by != 0:
		_released = _tick
	if _ended < 0 and _tick > PRESS_AT:
		if _released >= 0 or (a.action != Fighter.Action.GRAB and a.holding == 0):
			_ended = _tick # thrown, missed (the reach is over) or broken free
	_tick += 1


func _cell() -> Image:
	var a := _state.fighters[0]
	var ppm := _view._ppm
	var mid := _view._screen_point(a.pos_x, a.pos_y) + Vector2(0.0, -VIEW_M.y * 0.42 * ppm)
	var whole := root.get_texture().get_image()
	var k := whole.get_width() / _view.get_viewport_rect().size.x # the window may be scaled
	var size := Vector2i(VIEW_M * ppm * k)
	var at := Vector2i(mid * k) - size / 2
	at = at.clamp(Vector2i.ZERO, (whole.get_size() - size).max(Vector2i.ZERO))
	var img := whole.get_region(Rect2i(at, size.min(whole.get_size())))
	img.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
	return img


func _finish() -> void:
	var picked: Array[Image] = []
	var said := PackedStringArray()
	for k in _frames.size():
		var t := _ticks[k]
		var near := _released >= 0 and t >= _released - 2 and t <= _released + 3
		if near or (t - PRESS_AT) % 3 == 0:
			picked.append(_frames[k])
			said.append(str(t - PRESS_AT))
	var name := "throw_%s_%s" % [_thrower(), _case()]
	if picked.is_empty():
		print("%s: nothing to show" % name)
	else:
		var sheet := Image.create(CELL.x * ACROSS, CELL.y * ceili(picked.size() / float(ACROSS)), false, picked[0].get_format())
		for k in picked.size():
			sheet.blit_rect(picked[k], Rect2i(Vector2i.ZERO, CELL), Vector2i(k % ACROSS, k / ACROSS) * CELL)
		var path := _out.path_join(name + ".png")
		sheet.save_png(path)
		print("saved %s (%d cells of %d wide; frames after the press: %s; released at %s)" % [path, picked.size(), ACROSS, ", ".join(said),
			str(_released - PRESS_AT) if _released >= 0 else "never"])
	for line in _log:
		print("  ", line)
	_next()
