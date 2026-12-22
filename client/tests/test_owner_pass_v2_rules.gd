extends TestCase
## Owner pass v2, batch 2, in the GDScript sim (combat spec v0.4, section 14): the small rules with no
## new state. The Belan's three throws, the wide trampoline, the bat's home run, mines that burst,
## poison that slows down, the Chicken's pop, the Anvil that sits on its victim, mashing out of a hold,
## slips that scale with speed, the thrown pitchfork and trident, aimed Ninja Stars and the growing
## Pichkari. Each mirrors a test in tests/Rangbaazi.Sim.Tests/OwnerPassV2RulesTests.cs.


func _rules(health := 0) -> MatchRules:
	var rules := MatchRules.new()
	rules.stage = load("res://tests/test_weapon_rules.gd").wide()
	rules.weapons = true
	rules.guts = false
	return rules.with_health() if health > 0 else rules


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


func _count_shots(s: GameState, kind: int) -> int:
	var n := 0
	for p in s.props:
		if p.kind == Weapons.PROP_SHOT and p.shot == kind:
			n += 1
	return n


func _find_shot(s: GameState, kind: int) -> int:
	for i in s.props.size():
		if s.props[i].kind == Weapons.PROP_SHOT and s.props[i].shot == kind:
			return i
	return -1


func _put_shot(s: GameState, kind: int, w: int, owner: int, x: int, age := 0) -> void:
	var p := s.props[s.props.size() - 1]
	p.clear()
	p.kind = Weapons.PROP_SHOT
	p.shot = kind
	p.weapon = w
	p.owner = owner
	p.pos_x = cm(x)
	p.pos_y = 0
	p.grounded = true
	p.age = age
	p.owner_clear = true


func test_the_belan_swings_forever_and_is_thrown_three_times() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 120])
	_arm(s, 0, WeaponTable.BELAN)
	check_eq(s.fighters[0].weapon_supply, 3, "three throws")
	var i := 0
	while i < 40 and s.fighters[1].josh == 0:
		_step(s, rules, [Buttons.LIGHT if i == 0 else 0])
		i += 1
	check(s.fighters[1].josh > 0, "the swing hit")
	check_eq(s.fighters[0].weapon_supply, 3, "a swing never wears it")

	var t := _standing(rules, [0, 4000])
	_arm(t, 0, WeaponTable.BELAN)
	_step(t, rules, [Buttons.DROP_WEAPON])
	var item := -1
	i = 0
	while i < 120 and item < 0:
		_step(t, rules)
		for k in t.props.size():
			if t.props[k].kind == Weapons.PROP_ITEM and t.props[k].weapon == WeaponTable.BELAN:
				item = k
		i += 1
	check(item >= 0, "it lies there to pick up again")
	if item >= 0:
		check_eq(t.props[item].supply, 2, "holding two throws")
	check_eq(t.fighters[0].weapon, Weapons.NONE, "it left the hand")

	var u := _standing(rules, [0, 4000])
	u.fighters[0].weapon = WeaponTable.BELAN
	u.fighters[0].weapon_supply = 1
	_step(u, rules, [Buttons.DROP_WEAPON])
	_wait(u, rules, 120)
	var left := false
	for p in u.props:
		left = left or (p.kind != Weapons.PROP_NONE and p.weapon == WeaponTable.BELAN)
	check(not left, "its last throw is gone where it lands")
	check_eq(WeaponTable.ROWS[WeaponTable.BELAN][WeaponTable.C_THROW], 9, "a throw does 9")


func test_the_trampoline_is_three_fighters_wide_and_low() -> void:
	var pad := Prop.new()
	pad.kind = Weapons.PROP_SHOT
	pad.shot = Weapons.SHOT_PAD
	pad.weapon = WeaponTable.TRAMPOLINE
	var box := Simulation.prop_box(pad)
	check_eq(box.max_x - box.min_x, cm(240), "2.4 m wide")
	check_eq(box.max_y - box.min_y, cm(50), "0.5 m high")
	var bed := Prop.new()
	bed.kind = Weapons.PROP_SHOT
	bed.shot = Weapons.SHOT_PAD
	bed.weapon = WeaponTable.THROWN_CHARPAI
	var square := Simulation.prop_box(bed)
	check_eq([square.max_x - square.min_x, square.max_y - square.min_y], [cm(90), cm(90)], "the Charpai's pad keeps its square")


func test_the_bats_home_run_is_only_at_the_tip_of_a_crowd_swing() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 80, 240])
	_arm(s, 0, WeaponTable.BASEBALL_BAT)
	var i := 0
	while i < 40 and s.fighters[2].josh == 0:
		_step(s, rules, [Buttons.LIGHT if i == 0 else 0])
		i += 1
	check_eq(s.fighters[2].josh, 12, "the tip: sweet")
	check(s.fighters[2].last_hit_sweet, "a home run")
	check_eq(s.fighters[1].josh, 5, "the near one: a push at half damage")
	check(not s.fighters[1].last_hit_sweet, "not sweet")
	while s.fighters[2].hit_stop > 0:
		_step(s, rules)
	check(absi(s.fighters[2].vel_x) > absi(s.fighters[1].vel_x) * 2, "the tip flies much further")
	check_eq(WeaponTable.ROWS[WeaponTable.BASEBALL_BAT][WeaponTable.C_SUPPLY], 4, "four hits")


func test_a_fifth_mine_bursts_the_oldest_instead_of_deleting_it() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 4000])
	_arm(s, 0, WeaponTable.MINES)
	for n in 4:
		_step(s, rules, [Buttons.LIGHT])
		var i := 0
		while i < 40 and s.fighters[0].action != Fighter.Action.IDLE:
			_step(s, rules)
			i += 1
	check_eq(_count_shots(s, Weapons.SHOT_MINE), 4, "four out")
	check_eq(s.fighters[0].josh, 0, "none burst yet")
	_step(s, rules, [Buttons.LIGHT])
	var j := 0
	while j < 10 and s.fighters[0].josh == 0:
		_step(s, rules)
		j += 1
	check_eq(s.fighters[0].josh, WeaponTable.ROWS[WeaponTable.MINES][WeaponTable.C_DMG], "the oldest burst under its planter")
	check_eq(_count_shots(s, Weapons.SHOT_MINE), 4, "still four out")
	check_eq(s.fighters[0].weapon_supply, 8 - 5, "five planted")


func test_a_mine_nobody_finds_bursts_after_five_seconds() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 4000])
	_put_shot(s, Weapons.SHOT_MINE, WeaponTable.MINES, 0, 2000)
	s.fighters[1].pos_x = cm(2100)
	_wait(s, rules, 299)
	check_eq(_count_shots(s, Weapons.SHOT_MINE), 1, "not yet")
	check_eq(s.fighters[1].josh, 0, "nobody hurt yet")
	_step(s, rules)
	check_eq(_count_shots(s, Weapons.SHOT_MINE), 0, "it burst")
	check_eq(s.fighters[1].josh, 12, "on whoever was near")


func _poison_taken(josh: int) -> int:
	var rules := _rules(MatchRules.STANDARD_HEALTH)
	var s := _standing(rules, [0, 300])
	var f := s.fighters[1]
	f.josh = josh
	f.dot_frames = 120
	f.dot_weapon = WeaponTable.BLOW_DARTS
	f.dot_by = 1
	_wait(s, rules, 120)
	return s.fighters[1].josh - josh


func test_blow_dart_poison_ticks_slower_under_three_quarters_health() -> void:
	check_eq(_poison_taken(0), 10, "every 12 frames: 25 over 5 s")
	check_eq(_poison_taken(40), 4, "under 75 health: every 30 frames")
	var darts := WeaponTable.ROWS[WeaponTable.BLOW_DARTS]
	check_eq([darts[WeaponTable.C_EFFECT], darts[WeaponTable.C_EFFECT_N], darts[WeaponTable.C_SUPPLY]], [WeaponTable.EFFECT_POISON, 300, 6], "poison, 5 s, 6 darts")


func test_the_chicken_grows_and_pops_sparing_its_thrower() -> void:
	var young := Prop.new()
	young.kind = Weapons.PROP_SHOT
	young.shot = Weapons.SHOT_ROLL
	young.weapon = WeaponTable.CHICKEN
	check_eq(Weapons.shot_half(young), cm(30), "small at first")
	young.age = 75
	check_eq(Weapons.shot_half(young), cm(30) + cm(45) * 75 / 120, "more than half grown")

	var rules := _rules()
	var s := _standing(rules, [0, 160])
	_put_shot(s, Weapons.SHOT_ROLL, WeaponTable.CHICKEN, 0, 0, 119)
	_step(s, rules)
	check_eq(_count_shots(s, Weapons.SHOT_ROLL), 0, "it popped")
	check_eq(s.fighters[1].josh, WeaponTable.ROWS[WeaponTable.CHICKEN][WeaponTable.C_DMG], "on whoever was near")
	check_eq(s.fighters[0].josh, 0, "never its thrower")


func test_the_anvil_sits_on_whoever_it_flattens_and_mashing_gets_them_out_sooner() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 400])
	_arm(s, 0, WeaponTable.ANVIL)
	var i := 0
	while i < 160 and s.fighters[1].action != Fighter.Action.STUNNED:
		_step(s, rules, [Buttons.LIGHT if i == 0 else 0])
		i += 1
	check_eq(s.fighters[1].action, Fighter.Action.STUNNED, "flattened")
	check_eq(s.fighters[1].stun_weapon, WeaponTable.ANVIL, "by the anvil")
	var anvil := _find_shot(s, Weapons.SHOT_DROP)
	check(anvil >= 0, "it stays")
	if anvil < 0:
		return
	check_eq(s.props[anvil].ignore_fighter, 2, "sitting on fighter 1")
	_step(s, rules)
	check_eq(s.props[anvil].pos_x, s.fighters[1].pos_x, "on top of them")
	var frames := 0
	while frames < 200 and s.fighters[1].action == Fighter.Action.STUNNED:
		_step(s, rules, [0, Buttons.LIGHT if frames % 2 == 0 else 0])
		frames += 1
	check(frames >= 10 and frames <= 60, "mashing cuts it short: %d frames" % frames)
	_step(s, rules)
	check_eq(_count_shots(s, Weapons.SHOT_DROP), 0, "free: the anvil is gone")


func test_the_freeze_rays_ice_lasts_two_seconds_and_a_jump_press_cuts_it() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 200])
	_arm(s, 0, WeaponTable.FREEZE_RAY)
	var i := 0
	while i < 200 and s.fighters[1].stun_weapon == 0:
		_step(s, rules, [Buttons.LIGHT])
		i += 1
	check_eq(s.fighters[1].hitstun_frames, Weapons.FREEZE_FRAMES, "frozen for the full ice")
	check_eq(Weapons.FREEZE_FRAMES, 120, "2 s")
	var before := s.fighters[1].hitstun_frames
	_step(s, rules, [0, Buttons.JUMP])
	check_eq(s.fighters[1].hitstun_frames, before - WeaponTable.ROWS[WeaponTable.FREEZE_RAY][WeaponTable.C_MASH] - 1, "a press cuts the ice")
	check(s.fighters[1].grounded, "frozen: the jump only works the ice")


func _slid(running: int) -> int:
	var rules := _rules()
	var s := _standing(rules, [-2000, 0])
	_put_shot(s, Weapons.SHOT_MINE, WeaponTable.BANANA_PEEL, 0, 0)
	s.fighters[1].vel_x = running
	_step(s, rules)
	check_eq(s.fighters[1].action, Fighter.Action.STUNNED, "slipped")
	check_eq(s.fighters[1].hitstun_frames, 90, "for 1.5 s")
	return absi(s.fighters[1].vel_x)


func test_a_banana_slip_is_longer_and_faster_for_someone_running() -> void:
	var t := _rules().tuning
	check_eq(_slid(0), Weapons.SLIP_SPEED, "standing: the usual slide")
	check_eq(_slid(-t.run_speed), Weapons.SLIP_SPEED + (t.run_speed - t.ground_accel) * Weapons.SLIP_RUN_PERCENT / 100, "running: faster")
	check_eq(WeaponTable.ROWS[WeaponTable.BANANA_PEEL][WeaponTable.C_MASH], 10, "mash out")


func test_the_pitchfork_is_thrown_as_a_javelin_that_stops_in_the_first_fighter() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 300, 360])
	_arm(s, 0, WeaponTable.PITCHFORK)
	var i := 0
	while i < 60 and s.fighters[1].josh == 0:
		_step(s, rules, [Buttons.DROP_WEAPON if i == 0 else 0])
		i += 1
	check_eq(s.fighters[1].josh, 12, "the javelin hit")
	_wait(s, rules, 20)
	check_eq(s.fighters[2].josh, 0, "it stopped in the first")
	check_eq(WeaponTable.ROWS[WeaponTable.PITCHFORK][WeaponTable.C_THROWN_AS], WeaponTable.THROWN_PITCHFORK, "thrown as its row")
	check_eq(WeaponTable.ROWS[WeaponTable.THROWN_PITCHFORK][WeaponTable.C_CREDIT], WeaponTable.PITCHFORK, "credited to the pitchfork")


func test_the_trident_is_thrown_as_a_javelin_that_goes_through_people() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 300, 360])
	_arm(s, 0, WeaponTable.TRIDENT)
	var i := 0
	while i < 60 and s.fighters[2].josh == 0:
		_step(s, rules, [Buttons.DROP_WEAPON if i == 0 else 0])
		i += 1
	check_eq([s.fighters[1].josh, s.fighters[2].josh], [15, 15], "both hit")


func test_ninja_stars_fly_straight_at_a_random_opponent_behind_and_above() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, -500])
	s.fighters[1].pos_y = cm(300)
	s.fighters[1].grounded = false
	_arm(s, 0, WeaponTable.NINJA_STARS)
	_step(s, rules, [Buttons.LIGHT])
	var i := 0
	while i < 10 and _count_shots(s, Weapons.SHOT_BULLET) == 0:
		_step(s, rules)
		i += 1
	check_eq(_count_shots(s, Weapons.SHOT_BULLET), 3, "three stars")
	for p in s.props:
		if p.kind != Weapons.PROP_SHOT or p.shot != Weapons.SHOT_BULLET:
			continue
		check(p.vel_x < 0, "behind the thrower")
		check(p.vel_y > 0, "and up")
	var first := s.props[_find_shot(s, Weapons.SHOT_BULLET)]
	var length := Simulation.isqrt(first.vel_x * first.vel_x + first.vel_y * first.vel_y)
	check(absi(length - WeaponTable.ROWS[WeaponTable.NINJA_STARS][WeaponTable.C_VX]) < cm(3), "at the row's speed")


func test_the_pichkaris_stream_grows_the_longer_it_is_held() -> void:
	var row := WeaponTable.ROWS[WeaponTable.PICHKARI]
	var near: int = row[WeaponTable.C_BOX_NEAR]
	var far: int = row[WeaponTable.C_BOX_FAR]
	check_eq(Weapons.spray_far(row, 1), near + (far - near) * 8 / 18, "a third and a bit at first")
	check_eq(Weapons.spray_far(row, 6), far, "all of it after six ticks")
	check_eq(Weapons.spray_far(row, 20), far, "and no more")

	var rules := _rules()
	var s := _standing(rules, [0, 450])
	_arm(s, 0, WeaponTable.PICHKARI)
	for i in row[WeaponTable.C_S] + 2:
		_step(s, rules, [Buttons.LIGHT])
	check_eq(s.fighters[1].pos_x, cm(450), "the first tick falls short")
	for i in 60:
		_step(s, rules, [Buttons.LIGHT])
	check(s.fighters[1].pos_x > cm(500), "the grown stream pushes them away")


func test_a_copy_of_a_sitting_anvil_replays_the_same() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 400])
	_arm(s, 0, WeaponTable.ANVIL)
	for i in 160:
		var k := _find_shot(s, Weapons.SHOT_DROP)
		if k >= 0 and s.props[k].ignore_fighter > 0:
			break
		_step(s, rules, [Buttons.LIGHT if i == 0 else 0])
	var k := _find_shot(s, Weapons.SHOT_DROP)
	check(k >= 0 and s.props[k].ignore_fighter > 0, "the anvil sits")
	var copy := s.clone()
	for i in 90:
		var mash := Buttons.LIGHT if i % 3 == 0 else 0
		_step(s, rules, [0, mash])
		_step(copy, rules, [0, mash])
		if not check_eq(copy.checksum(), s.checksum(), "frame %d" % i):
			return
