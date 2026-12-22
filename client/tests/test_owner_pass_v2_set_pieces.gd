extends TestCase
## Owner pass v2, batch 3, in the GDScript sim (combat spec v0.4, section 14c): the set pieces. The
## black hole that opens where it lands, rises 3 m, grows, pulls and bites everyone (its thrower and
## their team too) for 8 s, one on the stage at a time, and that the CPU runs from whoever threw it;
## Dark Energy that hits harder, slows, pushes a crowd apart and cancels a black hole; the RPG that
## locks on to a fighter picked at random (now and then its own shooter) and steers only at them
## (Prop.target). Each mirrors a test in tests/Rangbaazi.Sim.Tests/OwnerPassV2SetPieceTests.cs.


static var HOLE: PackedInt64Array:
	get:
		return WeaponTable.ROWS[WeaponTable.BLACK_HOLE_BOMB]


func _rules(health := false, teams := PackedInt32Array()) -> MatchRules:
	var rules := MatchRules.new()
	rules.stage = load("res://tests/test_weapon_rules.gd").wide()
	rules.weapons = true
	rules.guts = false
	rules.teams = teams
	if health:
		rules.health = MatchRules.STANDARD_HEALTH
	return rules


static func cm(v: int) -> int:
	return Fx.ratio(v, 100)


func _standing(rules: MatchRules, xs: Array, seed := 1) -> GameState:
	var s := Simulation.create_initial_state(rules, xs.size(), seed)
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


## An open black hole (its fuse at its pull) lying at x on the floor, in the last slot.
func _put_hole(s: GameState, owner: int, x: int, timer: int) -> int:
	var slot := s.props.size() - 1
	var p := s.props[slot]
	p.clear()
	p.kind = Weapons.PROP_SHOT
	p.shot = Weapons.SHOT_HOLE
	p.weapon = WeaponTable.BLACK_HOLE_BOMB
	p.owner = owner
	p.owner_clear = true
	p.pos_x = cm(x)
	p.grounded = true
	p.timer = timer
	return slot


static func _middle(p: Prop) -> int:
	return p.pos_y + Weapons.shot_half(p)


# ---- The black hole ----

func test_a_hole_opens_where_it_lands_then_rises_three_metres_and_grows() -> void:
	var rules := _rules()
	var s := _standing(rules, [-3000])
	var slot := _put_hole(s, 0, 0, HOLE[WeaponTable.C_FUSE])
	var p := s.props[slot]
	p.pos_y = Fx.ONE
	p.grounded = false
	var flew := 0
	while p.timer > HOLE[WeaponTable.C_PULL_FRAMES] and flew < 60:
		_step(s, rules)
		flew += 1
	check_eq(p.timer, HOLE[WeaponTable.C_PULL_FRAMES], "it opened the frame it came down")
	check_eq(p.pos_y, 0, "on the floor")
	var start := _middle(p)
	check_eq(start - p.pos_y, HOLE[WeaponTable.C_SIZE], "its half size")

	_wait(s, rules, Weapons.HOLE_RISE_FRAMES)
	check(absi(_middle(p) - (start + Fx.from_int(3))) < cm(1), "its middle rose 3 m")
	check_eq(Weapons.shot_half(p), HOLE[WeaponTable.C_SIZE] + HOLE[WeaponTable.C_GROW] * Weapons.HOLE_RISE_FRAMES / HOLE[WeaponTable.C_PULL_FRAMES], "grown a little")
	var risen := _middle(p)

	_wait(s, rules, HOLE[WeaponTable.C_PULL_FRAMES] - Weapons.HOLE_RISE_FRAMES - 1)
	check_eq(p.timer, 1, "its last frame")
	check(absi(_middle(p) - risen) < cm(1), "then it hangs there, growing about its middle")
	check(Weapons.shot_half(p) > Fx.ratio(19, 10), "nearly 4 m across by the end")
	check_eq([p.vel_x, p.vel_y], [0, 0], "not moving")
	_step(s, rules)
	check_eq(_count_shots(s, Weapons.SHOT_HOLE), 0, "and bursts")


func test_a_hole_takes_everyone_its_thrower_and_their_team_too() -> void:
	var rules := _rules(false, PackedInt32Array([1, 1, 2]))
	var s := _standing(rules, [200, -200, 300])
	_put_hole(s, 0, 0, HOLE[WeaponTable.C_PULL_FRAMES])
	_wait(s, rules, 120)
	for d in 3:
		check(absi(s.fighters[d].pos_x) < cm(50), "%d pulled in" % d)
		check(s.fighters[d].pos_y > Fx.ONE, "%d lifted into it" % d)
		check(s.fighters[d].josh > 20, "%d bitten" % d)
	check_eq(s.fighters[2].last_hit_by, 1, "the other team's bites are its thrower's")
	check(s.fighters[1].last_hit_by != 1, "a teammate's are not")
	var dealt := s.weapon_stats[Weapons.RECORD_SLOTS * Weapons.RECORD_SLOT_INTS]
	check_eq(dealt, s.fighters[2].josh, "only the other team's damage is the thrower's")
	var before := s.fighters[0].josh
	_wait(s, rules, HOLE[WeaponTable.C_PULL_FRAMES])
	check_eq(_count_shots(s, Weapons.SHOT_HOLE), 0, "it burst")
	check(s.fighters[0].josh >= before + HOLE[WeaponTable.C_DMG], "its burst takes its thrower too")
	check(s.fighters[1].josh > HOLE[WeaponTable.C_DMG], "and their teammate")


func test_standing_right_under_a_risen_hole_is_no_hiding_place() -> void:
	var rules := _rules()
	var s := _standing(rules, [-3000, 3000])
	_put_hole(s, 0, 0, HOLE[WeaponTable.C_PULL_FRAMES])
	_wait(s, rules, Weapons.HOLE_RISE_FRAMES) # risen: its middle about 3.5 m up, its core well above a head
	var f := s.fighters[1]
	f.pos_x = cm(30)
	f.pos_y = 0
	f.vel_x = 0
	f.vel_y = 0
	f.grounded = true
	_wait(s, rules, 40)
	check(f.pos_y > Fx.from_int(2), "lifted into it from under it")
	check(f.josh > 0, "and bitten")


func test_five_seconds_inside_a_hole_is_a_knock_out() -> void:
	var rules := _rules(true)
	var s := _standing(rules, [-3000, 100])
	_put_hole(s, 0, 0, HOLE[WeaponTable.C_PULL_FRAMES])
	_wait(s, rules, 270)
	check_eq(s.fighters[1].falls, 0, "still in after 4.5 s")
	check(s.fighters[1].josh >= 80, "about 20 a second")
	_wait(s, rules, 60)
	check_eq(s.fighters[1].falls, 1, "knocked out inside it, about 5 s in")
	check_eq(s.fighters[0].kos, 1, "credited to its thrower")


func test_a_runner_from_three_metres_is_caught_and_one_from_six_gets_away() -> void:
	var rules := _rules()
	var s := _standing(rules, [-3000, 300, -600])
	_put_hole(s, 0, 0, HOLE[WeaponTable.C_PULL_FRAMES])
	for i in 240:
		_step(s, rules, [0, Buttons.RIGHT, Buttons.LEFT])
	check_eq(s.fighters[1].josh, 0, "the pull is weak at first: the near one is holding out")
	for i in HOLE[WeaponTable.C_PULL_FRAMES] - 240 + 2:
		_step(s, rules, [0, Buttons.RIGHT, Buttons.LEFT])
	check_eq(_count_shots(s, Weapons.SHOT_HOLE), 0, "it burst")
	check(s.fighters[1].josh > HOLE[WeaponTable.C_DMG], "caught as it grew")
	check_eq(s.fighters[2].josh, 0, "from 6 m a run gets away")
	check(s.fighters[2].pos_x < Fx.from_int(-20), "far away")


func test_a_hole_never_pulls_anyone_through_the_floor() -> void:
	var rules := _rules()
	var s := _standing(rules, [-3000, 200, -400])
	_put_hole(s, 0, 0, HOLE[WeaponTable.C_PULL_FRAMES])
	s.fighters[2].pos_y = Fx.HALF
	s.fighters[2].grounded = false
	for i in HOLE[WeaponTable.C_PULL_FRAMES] + 2:
		_step(s, rules)
		if not check(s.fighters[1].pos_y >= 0 and s.fighters[2].pos_y >= 0, "frame %d: above the floor" % i):
			return


func test_only_one_black_hole_is_ever_on_the_stage() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 5000])
	_arm(s, 0, WeaponTable.BLACK_HOLE_BOMB)
	var other := _put_hole(s, 1, 5000, HOLE[WeaponTable.C_FUSE]) # someone else's, still flying
	s.props[other].grounded = false
	s.props[other].pos_x = Fx.from_int(50)
	s.props[other].pos_y = Fx.from_int(20)
	_step(s, rules, [Buttons.LIGHT])
	_wait(s, rules, HOLE[WeaponTable.C_S])
	check_eq(_count_shots(s, Weapons.SHOT_HOLE), 1, "it fizzled")
	check_eq([s.fighters[0].weapon, s.fighters[0].weapon_supply], [WeaponTable.BLACK_HOLE_BOMB, 1], "nothing spent")

	s.props[other].clear()
	_wait(s, rules, 60)
	_step(s, rules, [Buttons.LIGHT])
	_wait(s, rules, HOLE[WeaponTable.C_S])
	check_eq(_count_shots(s, Weapons.SHOT_HOLE), 1, "with none out, it goes")
	check(s.fighters[0].weapon == Weapons.NONE or s.fighters[0].weapon_supply == 0, "spent")


func test_the_cpu_runs_from_any_hole_its_own_too_and_dodges_when_the_pull_is_strong() -> void:
	var rules := _rules(false, PackedInt32Array([1, 1, 2]))
	var level := SparringBot.Level.HARD
	var own := _standing(rules, [-3000, 800, 4000])
	var slot := _put_hole(own, 1, 0, HOLE[WeaponTable.C_FUSE]) # its own, still flying
	own.props[slot].grounded = false
	own.props[slot].pos_y = Fx.from_int(2)
	check_eq(SparringBot.think(own, rules, 1, level), Buttons.RIGHT, "it runs from its own")

	var team := _standing(rules, [-3000, 800, 4000])
	_put_hole(team, 0, 0, HOLE[WeaponTable.C_PULL_FRAMES]) # its teammate's, just open
	check_eq(SparringBot.think(team, rules, 1, level), Buttons.RIGHT, "and its teammate's")

	var strong := _standing(rules, [-3000, 600, 4000])
	_put_hole(strong, 2, 0, HOLE[WeaponTable.C_PULL_FRAMES] / 4) # three quarters through
	check_eq(SparringBot.think(strong, rules, 1, level), Buttons.DODGE | Buttons.RIGHT, "no running out from 6 m: it dodges")
	var far := _standing(rules, [-3000, 1500, 4000])
	_put_hole(far, 2, 0, HOLE[WeaponTable.C_PULL_FRAMES] / 4)
	check_eq(SparringBot.think(far, rules, 1, level), Buttons.RIGHT, "from 15 m it runs")


# ---- Dark Energy ----

func _put_orb(s: GameState, slot: int, owner: int, x: int, y: int) -> void:
	var p := s.props[slot]
	p.clear()
	p.kind = Weapons.PROP_SHOT
	p.shot = Weapons.SHOT_ARROW
	p.weapon = WeaponTable.DARK_ENERGY
	p.owner = owner
	p.owner_clear = true
	p.pos_x = x
	p.pos_y = y
	p.vel_x = WeaponTable.ROWS[WeaponTable.DARK_ENERGY][WeaponTable.C_VX]


func test_dark_energy_cancels_a_black_hole_it_touches_with_no_burst() -> void:
	var rules := _rules()
	var s := _standing(rules, [-3000, 300])
	_put_hole(s, 1, 0, HOLE[WeaponTable.C_PULL_FRAMES])
	_wait(s, rules, 30)
	var hole := _find_shot(s, Weapons.SHOT_HOLE)
	_put_orb(s, 0, 0, cm(-150), _middle(s.props[hole]) - Fx.HALF)
	var josh := s.fighters[1].josh
	var i := 0
	while i < 20 and _count_shots(s, Weapons.SHOT_HOLE) > 0:
		_step(s, rules)
		i += 1
	check_eq(_count_shots(s, Weapons.SHOT_HOLE), 0, "cancelled")
	check_eq(_count_shots(s, Weapons.SHOT_ARROW), 0, "the orb is spent on it")
	_wait(s, rules, 5)
	check(s.fighters[1].josh - josh <= Weapons.HOLE_BITE_DAMAGE * 4, "no burst: at most the last bites")


func test_dark_energy_hits_harder_slows_and_pushes_a_crowd_apart() -> void:
	var orb := WeaponTable.ROWS[WeaponTable.DARK_ENERGY]
	check_eq([orb[WeaponTable.C_DMG], orb[WeaponTable.C_EFFECT], orb[WeaponTable.C_APART]], [16, WeaponTable.EFFECT_SLOW, 1], "its numbers")
	var rules := _rules()
	var s := _standing(rules, [-3000, -30, 30])
	_put_orb(s, 0, 0, 0, Fx.HALF)
	_step(s, rules)
	check_eq([s.fighters[1].josh, s.fighters[2].josh], [16, 16], "both hit")
	check(s.fighters[1].slow_frames > 0 and s.fighters[2].slow_frames > 0, "both slowed")
	_wait(s, rules, 20)
	check(s.fighters[1].pos_x < cm(-60), "the one behind its middle goes back")
	check(s.fighters[2].pos_x > cm(60), "the one ahead goes on")


# ---- The RPG ----

func _fire_rpg(s: GameState, rules: MatchRules) -> int:
	_arm(s, 0, WeaponTable.RPG)
	_step(s, rules, [Buttons.LIGHT])
	_wait(s, rules, WeaponTable.ROWS[WeaponTable.RPG][WeaponTable.C_S])
	var slot := _find_shot(s, Weapons.SHOT_MISSILE)
	check(slot >= 0, "it fired")
	return s.props[slot].target if slot >= 0 else -1


func test_the_rpg_locks_on_to_a_random_opponent_and_now_and_then_its_shooter() -> void:
	var rules := _rules()
	var picks := [0, 0, 0, 0]
	for seed in range(1, 241):
		var target := _fire_rpg(_standing(rules, [0, 600, -600], seed), rules)
		if not check(target >= 1 and target <= 3, "a fighter"):
			return
		picks[target] += 1
	check(picks[1] > 0, "its shooter, now and then")
	check(picks[1] * 4 < picks[2] and picks[1] * 4 < picks[3], "but rarely: %s" % str(picks))


func test_an_rpg_with_one_opponent_left_always_locks_on_to_them() -> void:
	var rules := _rules()
	for seed in range(1, 41):
		var s := _standing(rules, [0, -600], seed)
		var random := s.random_state
		check_eq(_fire_rpg(s, rules), 2, "the one left")
		check_eq(s.random_state, random, "nothing drawn from the stream")
	var alone := _standing(rules, [0])
	check_eq(_fire_rpg(alone, rules), 0, "nobody: it flies straight")
	var life: int = WeaponTable.ROWS[WeaponTable.RPG][WeaponTable.C_LIFE]
	_wait(alone, rules, life - 2)
	check_eq(_count_shots(alone, Weapons.SHOT_MISSILE), 1, "still flying")
	_wait(alone, rules, 2)
	check_eq(_count_shots(alone, Weapons.SHOT_MISSILE), 0, "and bursts at the end of its flight")


func _put_rocket(s: GameState, owner: int, target: int) -> Prop:
	var p := s.props[0]
	p.clear()
	p.kind = Weapons.PROP_SHOT
	p.shot = Weapons.SHOT_MISSILE
	p.weapon = WeaponTable.RPG
	p.owner = owner
	p.pos_x = cm(100)
	p.pos_y = Fx.ONE
	p.vel_x = WeaponTable.ROWS[WeaponTable.RPG][WeaponTable.C_VX]
	p.target = target
	return p


func test_a_locked_rpg_steers_only_at_its_target_even_its_own_shooter() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 500, 1500])
	var p := _put_rocket(s, 0, 3)
	var f := 0
	while f < 60 and s.fighters[2].josh == 0:
		s.fighters[1].pos_x = Fx.from_int(5)
		s.fighters[1].pos_y = Fx.from_int(4)
		s.fighters[1].vel_x = 0
		s.fighters[1].vel_y = 0
		s.fighters[1].grounded = false
		_step(s, rules)
		if p.kind == Weapons.PROP_SHOT and not check(p.vel_y <= 0, "it never climbs to the one overhead"):
			return
		f += 1
	check_eq(s.fighters[1].josh, 0, "the one overhead is untouched")
	check(s.fighters[2].josh > 0, "it reached its target")

	var back := _standing(rules, [0, 4000])
	var r := _put_rocket(back, 0, 1)
	var turned := false
	f = 0
	while f < WeaponTable.ROWS[WeaponTable.RPG][WeaponTable.C_LIFE] and back.fighters[0].josh == 0:
		_step(back, rules)
		turned = turned or (r.kind == Weapons.PROP_SHOT and r.vel_x < 0)
		f += 1
	check(turned, "it turned round")
	check(back.fighters[0].josh > 0, "and burst on its shooter")
	check_eq(back.fighters[1].josh, 0, "not the other")


# ---- Rollback ----

func test_rollback_through_an_open_hole_a_locked_rpg_and_a_cancel() -> void:
	var rules := _rules(true)
	var s := _standing(rules, [-400, 200, 600, -900], 7)
	_put_hole(s, 2, 0, HOLE[WeaponTable.C_PULL_FRAMES] - 30)
	var rocket := _put_rocket(s, 0, 4) # after fighter 3, 9 m to the left, from high above the others
	rocket.pos_x = -Fx.ONE
	rocket.pos_y = Fx.from_int(5)
	rocket.vel_x = -WeaponTable.ROWS[WeaponTable.RPG][WeaponTable.C_VX]
	_put_orb(s, 1, 3, Fx.from_int(-8), Fx.ratio(3, 2))
	var inputs := func(g: GameState) -> Array:
		return [Buttons.LIGHT if g.frame % 9 == 0 else Buttons.LEFT, Buttons.JUMP if g.frame % 7 == 0 else Buttons.RIGHT,
			SparringBot.think(g, rules, 2, SparringBot.Level.HARD), SparringBot.think(g, rules, 3, SparringBot.Level.HARD)]
	var saved := s.clone()
	var sums := []
	var held := false
	var locked := false
	for i in 120:
		_step(s, rules, inputs.call(s))
		sums.append(s.checksum())
		held = held or s.fighters[1].pos_y > Fx.ONE
		for q in s.props:
			locked = locked or (q.kind == Weapons.PROP_SHOT and q.target > 0)
	check(held, "someone was held in the hole")
	check(locked, "the rocket was locked on")
	check_eq(_count_shots(s, Weapons.SHOT_HOLE), 0, "the orb cancelled it (its fuse had 330 frames to go)")
	var replay := s.clone()
	replay.copy_from(saved)
	for i in 120:
		_step(replay, rules, inputs.call(replay))
		if not check_eq(replay.checksum(), sums[i], "the replay %d frames after the save" % (i + 1)):
			return

	# The lock is in the checksum and the copy.
	var a := _standing(rules, [0, 500])
	_put_rocket(a, 0, 2)
	var b := a.clone()
	check_eq(b.props[0].target, 2, "copied")
	b.props[0].target = 1
	check(a.checksum() != b.checksum(), "in the checksum")
