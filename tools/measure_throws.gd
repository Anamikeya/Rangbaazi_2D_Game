extends SceneTree
## Where a strongman's throw sends its victim (special powers v1, section 1.6): both throws, in the
## real sim, on three levels (Rookie Rooftops, Iron Terrace and the big Rookie Rooftops), thrown
## outward from the floor by a thrower standing in the middle and 0 to 12 m inside the floor's end,
## at 0, 30, 60 and 90 damage, with three victims:
##   limp    presses nothing;
##   steers  holds back towards the stage once out of hitstun and air-jumps when falling;
##   cpu     the Hard SparringBot (its recovery: steer, air jump, up heavy, air dodge).
## Rules are a match's (health 100, no weapons, no hazards, Guts off so a 90-damage victim has no
## armor). A victim is "out" when they fall (the blast zone, or 0 health in the hands), "safe" once
## they stand on something for 20 frames.
##
##   godot --headless --path client -s ../tools/measure_throws.gd [-- <arena id> ...]
##
## Prints, per level, throw and victim: for each damage, the furthest the thrower can stand from
## the floor's end and still ring the victim out (every nearer spot rings out too; "-" none, "all"
## every spot tried), the same as the release point's distance from the end, and what a throw from
## the middle does (out, or how far from the thrower they land); then the least damage that rings
## out from the middle. The table in the spec is this output.

const DAMAGES: Array[int] = [0, 30, 60, 90]
const MODES: Array[String] = ["limp", "steers", "cpu"]
const STEP_CM := 25
const MAX_CM := 1200
const LIMIT := 420


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var levels: Array = [["rooftops", StageDefinition.SIZE_NORMAL], ["veer", StageDefinition.SIZE_NORMAL], ["rooftops", StageDefinition.SIZE_BIG]]
	if not args.is_empty():
		levels = []
		for id in args:
			levels.append([id, StageDefinition.SIZE_NORMAL])
			levels.append([id, StageDefinition.SIZE_BIG])
	var started := Time.get_ticks_msec()
	for power: int in [Powers.PRESS, Powers.HAMMER]:
		print("%s: damage %d, base %s, growth %s, angle (%s, %s), hitstun %d + damage / %d, released %s m ahead and %s m up" % [
			_power_name(power), Powers.THROW_DAMAGE[power], _m(Powers.THROW_BASE[power], 3), _m(Powers.THROW_GROWTH[power], 4),
			_m(Powers.THROW_X[power], 4), _m(Powers.THROW_Y[power], 4), Powers.THROW_STUN[power], Powers.THROW_STUN_DIV[power],
			_m(Powers.RELEASE_AHEAD[power], 2), _m(Powers.RELEASE_UP[power], 2)])
	for level: Array in levels:
		var stage := StageDefinition.by_id(level[0], level[1])
		if stage == null:
			printerr("no arena %s" % level[0])
			continue
		var floor_rect: FxRect = stage.platforms[0]
		print("\n== %s%s: floor %s m wide, blast line %s m past its end ==" % [stage.id, " (big)" if level[1] == StageDefinition.SIZE_BIG else "",
			_m(floor_rect.max_x - floor_rect.min_x, 1), _m(stage.blast_zone.max_x - floor_rect.max_x, 2)])
		print("throw      victim  | out when the thrower is within (release point within) of the end, by damage 0 / 30 / 60 / 90 | from the middle at 0 / 30 / 60 / 90 | out from the middle from")
		for power: int in [Powers.PRESS, Powers.HAMMER]:
			for mode in MODES.size():
				var within := PackedStringArray()
				var middle := PackedStringArray()
				for damage in DAMAGES:
					within.append(_reach(stage, power, mode, damage))
					middle.append(_middle(stage, power, mode, damage))
				var least := "never"
				for damage in 100:
					if _throw(stage, power, mode, damage, (floor_rect.min_x + floor_rect.max_x) / 2) < 0:
						least = str(damage)
						break
				print("%-10s %-7s | %s | %s | %s" % [_power_name(power), MODES[mode], " / ".join(within), " / ".join(middle), least])
	print("\n%d ms" % (Time.get_ticks_msec() - started))
	quit(0)


func _power_name(power: int) -> String:
	return "Veer" if power == Powers.PRESS else "Dewashish"


func _m(fix: int, places: int) -> String:
	return String.num(Fx.to_float(fix), places)


## The furthest the thrower can stand from the floor's right end and still ring the victim out,
## every nearer spot tried ringing out too, with the release point's distance from the end.
func _reach(stage: StageDefinition, power: int, mode: int, damage: int) -> String:
	var floor_rect: FxRect = stage.platforms[0]
	var last := -1
	for cm in range(0, MAX_CM + 1, STEP_CM):
		if _throw(stage, power, mode, damage, floor_rect.max_x - Fx.ratio(cm, 100)) >= 0:
			break
		last = cm
	if last < 0:
		return "-"
	if last >= MAX_CM:
		return "all"
	var release := maxi(0, last * Fx.ONE / 100 - Powers.RELEASE_AHEAD[power])
	return "%s m (%s m)" % [String.num(last / 100.0, 2), _m(release, 2)]


func _middle(stage: StageDefinition, power: int, mode: int, damage: int) -> String:
	var floor_rect: FxRect = stage.platforms[0]
	var landed := _throw(stage, power, mode, damage, (floor_rect.min_x + floor_rect.max_x) / 2)
	return "out" if landed < 0 else "%s m" % _m(landed, 1)


## One throw to the right by a thrower standing at x on the floor. Returns -1 if the victim is
## knocked out, else how far from the thrower they come to stand (Fix, never below 0).
func _throw(stage: StageDefinition, power: int, mode: int, damage: int, x: int) -> int:
	var rules := MatchRules.new().with_health()
	rules.stage = stage
	rules.guts = false
	rules.time_limit_frames = 100000
	rules.powers = PackedInt32Array([power, Powers.NONE])
	var state := Simulation.create_initial_state(rules, 2, 1)
	var floor_y: int = stage.platforms[0].max_y
	var f := state.fighters[0]
	var v := state.fighters[1]
	f.pos_x = x
	f.pos_y = floor_y
	f.grounded = true
	f.facing = 1
	v.pos_x = x + Fx.ONE
	v.pos_y = floor_y
	v.grounded = true
	v.josh = damage
	var inputs := PackedInt32Array([Buttons.DROP_WEAPON, 0])
	Simulation.advance(state, rules, inputs)
	# The lift, then a throw to the right on the first carry frame.
	for i in 60:
		inputs[0] = Buttons.DROP_WEAPON | Buttons.RIGHT if f.grab_phase == Powers.PHASE_CARRY else 0
		Simulation.advance(state, rules, inputs)
		if f.grab_phase == Powers.PHASE_THROW:
			break
	inputs[0] = 0
	for i in Powers.RELEASE_FRAME:
		Simulation.advance(state, rules, inputs)
	if v.falls > 0:
		return -1 # the throw's damage took their last health
	assert(v.thrown_by == 1, "the throw did not come out")
	var standing := 0
	var jump_held := false
	for i in LIMIT:
		inputs[1] = 0
		if mode == 1 and v.action == Fighter.Action.IDLE and not v.grounded:
			# Back towards the middle of the floor, and the air jump as soon as they are falling.
			inputs[1] = Buttons.LEFT if v.pos_x > 0 else Buttons.RIGHT
			if v.vel_y < 0 and v.air_jumps_left > 0 and not jump_held:
				inputs[1] |= Buttons.JUMP
		elif mode == 2:
			inputs[1] = SparringBot.think(state, rules, 1, SparringBot.Level.HARD)
		jump_held = (inputs[1] & Buttons.JUMP) != 0
		Simulation.advance(state, rules, inputs)
		if v.falls > 0:
			return -1
		standing = standing + 1 if v.grounded and v.action != Fighter.Action.HITSTUN else 0
		if standing >= 20 or (mode == 2 and v.grounded and v.action != Fighter.Action.HITSTUN):
			return maxi(0, v.pos_x - x)
	return maxi(0, v.pos_x - x)
