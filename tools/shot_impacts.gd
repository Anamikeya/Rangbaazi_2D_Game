extends SceneTree
## Stages real hits and saves each as a strip of frames, to judge the squash, the swings and the
## bursts (HitReact, ImpactFx). Needs a window (not --headless):
##   godot --path client -s ../tools/shot_impacts.gd -- <output folder> [<weapon id>,<weapon id>,...] [<attacker>] [<victim>]
## A weapon id of 0 is the neutral heavy, -1 the jab, -2 the up heavy, -3 the side heavy. One
## picture per weapon: two frames of the wind-up, then the frames named in SHOWN counted from the
## blow. One that misses is tried again from further off.

const SHOWN := [0, 1, 3, 7, 10, 11, 12, 14, 17, 21, 26, 32]
const DEFAULTS := [61, 48, 2, 38, 49, 54, 4, 79, 81, 78, 74, 46, 5, 0, -1, -2]
const CELL := Vector2i(360, 320)
const GIVE_UP := 200
const GAPS := [1.2, 2.0, 3.4, 5.0, 7.0]

var _out := ""
var _ids: Array = []
var _cast: Array = ["shahn", "shubham"]
var _view: ArenaView
var _state: GameState
var _rules: MatchRules
var _n := -1
var _tick := 0
var _hit := -1
var _last: Array[Image] = []
var _cells: Array[Image] = []
var _hits := 0
var _try := 0 # a weapon that misses is tried again from the next of GAPS


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir()
	for s: String in (args[1].split(",") if args.size() > 1 else PackedStringArray()):
		_ids.append(int(s))
	if _ids.is_empty():
		_ids = DEFAULTS
	if args.size() > 2:
		_cast[0] = args[2]
	if args.size() > 3:
		_cast[1] = args[3]
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	process_frame.connect(_step)
	_next()


func _next() -> void:
	_n += 1
	if _view != null:
		_view.queue_free()
	if _n >= _ids.size():
		quit(0)
		return
	_rules = MatchRules.new().with_health()
	_rules.weapons = true # without it nothing flies
	_rules.stage = StageDefinition.by_id("rooftops", StageDefinition.SIZE_NORMAL)
	_state = Simulation.create_initial_state(_rules, 2, 11)
	_state.frame = 100
	_view = ArenaView.new()
	_view.rules = _rules
	_view.state = _state
	_view.show_hitboxes = false
	_view.show_banner = false
	_view.fighter_characters = PackedStringArray(_cast)
	root.add_child(_view)
	_tick = 0
	_hit = -1
	_last.clear()
	_cells.clear()
	var id: int = _ids[_n]
	var a := _state.fighters[0]
	var b := _state.fighters[1]
	a.weapon = maxi(0, id)
	a.weapon_supply = 20
	var use: int = WeaponTable.ROWS[maxi(0, id)][WeaponTable.C_USE]
	var first := 0 if id <= 0 or use == WeaponTable.USE_SWING else 1
	var gap: float = GAPS[mini(first + _try, GAPS.size() - 1)]
	a.pos_x = Fx.ratio(-int(gap * 50.0), 100)
	b.pos_x = Fx.ratio(int(gap * 50.0), 100)
	for f: Fighter in [a, b]:
		f.action = Fighter.Action.IDLE
		f.armor_frames = 0
	a.facing = 1
	b.facing = -1
	_hits = b.hit_count


func _step() -> void:
	if _n >= _ids.size():
		return
	# What is on screen now is the last tick's picture.
	if _tick > 1:
		var shot := _cell()
		if _hit < 0:
			_last.append(shot)
			if _last.size() > 12:
				_last.pop_front()
		elif (_tick - _hit) in SHOWN:
			_cells.append(shot)
		if _hit >= 0 and _tick - _hit > SHOWN[-1]:
			_finish()
			return
	if _tick > GIVE_UP:
		_try += 1
		if _try < GAPS.size():
			_n -= 1
		else:
			print("weapon %d never hit" % _ids[_n])
			_try = 0
		_next()
		return
	var id: int = _ids[_n]
	var press := 0
	if _tick > 40 and _hit < 0 and _state.fighters[0].action == Fighter.Action.IDLE and _tick % 2 == 0:
		press = Buttons.LIGHT if id > 0 or id == -1 else Buttons.HEAVY
		if id == -2:
			press |= Buttons.UP
		if id == -3:
			press |= Buttons.RIGHT
	Simulation.advance(_state, _rules, PackedInt32Array([press, 0]))
	_view.queue_redraw()
	_tick += 1
	if _hit < 0 and _state.fighters[1].hit_count != _hits:
		_hit = _tick
		print("weapon %d hit at tick %d" % [_ids[_n], _tick])


func _cell() -> Image:
	var b := _state.fighters[1]
	var a := _state.fighters[0]
	var mid := _view._screen_point((a.pos_x + b.pos_x) / 2, b.pos_y + Fx.ONE) if _hit < 0 else _view._screen_point(b.pos_x - Fx.ratio(3, 5), b.pos_y + Fx.ONE)
	var size := Vector2i(Vector2(CELL) * _view._ppm / 100.0 * 1.15)
	var whole := root.get_texture().get_image()
	var k := whole.get_width() / _view.get_viewport_rect().size.x # the window may be scaled
	size = Vector2i(Vector2(size) * k)
	var at := Vector2i(mid * k) - size / 2
	at = at.clamp(Vector2i.ZERO, whole.get_size() - size)
	var img := whole.get_region(Rect2i(at, size))
	img.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
	return img


func _finish() -> void:
	var all: Array[Image] = []
	if _last.size() >= 5:
		all.append(_last[-5])
		all.append(_last[-2])
	all.append_array(_cells)
	var across := 7
	var sheet := Image.create(CELL.x * across, CELL.y * ceili(all.size() / float(across)), false, all[0].get_format())
	for k in all.size():
		sheet.blit_rect(all[k], Rect2i(Vector2i.ZERO, CELL), Vector2i(k % across, k / across) * CELL)
	var id: int = _ids[_n]
	var label: String = (WeaponInfo.name(id).to_lower().replace(" ", "_") if id > 0 else ["neutral_heavy", "jab", "up_heavy", "side_heavy"][-id])
	var path := _out.path_join("impact_%s.png" % label)
	sheet.save_png(path)
	print("saved ", path)
	_try = 0
	_next()
