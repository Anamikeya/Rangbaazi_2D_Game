extends TestCase
## Owner pass v2, batch 1, in the GDScript sim (combat spec v0.4, section 14): the new weapon
## numbers that change what a hit does, the Balti's daze, and the spray drift cap on a slowed
## fighter in the air. Each mirrors a test in tests/Rangbaazi.Sim.Tests/OwnerPassV2Tests.cs.


func _rules() -> MatchRules:
	var rules := MatchRules.new()
	rules.stage = load("res://tests/test_weapon_rules.gd").wide()
	rules.weapons = true
	rules.guts = false
	return rules


static func cm(v: int) -> int:
	return Fx.ratio(v, 100)


func _standing(rules: MatchRules, xs: Array) -> GameState:
	var s := Simulation.create_initial_state(rules, xs.size(), 1)
	for i in xs.size():
		var f := s.fighters[i]
		f.pos_x = cm(xs[i])
		f.pos_y = 0
		f.vel_x = 0
		f.vel_y = 0
		f.grounded = true
		f.facing = 1 if i == 0 else -1
	s.prop_timer = 1000000
	return s


func _arm(s: GameState, i: int, w: int) -> void:
	s.fighters[i].weapon = w
	s.fighters[i].weapon_supply = WeaponTable.ROWS[w][WeaponTable.C_SUPPLY]


func _step(s: GameState, rules: MatchRules, buttons := []) -> void:
	var inputs := PackedInt32Array()
	inputs.resize(s.fighters.size())
	for i in buttons.size():
		inputs[i] = buttons[i]
	Simulation.advance(s, rules, inputs)


func _wait(s: GameState, rules: MatchRules, frames: int) -> void:
	for i in frames:
		_step(s, rules)


func _fire(s: GameState, rules: MatchRules, w: int) -> void:
	_step(s, rules, [Buttons.LIGHT])
	_wait(s, rules, WeaponTable.ROWS[w][WeaponTable.C_S])


func test_the_chakram_binds_someone_standing_and_the_next_hit_launches_them() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 300])
	_arm(s, 0, WeaponTable.CHAKRAM)
	var i := 0
	while i < 40 and s.fighters[1].josh == 0:
		_step(s, rules, [Buttons.LIGHT if i == 0 else 0])
		i += 1
	check_eq(s.fighters[1].josh, 7, "the chakram's damage")
	check_eq(s.fighters[1].root_frames, 90, "bound for 1.5 s")
	check_eq(s.fighters[1].stun_weapon, WeaponTable.CHAKRAM, "by the chakram")
	check_eq(s.fighters[1].vel_x, 0, "no knockback: held in place")
	check(s.fighters[1].grounded, "still standing")
	i = 0
	while i < 40 and s.fighters[0].action != Fighter.Action.IDLE:
		_step(s, rules)
		i += 1
	s.fighters[0].pos_x = cm(220)
	s.fighters[0].weapon = Weapons.NONE
	s.fighters[0].weapon_supply = 0
	i = 0
	while i < 30 and s.fighters[1].action != Fighter.Action.HITSTUN:
		_step(s, rules, [Buttons.LIGHT if i == 0 else 0])
		i += 1
	check_eq(s.fighters[1].action, Fighter.Action.HITSTUN, "a punch launches them")
	check_eq(s.fighters[1].root_frames, 0, "and ends the bind")


func test_the_thunder_wave_stuns_whoever_it_rolls_under() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 400])
	_arm(s, 0, WeaponTable.THUNDER_HAMMER)
	var i := 0
	while i < 80 and s.fighters[1].josh == 0:
		_step(s, rules, [Buttons.LIGHT if i == 0 else 0])
		i += 1
	check_eq(s.fighters[1].josh, WeaponTable.ROWS[WeaponTable.THUNDER_WAVE][WeaponTable.C_DMG], "the wave's damage")
	check_eq(s.fighters[1].action, Fighter.Action.STUNNED, "stunned")
	check_eq(s.fighters[1].stun_weapon, WeaponTable.THUNDER_HAMMER, "credited to the hammer")
	check_eq(s.fighters[1].hitstun_frames, 40, "for 40 frames")


func test_tiffin_food_burns_for_a_second_and_a_half() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 300])
	_arm(s, 0, WeaponTable.TIFFIN_STACK)
	var i := 0
	while i < 60 and s.fighters[1].dot_frames == 0:
		_step(s, rules, [Buttons.LIGHT if i == 0 else 0])
		i += 1
	check(s.fighters[1].dot_frames >= 88 and s.fighters[1].dot_frames <= 90, "burning for 1.5 s: %d" % s.fighters[1].dot_frames)
	check_eq(s.fighters[1].dot_weapon, WeaponTable.TIFFIN_STACK, "by the tiffin")
	check_eq(WeaponTable.ROWS[WeaponTable.TIFFIN_STACK][WeaponTable.C_EFFECT], WeaponTable.EFFECT_BURN, "a burn")
	check_eq(WeaponTable.ROWS[WeaponTable.TIFFIN_STACK][WeaponTable.C_DMG], 3, "3 a piece")


func test_the_freeze_ray_freezes_after_about_a_second_and_a_half_of_spray() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 200])
	_arm(s, 0, WeaponTable.FREEZE_RAY)
	var frames := 0
	while frames < 200 and s.fighters[1].stun_weapon == 0:
		_step(s, rules, [Buttons.LIGHT])
		frames += 1
	check_eq(s.fighters[1].stun_weapon, WeaponTable.FREEZE_RAY, "frozen")
	check(frames >= 80 and frames <= 110, "after about 1.5 s: %d frames" % frames)


func test_the_flamethrower_sets_them_burning_for_two_and_a_half_seconds() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 200])
	_arm(s, 0, WeaponTable.FLAMETHROWER)
	var i := 0
	while i < 40 and s.fighters[1].dot_frames == 0:
		_step(s, rules, [Buttons.LIGHT])
		i += 1
	check(s.fighters[1].dot_frames >= 148 and s.fighters[1].dot_frames <= 150, "burning for 2.5 s: %d" % s.fighters[1].dot_frames)
	check_eq(s.fighters[1].dot_weapon, WeaponTable.FLAMETHROWER, "by the flamethrower")


func test_the_pankha_slows_whoever_is_in_its_wind() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 250])
	_arm(s, 0, WeaponTable.PANKHA)
	for i in 30:
		_step(s, rules, [Buttons.LIGHT])
	check(s.fighters[1].slow_frames > 0, "slowed in the wind")
	check(s.fighters[1].pos_x > cm(250), "and blown back")


func _pushed(slow: int) -> int:
	var rules := _rules()
	var s := _standing(rules, [0, 250])
	_arm(s, 0, WeaponTable.PICHKARI)
	s.fighters[1].grounded = false
	s.fighters[1].pos_y = cm(50)
	_step(s, rules, [Buttons.LIGHT])
	_wait(s, rules, WeaponTable.ROWS[WeaponTable.PICHKARI][WeaponTable.C_S] - 1)
	var d := s.fighters[1]
	d.slow_frames = slow
	d.vel_x = 0
	d.vel_y = 0
	d.pos_x = cm(250)
	d.pos_y = cm(50)
	d.grounded = false
	_step(s, rules, [Buttons.LIGHT])
	return s.fighters[1].pos_x - cm(250)


func test_a_spray_pushes_a_slowed_fighter_in_the_air_at_half_the_usual_cap() -> void:
	var cap := _rules().tuning.air_speed * Weapons.AIR_DRIFT_PERCENT / 100
	check_eq(_pushed(0), cap, "the usual cap in the air")
	check_eq(_pushed(100), cap / 2, "half of it while slowed")


func test_a_bucketted_fighter_is_dazed_first_then_blind_only() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 100])
	_arm(s, 0, WeaponTable.BALTI)
	_fire(s, rules, WeaponTable.BALTI)
	check_eq(s.fighters[1].action, Fighter.Action.STUNNED, "dazed")
	check_eq(s.fighters[1].hitstun_frames, Weapons.BUCKET_DAZE_FRAMES, "for 0.75 s")
	check_eq(s.fighters[1].stun_weapon, WeaponTable.BALTI, "by the Balti")
	check_eq(s.fighters[1].stun_immune, Weapons.BUCKET_DAZE_FRAMES + Weapons.HOLD_IMMUNE_FRAMES, "then the hold immunity")
	while s.fighters[1].hit_stop > 0:
		_step(s, rules)
	check_eq(s.fighters[1].action, Fighter.Action.STUNNED, "still dazed after the freeze")
	var bucket := s.fighters[1].bucket_frames
	_step(s, rules, [0, Buttons.JUMP | Buttons.LIGHT])
	check(s.fighters[1].grounded, "dazed: a jump does nothing")
	check(s.fighters[1].bucket_frames < bucket, "the bucket presses still count")
	var dazed := 0
	while dazed < 120 and s.fighters[1].action == Fighter.Action.STUNNED:
		_step(s, rules)
		dazed += 1
	check_eq(s.fighters[1].action, Fighter.Action.IDLE, "the daze is over")
	check_eq(s.fighters[1].stun_weapon, 0, "and its weapon cleared")
	check(s.fighters[1].bucket_frames > 0, "the bucket still on")

	var air := _standing(rules, [0, 100])
	_arm(air, 0, WeaponTable.BALTI)
	_step(air, rules, [Buttons.LIGHT])
	_wait(air, rules, WeaponTable.ROWS[WeaponTable.BALTI][WeaponTable.C_S] - 1)
	air.fighters[1].grounded = false
	air.fighters[1].pos_y = cm(40)
	_step(air, rules)
	check(air.fighters[1].bucket_frames > 0, "in the air: the bucket")
	check(air.fighters[1].action != Fighter.Action.STUNNED, "but no daze")


func test_the_new_numbers_are_in_the_table() -> void:
	var r := WeaponTable.ROWS
	check_eq(r[WeaponTable.TALWAR][WeaponTable.C_DMG], 13, "Talwar")
	check_eq(r[WeaponTable.HEALTH_LEECH][WeaponTable.C_DMG], 4, "Health Leech")
	check_eq(r[WeaponTable.SLEDGEHAMMER][WeaponTable.C_EFFECT_N], 60, "Sledgehammer flatten")
	check_eq(r[WeaponTable.STICK_GRENADES][WeaponTable.C_DMG], 32, "Stick Grenades damage")
	check_eq(r[WeaponTable.STICK_GRENADES][WeaponTable.C_BLAST], Fx.ratio(27, 10), "Stick Grenades blast")
	check_eq(r[WeaponTable.COLOUR_POWDER_POUCH][WeaponTable.C_DMG], 5, "Colour Powder damage")
	check_eq(r[WeaponTable.COLOUR_POWDER_POUCH][WeaponTable.C_BOTH], 1, "Colour Powder both sides")
	check_eq(r[WeaponTable.SNOWBALLS][WeaponTable.C_EFFECT], WeaponTable.EFFECT_STUN, "Snowballs stun")
	check_eq(r[WeaponTable.SNOWBALLS][WeaponTable.C_EFFECT_N], 60, "for 1 s")
	check_eq(r[WeaponTable.SNOWBALLS][WeaponTable.C_SUPPLY], 6, "6 a crate")
	check_eq(r[WeaponTable.THROWN_GAS_CYLINDER][WeaponTable.C_BLAST], Fx.ratio(18, 10), "a bigger cylinder blast")
	check_eq(r[WeaponTable.PLANK][WeaponTable.C_DMG], 18, "Plank damage")
	check_eq(r[WeaponTable.PLANK][WeaponTable.C_BOX_FAR], Fx.ratio(21, 10), "Plank reach")
	check_eq(r[WeaponTable.GAS_CYLINDER][WeaponTable.C_CARRY], 65, "Gas Cylinder carry")
	check_eq(r[WeaponTable.DHOL][WeaponTable.C_DMG], 5, "Dhol damage")
	check_eq(r[WeaponTable.MOUSE_TRAP][WeaponTable.C_EFFECT], WeaponTable.EFFECT_ROOT, "Mouse Trap roots")
	check_eq(r[WeaponTable.MOUSE_TRAP][WeaponTable.C_EFFECT_N], 300, "for 5 s")
	check_eq(r[WeaponTable.MOUSE_TRAP][WeaponTable.C_DMG], 0, "and does no damage")
