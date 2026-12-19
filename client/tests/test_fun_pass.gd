extends TestCase
## Fun pass v1 in the GDScript sim: the Balti's bucket, hammers that flatten, the bats' crowd hits
## (and one supply a swing), the black hole that pulls over the whole map but never its thrower's
## side. Each mirrors a test in tests/Rangbaazi.Sim.Tests (StatusWeaponTests, WeaponTests,
## PlainWeaponTests, DeterminismTests).


func _rules(teams := PackedInt32Array()) -> MatchRules:
	var rules := MatchRules.new()
	rules.stage = load("res://tests/test_weapon_rules.gd").wide()
	rules.weapons = true
	rules.guts = false
	rules.teams = teams
	return rules


static func cm(v: int) -> int:
	return Fx.ratio(v, 100)


## Fighters standing at these x positions (cm), fighter 0 facing right and the rest left; no boxes due.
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


## Fighter 0 presses attack, and the frames pass up to its move's startup frame.
func _fire(s: GameState, rules: MatchRules, w: int) -> void:
	_step(s, rules, [Buttons.LIGHT])
	_wait(s, rules, WeaponTable.ROWS[w][WeaponTable.C_S])


func _balti_items(s: GameState) -> int:
	var n := 0
	for p in s.props:
		if p.kind == Weapons.PROP_ITEM and p.weapon == WeaponTable.BALTI:
			n += 1
	return n


func _shots(s: GameState) -> int:
	var n := 0
	for p in s.props:
		if p.kind == Weapons.PROP_SHOT:
			n += 1
	return n


# ---- The bucket ----

func test_the_balti_puts_the_bucket_on_and_leaves_the_hand() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 100])
	_arm(s, 0, WeaponTable.BALTI)
	_fire(s, rules, WeaponTable.BALTI)
	var t := s.fighters[1]
	check_eq(t.josh, WeaponTable.ROWS[WeaponTable.BALTI][WeaponTable.C_DMG], "the bonk's damage")
	check_eq([t.bucket_frames, t.bucket_by], [150, 1], "the bucket is on, put there by fighter 1")
	check_eq([t.action, t.vel_x, t.vel_y, t.grounded], [Fighter.Action.IDLE, 0, 0, true], "standing: no knockback")
	check_eq([s.fighters[0].weapon, s.fighters[0].weapon_supply], [Weapons.NONE, 0], "the bucket left the hand")


func test_a_bucketed_fighter_cant_attack_its_controls_are_swapped_and_presses_shake_it_off() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 300])
	var t := s.fighters[1]
	t.bucket_frames = 150
	t.bucket_by = 1
	_arm(s, 1, WeaponTable.BELAN)
	_step(s, rules, [0, Buttons.LIGHT])
	check(t.action != Fighter.Action.ATTACK, "blind: no attack")
	check_eq(t.bucket_frames, 150 - 1 - Weapons.BUCKET_PRESS_FRAMES, "the press shakes it")
	_step(s, rules, [0, Buttons.DROP_WEAPON])
	check_eq(t.weapon, WeaponTable.BELAN, "no throw either")
	for i in 10:
		_step(s, rules, [0, Buttons.RIGHT])
	check_eq(t.facing, -1, "right is left")
	check(t.vel_x < 0, "it walks left")
	var left := t.bucket_frames
	var presses := 0
	while t.bucket_frames > 0 and presses < 20:
		_step(s, rules, [0, Buttons.HEAVY])
		_step(s, rules)
		presses += 1
	check_eq(t.bucket_frames, 0, "shaken off")
	check(presses <= (left + Weapons.BUCKET_PRESS_FRAMES - 1) / Weapons.BUCKET_PRESS_FRAMES, "in %d presses" % presses)
	check_eq(_balti_items(s), 1, "it falls off as a loose Balti")
	check_eq(t.bucket_by, 0, "nobody's bucket")


func test_a_bucketed_fighter_cant_pick_anything_up() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 300])
	s.fighters[1].bucket_frames = 100
	var p := s.props[0]
	p.kind = Weapons.PROP_BOX
	p.weapon = WeaponTable.BELAN
	p.supply = 12
	p.owner = -1
	p.pos_x = cm(300)
	p.grounded = true
	_wait(s, rules, 5)
	check_eq(s.fighters[1].weapon, Weapons.NONE, "nothing picked up")
	check_eq(s.props[0].kind, Weapons.PROP_BOX, "the box is still there")


func test_a_fist_on_a_bucketed_fighter_kicks_the_bucket_off_hard() -> void:
	var rules := _rules()
	var plain := _standing(rules, [0, 100])
	var bucket := _standing(rules, [0, 100])
	bucket.fighters[1].bucket_frames = 100
	bucket.fighters[1].bucket_by = 1
	for g: GameState in [plain, bucket]:
		_step(g, rules, [Buttons.LIGHT])
		for i in 20:
			if g.fighters[1].hit_count != 0:
				break
			_step(g, rules)
		check_eq(g.fighters[1].hit_count, 1, "the jab landed")
	var p := plain.fighters[1]
	var b := bucket.fighters[1]
	check(not p.last_hit_sweet, "a plain jab is no sweet spot")
	check(b.last_hit_sweet, "CLANG: a sweet spot")
	check_eq(b.bucket_frames, 0, "the bucket is off")
	check(b.vel_x > p.vel_x * 2, "kicked %d against %d" % [b.vel_x, p.vel_x])
	check(b.hitstun_frames > p.hitstun_frames, "longer hitstun")
	check_eq(_balti_items(bucket), 1, "the bucket flies off")
	var item: Prop = null
	for q in bucket.props:
		if q.kind == Weapons.PROP_ITEM:
			item = q
	check(item.vel_x > 0 and item.vel_y > 0 and not item.grounded, "away from the kicker, and up")
	check_eq([item.ignore_fighter, item.supply], [2, WeaponTable.ROWS[WeaponTable.BALTI][WeaponTable.C_SUPPLY]], "not for its wearer, full")
	var landed := false
	for i in 120:
		_step(bucket, rules)
		for q in bucket.props:
			if q.kind == Weapons.PROP_ITEM and q.grounded:
				landed = true
				check_eq(q.vel_x, 0, "it stops where it lands")
		if landed:
			break
	check(landed, "it lands")


func test_a_balti_on_a_bucketed_fighter_is_no_kick_but_a_fresh_bucket() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 100])
	s.fighters[1].bucket_frames = 30
	_arm(s, 0, WeaponTable.BALTI)
	_fire(s, rules, WeaponTable.BALTI)
	check_eq([s.fighters[1].bucket_frames, s.fighters[1].last_hit_sweet, _balti_items(s)], [150, false, 0], "a fresh bucket")


func test_the_bucket_falls_off_when_it_runs_out_and_a_knock_out_clears_it() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 300])
	s.fighters[1].bucket_frames = 5
	s.fighters[1].bucket_by = 1
	_wait(s, rules, 4)
	check_eq(s.fighters[1].bucket_frames, 1, "counting down")
	_step(s, rules)
	check_eq([s.fighters[1].bucket_frames, _balti_items(s)], [0, 1], "run out: it falls off")

	var k := _standing(rules, [0, 300])
	k.fighters[1].bucket_frames = 100
	k.fighters[1].pos_x = Fx.from_int(2000)
	_step(k, rules)
	check_eq([k.fighters[1].bucket_frames, _balti_items(k)], [0, 0], "a knocked-out fighter's bucket is just gone")


# ---- Hammers flatten ----

func test_a_hammer_flattens_a_standing_fighter_and_the_next_hit_launches() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 150])
	_arm(s, 0, WeaponTable.SLEDGEHAMMER)
	_fire(s, rules, WeaponTable.SLEDGEHAMMER)
	var t := s.fighters[1]
	var row := WeaponTable.ROWS[WeaponTable.SLEDGEHAMMER]
	check_eq(t.josh, row[WeaponTable.C_DMG], "the smash's damage")
	check_eq([t.action, t.stun_weapon, t.hitstun_frames], [Fighter.Action.STUNNED, WeaponTable.SLEDGEHAMMER, row[WeaponTable.C_EFFECT_N]], "flattened")
	check_eq(t.stun_immune, row[WeaponTable.C_EFFECT_N] + Weapons.HOLD_IMMUNE_FRAMES, "then stun-immune")
	check_eq([t.vel_x, t.vel_y, t.grounded], [0, 0, true], "no launch")
	_wait(s, rules, 70)
	check_eq(t.action, Fighter.Action.IDLE, "the pancake wore off")
	check(t.stun_immune > 0, "still stun-immune")
	_fire(s, rules, WeaponTable.SLEDGEHAMMER)
	check_eq([t.josh, t.action], [2 * row[WeaponTable.C_DMG], Fighter.Action.HITSTUN], "the next hammer launches")
	check(t.vel_y > 0, "upwards")


func test_a_hammer_launches_someone_in_the_air() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 150])
	_arm(s, 0, WeaponTable.SLEDGEHAMMER)
	_step(s, rules, [Buttons.LIGHT])
	_wait(s, rules, WeaponTable.ROWS[WeaponTable.SLEDGEHAMMER][WeaponTable.C_S] - 1)
	var t := s.fighters[1]
	t.pos_x = cm(150)
	t.pos_y = cm(30)
	t.vel_x = 0
	t.vel_y = Fx.ratio(1, 10)
	t.grounded = false
	_step(s, rules)
	check_eq([t.josh, t.action, t.stun_weapon], [WeaponTable.ROWS[WeaponTable.SLEDGEHAMMER][WeaponTable.C_DMG], Fighter.Action.HITSTUN, 0], "an ordinary launch")


func test_a_swing_that_hits_both_sides_flattens_both_and_costs_one() -> void:
	for e in [[WeaponTable.GADA, 150], [WeaponTable.SIL_BATTA, 100]]:
		var rules := _rules()
		var s := _standing(rules, [0, e[1], -e[1]])
		_arm(s, 0, e[0])
		_fire(s, rules, e[0])
		var dmg: int = WeaponTable.ROWS[e[0]][WeaponTable.C_DMG]
		check_eq([s.fighters[1].josh, s.fighters[2].josh], [dmg, dmg], "both hit")
		check_eq([s.fighters[1].action, s.fighters[2].action], [Fighter.Action.STUNNED, Fighter.Action.STUNNED], "both flattened")
		check_eq(s.fighters[0].weapon_supply, WeaponTable.ROWS[e[0]][WeaponTable.C_SUPPLY] - 1, "one supply a swing")


# ---- Crowd hits ----

func test_a_bat_swing_through_a_crowd_is_a_home_run_for_everyone_in_it() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 80, 140, 200])
	_arm(s, 0, WeaponTable.BASEBALL_BAT)
	_fire(s, rules, WeaponTable.BASEBALL_BAT)
	for d in range(1, 4):
		check_eq(s.fighters[d].josh, 16 * Weapons.SWEET_PERCENT / 100, "fighter %d: sweet, even at the handle" % d)
		check(s.fighters[d].last_hit_sweet, "fighter %d: a home run" % d)
	check_eq(s.fighters[0].weapon_supply, WeaponTable.ROWS[WeaponTable.BASEBALL_BAT][WeaponTable.C_SUPPLY] - 1, "one supply for the swing")


## A swing that breaks a prop and hits a fighter on the same frame still spends its one supply.
func test_a_swing_through_a_prop_and_a_fighter_still_spends_one() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 150])
	_arm(s, 0, WeaponTable.BASEBALL_BAT)
	var slot := s.props.size() - 1
	var p := s.props[slot]
	p.clear()
	p.kind = Weapons.PROP_SHOT
	p.shot = Weapons.SHOT_DECOY
	p.weapon = WeaponTable.DECOY_CRATE
	p.owner = 1
	p.owner_clear = true
	p.pos_x = cm(100)
	p.pos_y = 0
	p.grounded = true
	p.timer = 600
	_fire(s, rules, WeaponTable.BASEBALL_BAT)
	check_eq(s.fighters[1].hit_count, 1, "the fighter hit")
	check(s.props[slot].ignore_fighter != 0, "the decoy took the swing too")
	check_eq(s.fighters[0].weapon_supply, WeaponTable.ROWS[WeaponTable.BASEBALL_BAT][WeaponTable.C_SUPPLY] - 1, "one supply for the swing")


func test_one_target_is_sweet_only_at_the_tip() -> void:
	var rules := _rules()
	var near := _standing(rules, [0, 100])
	var tip := _standing(rules, [0, 190])
	for g: GameState in [near, tip]:
		_arm(g, 0, WeaponTable.BASEBALL_BAT)
		_fire(g, rules, WeaponTable.BASEBALL_BAT)
	check_eq([near.fighters[1].josh, near.fighters[1].last_hit_sweet], [16, false], "the body")
	check_eq([tip.fighters[1].josh, tip.fighters[1].last_hit_sweet], [20, true], "the tip")


# ---- The black hole ----

func _put_hole(s: GameState, owner: int, timer: int) -> void:
	var p := s.props[0]
	p.clear()
	p.kind = Weapons.PROP_SHOT
	p.shot = Weapons.SHOT_HOLE
	p.weapon = WeaponTable.BLACK_HOLE_BOMB
	p.owner = owner
	p.owner_clear = true
	p.grounded = true
	p.timer = timer


func test_the_black_hole_catches_a_runner_at_6_metres_and_lets_one_at_16_escape() -> void:
	var rules := _rules()
	var row := WeaponTable.ROWS[WeaponTable.BLACK_HOLE_BOMB]
	var s := _standing(rules, [-3000, 600, -1600])
	_put_hole(s, 0, row[WeaponTable.C_PULL_FRAMES])
	for i in row[WeaponTable.C_PULL_FRAMES] + 2:
		_step(s, rules, [0, Buttons.RIGHT, Buttons.LEFT])
	check_eq(_shots(s), 0, "it burst")
	check_eq(s.fighters[1].josh, row[WeaponTable.C_DMG], "running away from 6 m still loses ground")
	check_eq(s.fighters[2].josh, 0, "from 16 m a run gets away")
	check(s.fighters[2].pos_x < Fx.from_int(-16), "escaped")


func test_the_black_hole_never_takes_its_thrower_or_their_team() -> void:
	var rules := _rules(PackedInt32Array([1, 1, 2]))
	var row := WeaponTable.ROWS[WeaponTable.BLACK_HOLE_BOMB]
	var s := _standing(rules, [300, -300, 500])
	_put_hole(s, 0, row[WeaponTable.C_FUSE])
	_wait(s, rules, row[WeaponTable.C_FUSE] + 2)
	check_eq(_shots(s), 0, "it burst")
	check_eq([s.fighters[0].pos_x, s.fighters[1].pos_x], [cm(300), cm(-300)], "never pulled")
	check_eq([s.fighters[0].josh, s.fighters[1].josh], [0, 0], "nor burst on")
	check_eq(s.fighters[2].josh, row[WeaponTable.C_DMG], "the other team is")


func test_the_black_hole_pulls_someone_in_the_air_down_too_but_not_a_dodger() -> void:
	var rules := _rules()
	var row := WeaponTable.ROWS[WeaponTable.BLACK_HOLE_BOMB]
	var pulling := _standing(rules, [-3000, 200])
	var waiting := _standing(rules, [-3000, 200])
	_put_hole(pulling, 0, row[WeaponTable.C_PULL_FRAMES])
	_put_hole(waiting, 0, row[WeaponTable.C_PULL_FRAMES] + 50)
	for g: GameState in [pulling, waiting]:
		g.fighters[1].pos_x = Fx.from_int(2)
		g.fighters[1].pos_y = Fx.from_int(6)
		g.fighters[1].grounded = false
		_step(g, rules)
	check(pulling.fighters[1].pos_y < waiting.fighters[1].pos_y, "pulled down")
	check(pulling.fighters[1].pos_x < waiting.fighters[1].pos_x, "and in")

	var dodging := _standing(rules, [-3000, 300])
	var still := _standing(rules, [-3000, 300])
	_put_hole(dodging, 0, row[WeaponTable.C_PULL_FRAMES])
	_put_hole(still, 0, row[WeaponTable.C_PULL_FRAMES] + 50)
	for i in 10:
		_step(dodging, rules, [0, Buttons.DODGE if i == 0 else 0])
		_step(still, rules, [0, Buttons.DODGE if i == 0 else 0])
		check_eq([dodging.fighters[1].pos_x, dodging.fighters[1].pos_y], [still.fighters[1].pos_x, still.fighters[1].pos_y], "intangible: nothing pulls (frame %d)" % i)


## Someone in the air next to a pulling hole is pulled down onto its floor, never through it.
func test_the_black_hole_never_pulls_anyone_through_the_floor() -> void:
	var rules := _rules()
	var row := WeaponTable.ROWS[WeaponTable.BLACK_HOLE_BOMB]
	var s := _standing(rules, [-3000, 200])
	_put_hole(s, 0, row[WeaponTable.C_PULL_FRAMES])
	s.fighters[1].pos_y = Fx.ratio(1, 2)
	s.fighters[1].grounded = false
	for i in 30:
		_step(s, rules)
		check(s.fighters[1].pos_y >= 0, "frame %d: above the floor" % i)
	check(s.fighters[1].grounded, "landed on the floor")


# ---- Rollback ----

## A bucket, a flatten and a pulling hole, all running: a save, 60 frames, a restore and a rerun
## give the same checksums (DeterminismTests.RollbackThroughTheFunPassStatusesMatchesTheOriginalTimeline).
func test_rollback_through_a_bucket_a_flatten_and_a_pulling_hole() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 150, 900, -900])
	_arm(s, 0, WeaponTable.SLEDGEHAMMER)
	_fire(s, rules, WeaponTable.SLEDGEHAMMER)
	check_eq(s.fighters[1].action, Fighter.Action.STUNNED, "flattened")
	s.fighters[2].bucket_frames = 120
	s.fighters[2].bucket_by = 4
	_arm(s, 3, WeaponTable.BALTI)
	var hole := s.props[1]
	hole.kind = Weapons.PROP_SHOT
	hole.shot = Weapons.SHOT_HOLE
	hole.weapon = WeaponTable.BLACK_HOLE_BOMB
	hole.owner = 3
	hole.owner_clear = true
	hole.pos_x = Fx.from_int(4)
	hole.grounded = true
	hole.timer = 90
	var inputs := func(g: GameState) -> Array:
		var f := g.frame
		return [Buttons.LIGHT if f % 9 == 0 else Buttons.RIGHT, Buttons.HEAVY if f % 7 == 0 else 0,
			Buttons.LIGHT if f % 5 == 0 else Buttons.LEFT, Buttons.LIGHT if f % 11 == 0 else Buttons.RIGHT]
	var saved := s.clone()
	var sums := []
	var buckets := 0
	for i in 60:
		_step(s, rules, inputs.call(s))
		sums.append(s.checksum())
		if s.fighters[2].bucket_frames > 0:
			buckets += 1
	check(buckets > 0, "the bucket was on")
	var replay := s.clone()
	replay.copy_from(saved)
	for i in 60:
		_step(replay, rules, inputs.call(replay))
		if not check_eq(replay.checksum(), sums[i], "the replay %d frames after the save" % (i + 1)):
			return


# ---- The CPU and the hole ----

func test_the_cpu_runs_from_a_pulling_hole_and_dodges_out_from_close() -> void:
	var rules := _rules()
	var row := WeaponTable.ROWS[WeaponTable.BLACK_HOLE_BOMB]
	var far := _standing(rules, [-3000, 1500, 500])
	_put_hole(far, 0, row[WeaponTable.C_PULL_FRAMES])
	check_eq(SparringBot.think(far, rules, 1, SparringBot.Level.HARD), Buttons.RIGHT, "from 15 m it runs away")
	var near := _standing(rules, [-3000, 600, 500])
	_put_hole(near, 0, row[WeaponTable.C_PULL_FRAMES])
	check_eq(SparringBot.think(near, rules, 1, SparringBot.Level.HARD), Buttons.DODGE | Buttons.RIGHT, "from 6 m it dodges away")
	var calm := _standing(rules, [-3000, 1500, 500])
	_put_hole(calm, 0, row[WeaponTable.C_PULL_FRAMES] + 1)
	check(SparringBot.think(calm, rules, 1, SparringBot.Level.HARD) != Buttons.RIGHT, "a hole not pulling yet is no reason to run")
