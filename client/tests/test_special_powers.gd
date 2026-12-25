extends TestCase
## Special powers v1 in the GDScript sim (docs/design/special-powers-v1.md): the strongmen's grab,
## lift, carry and throw. Each mirrors a test in tests/Rangbaazi.Sim.Tests/SpecialPowerTests.cs.

const GRAB := Fighter.Action.GRAB
const HELD := Fighter.Action.HELD
const IDLE := Fighter.Action.IDLE
const HITSTUN := Fighter.Action.HITSTUN
const STUNNED := Fighter.Action.STUNNED
const THROW := Buttons.DROP_WEAPON
const VEER := Powers.PRESS
const DEWASHISH := Powers.HAMMER


static func cm(v: int) -> int:
	return Fx.ratio(v, 100)


func _wide() -> StageDefinition:
	return load("res://tests/test_weapon_rules.gd").wide()


func _arena() -> StageDefinition:
	return load("res://tests/test_weapon_rules.gd").arena()


## Fists only on the 1 km floor, Guts off, fighter 0 with this power.
func _rules(power := VEER, others := PackedInt32Array()) -> MatchRules:
	var rules := MatchRules.new()
	rules.stage = _wide()
	rules.guts = false
	var powers := PackedInt32Array([power])
	powers.append_array(others)
	rules.powers = powers
	return rules


## Fighters standing at these x positions (cm), fighter 0 facing right and the rest left.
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


func _step(s: GameState, rules: MatchRules, buttons := []) -> void:
	var inputs := PackedInt32Array()
	inputs.resize(s.fighters.size())
	for i in buttons.size():
		inputs[i] = buttons[i]
	Simulation.advance(s, rules, inputs)


func _wait(s: GameState, rules: MatchRules, frames: int) -> void:
	for i in frames:
		_step(s, rules)


## Fighter 0 presses Throw and the reach runs to the frame the grab connects (or 12 frames pass).
func _grab(s: GameState, rules: MatchRules) -> void:
	_step(s, rules, [THROW])
	for i in 12:
		if s.fighters[0].holding != 0:
			return
		_step(s, rules)


## From the connect to the first carry frame (the hit-stop, then the lift).
func _to_carry(s: GameState, rules: MatchRules) -> void:
	for i in 40:
		if s.fighters[0].grab_phase == Powers.PHASE_CARRY:
			return
		_step(s, rules)


## Fighter 0 presses Throw in the carry and the throw runs to its release frame.
func _throw(s: GameState, rules: MatchRules, held := 0) -> void:
	_step(s, rules, [THROW | held])
	_wait(s, rules, Powers.RELEASE_FRAME)


## A grab, the lift, and a throw pressed on the first carry frame, to the release.
func _grab_and_throw(s: GameState, rules: MatchRules) -> void:
	_grab(s, rules)
	_to_carry(s, rules)
	_throw(s, rules)


# ---- Who has it, and the button ----

func test_only_a_fighter_with_a_power_grabs() -> void:
	var rules := _rules(Powers.NONE)
	var s := _standing(rules, [0, 100])
	_step(s, rules, [THROW])
	check_eq(s.fighters[0].action, IDLE, "no power: Throw in empty hands does nothing")
	check(not rules.has_powers(), "all 0 is no powers")
	rules = _rules(VEER)
	s = _standing(rules, [0, 100])
	_step(s, rules, [THROW])
	check_eq([s.fighters[0].action, s.fighters[0].grab_phase, s.fighters[0].action_frame], [GRAB, Powers.PHASE_REACH, 0], "the reach starts")
	_step(s, rules, [0, THROW])
	check_eq(s.fighters[1].action, IDLE, "the other fighter has none")
	check_eq(rules.power_of(5), Powers.NONE, "past the list: none")


func test_the_grab_starts_on_the_ground_with_the_cooldown_over_and_free_hands() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 500])
	s.fighters[0].grounded = false
	s.fighters[0].pos_y = cm(300)
	_step(s, rules, [THROW])
	check_eq(s.fighters[0].action, IDLE, "not in the air")
	s = _standing(rules, [0, 500])
	s.fighters[0].power_cooldown = 2
	_step(s, rules, [THROW])
	check_eq(s.fighters[0].action, IDLE, "not on the cooldown")
	s = _standing(rules, [0, 500])
	s.fighters[0].bucket_frames = 50
	_step(s, rules, [THROW])
	check_eq(s.fighters[0].action, IDLE, "not blind under a bucket")
	s = _standing(rules, [0, 500])
	s.fighters[0].stuck_frames = 50
	s.fighters[0].stuck_weapon = WeaponTable.BADMINTON_RACKET
	s.fighters[0].stuck_to = 2
	check(Simulation.hands_tied(s.fighters[0]), "the shuttle ties the hands")
	_step(s, rules, [THROW])
	check_eq(s.fighters[0].action, IDLE, "not with tied hands")
	s = _standing(rules, [0, 500])
	_step(s, rules, [THROW]) # held from the frame before: not a fresh press
	_wait(s, rules, 250)
	check_eq(s.fighters[0].power_cooldown, 0, "the cooldown is over")
	s.fighters[0].previous_buttons = THROW
	_step(s, rules, [THROW])
	check_eq(s.fighters[0].action, IDLE, "only a fresh press")


func test_an_armed_strongman_throws_the_weapon_instead() -> void:
	var rules := _rules()
	rules.weapons = true
	var s := _standing(rules, [0, 100])
	s.fighters[0].weapon = WeaponTable.BELAN
	s.fighters[0].weapon_supply = 5
	_step(s, rules, [THROW])
	check_eq([s.fighters[0].action, s.fighters[0].move], [Fighter.Action.ATTACK, MoveData.Id.WEAPON_THROW], "the weapon is thrown, as before")
	check_eq(s.fighters[0].grab_phase, 0, "no grab")


# ---- The reach ----

func test_the_grab_box_reaches_1_7_m_on_frames_10_and_11_only() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 160])
	_step(s, rules, [THROW])
	_wait(s, rules, 9)
	check_eq([s.fighters[0].action_frame, s.fighters[0].holding], [9, 0], "nothing before frame 10")
	_step(s, rules)
	check_eq([s.fighters[0].holding, s.fighters[1].held_by, s.fighters[1].action], [2, 1, HELD], "caught at 1.6 m on frame 10")
	check_eq([s.fighters[0].grab_phase, s.fighters[0].action_frame], [Powers.PHASE_LIFT, 0], "the lift starts on the connect")
	check_eq([s.fighters[0].hit_stop, s.fighters[1].hit_stop], [4, 4], "both freeze 4 frames")
	check_eq(s.fighters[1].josh, 0, "a grab does no damage")

	s = _standing(rules, [0, 180])
	_grab(s, rules)
	check_eq(s.fighters[0].holding, 0, "missed at 1.8 m")

	# Stepping in after frame 10 has passed: frame 11 still catches; after 11, nothing does.
	s = _standing(rules, [0, 500])
	_step(s, rules, [THROW])
	_wait(s, rules, 10)
	s.fighters[1].pos_x = cm(100)
	_step(s, rules)
	check_eq([s.fighters[0].holding, s.fighters[0].grab_phase], [2, Powers.PHASE_LIFT], "caught on frame 11")
	s = _standing(rules, [0, 500])
	_step(s, rules, [THROW])
	_wait(s, rules, 11)
	s.fighters[1].pos_x = cm(100)
	_wait(s, rules, 5)
	check_eq([s.fighters[0].holding, s.fighters[0].action], [0, GRAB], "frame 12 on: the box is gone")

	# Behind the thrower, above the box and below it: missed.
	s = _standing(rules, [0, -100])
	_grab(s, rules)
	check_eq(s.fighters[0].holding, 0, "nobody behind is caught")
	s = _standing(rules, [0, 100])
	s.fighters[1].pos_y = cm(170)
	s.fighters[1].grounded = false
	s.fighters[1].vel_y = 0
	_step(s, rules, [THROW])
	for i in 10:
		s.fighters[1].pos_y = cm(170) # kept there, clear of the box's top at 1.6 m
		s.fighters[1].vel_y = 0
		_step(s, rules)
	check_eq(s.fighters[0].holding, 0, "nobody above the box is caught")


func test_a_miss_runs_36_frames_and_starts_the_3_s_cooldown() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 500])
	_step(s, rules, [THROW])
	_wait(s, rules, 35)
	check_eq([s.fighters[0].action, s.fighters[0].action_frame, s.fighters[0].power_cooldown], [GRAB, 35, 0], "still reaching on frame 35")
	_step(s, rules)
	check_eq([s.fighters[0].action, s.fighters[0].grab_phase, s.fighters[0].power_cooldown], [IDLE, 0, 180], "over on frame 36, the cooldown starts")
	_step(s, rules, [THROW])
	check_eq(s.fighters[0].action, IDLE, "nothing on the cooldown")
	_wait(s, rules, 178)
	check_eq(s.fighters[0].power_cooldown, 1, "counting down")
	_step(s, rules)
	_step(s, rules, [THROW])
	check_eq(s.fighters[0].action, GRAB, "ready again after 3 s")


func test_a_reach_locks_steering_and_can_be_hit() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 300])
	_step(s, rules, [THROW])
	_step(s, rules, [Buttons.RIGHT | Buttons.JUMP])
	check_eq([s.fighters[0].vel_x, s.fighters[0].grounded, s.fighters[0].action], [0, true, GRAB], "no walking or jumping in the reach")
	# Fighter 1 walks in and jabs the reaching thrower: the grab is over and the cooldown starts.
	s.fighters[1].pos_x = cm(100)
	_step(s, rules, [0, Buttons.LIGHT])
	_wait(s, rules, 4)
	check_eq([s.fighters[0].action, s.fighters[0].josh], [HITSTUN, 6], "jabbed out of the reach")
	check_eq([s.fighters[0].grab_phase, s.fighters[0].power_cooldown, s.fighters[0].holding], [0, 180, 0], "the grab ended: cooldown")


# ---- Who can be grabbed ----

func _try(rules: MatchRules, prepare: Callable) -> GameState:
	var s := _standing(rules, [0, 100])
	prepare.call(s)
	_grab(s, rules)
	return s


func test_who_cannot_be_grabbed() -> void:
	var team := _rules()
	team.teams = PackedInt32Array([1, 1])
	check_eq(_try(team, func(_s): pass).fighters[0].holding, 0, "a teammate")
	var rules := _rules()
	check_eq(_try(rules, func(s): s.fighters[1].armor_frames = 100).fighters[0].holding, 0, "a fighter in Guts armor")
	check_eq(_try(rules, func(s): s.fighters[1].grab_immune = 100).fighters[0].holding, 0, "a fighter who just left someone's hands")
	check_eq(_try(rules, func(s): s.fighters[1].action = Fighter.Action.RESPAWNING).fighters[0].holding, 0, "a fighter waiting to respawn")
	check_eq(_try(rules, func(s): s.fighters[1].action = Fighter.Action.ELIMINATED).fighters[0].holding, 0, "a fighter who is out")
	var rider := func(s: GameState) -> void:
		s.fighters[1].stuck_frames = 100
		s.fighters[1].stuck_weapon = WeaponTable.BOWLING_BALL
		s.fighters[1].stuck_to = -1
	check_eq(_try(rules, rider).fighters[0].holding, 0, "a fighter riding a ball")

	# A dodge's intangible frames: the grab just misses, with no parry stun.
	var s := _standing(rules, [0, 100])
	_step(s, rules, [THROW])
	_wait(s, rules, 7)
	_step(s, rules, [0, Buttons.DODGE])
	_wait(s, rules, 4)
	check_eq([s.fighters[0].holding, s.fighters[0].action, s.fighters[0].action_frame], [0, GRAB, 12], "a dodging fighter is missed, and the reach goes on")
	check_eq(s.fighters[1].action, Fighter.Action.DODGE, "still dodging")


func test_one_already_held_or_carrying_cannot_be_grabbed() -> void:
	var rules := _rules(VEER, PackedInt32Array([0, VEER]))
	var s := _standing(rules, [0, 100, 250])
	_grab(s, rules)
	check_eq(s.fighters[0].holding, 2, "fighter 0 holds fighter 1")
	_to_carry(s, rules)
	# Fighter 2 reaches at both: the held one overhead and the carrier in front of it.
	s.fighters[2].pos_x = cm(100)
	s.fighters[2].facing = -1
	_step(s, rules, [0, 0, THROW])
	_wait(s, rules, 12)
	check_eq([s.fighters[2].holding, s.fighters[2].action], [0, GRAB], "neither can be grabbed")
	check_eq([s.fighters[0].holding, s.fighters[1].held_by], [2, 1], "the pair is untouched")


func test_who_can_be_grabbed() -> void:
	var rules := _rules()
	var stunned := func(s: GameState) -> void:
		s.fighters[1].action = STUNNED
		s.fighters[1].hitstun_frames = 100
		s.fighters[1].stun_weapon = WeaponTable.ANVIL
	var s := _try(rules, stunned)
	check_eq([s.fighters[0].holding, s.fighters[1].action, s.fighters[1].stun_weapon, s.fighters[1].hitstun_frames], [2, HELD, 0, 0], "a stunned fighter, whose stun ends")
	var rooted := func(st: GameState) -> void:
		st.fighters[1].root_frames = 100
		st.fighters[1].stun_weapon = WeaponTable.NET
	s = _try(rules, rooted)
	check_eq([s.fighters[0].holding, s.fighters[1].root_frames, s.fighters[1].stun_weapon], [2, 0, 0], "a rooted fighter, whose root ends")
	var statuses := func(st: GameState) -> void:
		st.fighters[1].dot_frames = 100
		st.fighters[1].dot_by = 1
		st.fighters[1].dot_weapon = WeaponTable.BLOW_DARTS
		st.fighters[1].slow_frames = 100
		st.fighters[1].mark_frames = 100
		st.fighters[1].bucket_frames = 100
	s = _try(rules, statuses)
	var v := s.fighters[1]
	check_eq(s.fighters[0].holding, 2, "a poisoned, slowed, marked, bucketed fighter")
	check(v.dot_frames > 0 and v.slow_frames > 0 and v.mark_frames > 0 and v.bucket_frames > 0, "poison, slow, mark and a bucket stay on")
	var glued := func(st: GameState) -> void:
		st.fighters[1].stuck_frames = 100
		st.fighters[1].stuck_weapon = WeaponTable.GLUE_GUN
		st.fighters[1].stuck_to = 1
	s = _try(rules, glued)
	check_eq([s.fighters[0].holding, s.fighters[1].stuck_to, s.fighters[1].stuck_weapon], [2, 0, 0], "a glued fighter, whose strand ends")
	var airborne := func(st: GameState) -> void:
		st.fighters[1].pos_y = cm(150)
		st.fighters[1].grounded = false
	check_eq(_try(rules, airborne).fighters[0].holding, 2, "a fighter in the air")
	var attacking := func(st: GameState) -> void:
		st.fighters[1].action = Fighter.Action.ATTACK
		st.fighters[1].move = MoveData.Id.NEUTRAL_HEAVY
		st.fighters[1].facing = 1 # swinging the other way
	s = _try(rules, attacking)
	check_eq([s.fighters[0].holding, s.fighters[1].action, s.fighters[1].move], [2, HELD, MoveData.Id.NONE], "an attacking fighter, whose attack ends")


func test_a_grab_beats_a_guard() -> void:
	var rules := _rules()
	rules.weapons = true
	var s := _standing(rules, [0, 100])
	s.fighters[1].weapon = WeaponTable.PARAT
	s.fighters[1].weapon_supply = 5
	_step(s, rules, [THROW, Buttons.LIGHT])
	for i in 12:
		if s.fighters[0].holding != 0:
			break
		if i == 8:
			check(Simulation.guarding(s.fighters[1]), "the tray is up")
		_step(s, rules, [0, Buttons.LIGHT])
	check_eq([s.fighters[0].holding, s.fighters[1].action], [2, HELD], "the Parat's guard does not stop a grab")
	check_eq([s.fighters[1].weapon, s.fighters[1].weapon_supply], [WeaponTable.PARAT, 5], "and costs the guard nothing")


func test_of_two_strongmen_the_lower_index_wins() -> void:
	var rules := _rules(VEER, PackedInt32Array([DEWASHISH]))
	var s := _standing(rules, [0, 100])
	_step(s, rules, [THROW, THROW])
	_wait(s, rules, 10)
	check_eq([s.fighters[0].holding, s.fighters[1].held_by, s.fighters[1].holding], [2, 1, 0], "fighter 0 caught fighter 1, who caught nobody")
	check_eq([s.fighters[1].action, s.fighters[1].grab_phase, s.fighters[1].power_cooldown], [HELD, 0, 180], "the loser's own grab is over, on cooldown")


# ---- The lift, the carry and the grip ----

func test_the_lift_moves_the_held_fighter_overhead_in_20_frames() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 100])
	s.fighters[1].josh = 30
	_grab(s, rules)
	var v := s.fighters[1]
	check_eq([v.pos_x, v.pos_y, v.grounded, v.grip_frames], [Fx.ratio(3, 2), 0, false, 120], "frame 0: 1.5 m ahead at the feet; the grip is 90 + Josh")
	_wait(s, rules, 4)
	check_eq([s.fighters[0].action_frame, v.pos_x, v.grip_frames], [0, Fx.ratio(3, 2), 120], "nothing moves or counts in the hit-stop")
	_wait(s, rules, 10)
	check_eq([s.fighters[0].action_frame, v.pos_x, v.pos_y], [10, Fx.ratio(3, 2) * 10 / 20, Fx.ratio(13, 5) * 10 / 20], "frame 10: half way")
	check_eq(v.grip_frames, 110, "the grip counts down 1 a frame")
	_wait(s, rules, 10)
	check_eq([s.fighters[0].grab_phase, s.fighters[0].action_frame, v.pos_x, v.pos_y], [Powers.PHASE_CARRY, 0, 0, Fx.ratio(13, 5)], "frame 20: overhead, the carry starts")
	check_eq([v.vel_x, v.vel_y, v.action, v.grip_frames], [0, 0, HELD, 100], "held still; 70 + Josh left at the carry")
	check_eq([v.last_hit_by, v.last_hit_timer], [1, rules.ko_credit_frames], "the thrower holds the KO credit")


func test_the_carry_walks_at_60_percent_and_cannot_jump_dodge_or_pick_up() -> void:
	var rules := _rules()
	rules.weapons = true
	var s := _standing(rules, [0, 100])
	_grab(s, rules)
	_to_carry(s, rules)
	var f := s.fighters[0]
	var speed := rules.tuning.run_speed * 60 / 100
	_wait(s, rules, 1)
	for i in 10:
		_step(s, rules, [Buttons.RIGHT | Buttons.JUMP])
	check_eq([f.vel_x, f.grounded, f.action, f.facing], [speed, true, GRAB, 1], "60 % of the run speed, and no jump")
	check_eq(s.fighters[1].pos_x, f.pos_x, "the held fighter goes along overhead")
	_step(s, rules, [Buttons.RIGHT | Buttons.DODGE])
	check_eq([f.action, f.dodge_cooldown], [GRAB, 0], "no dodge")
	_step(s, rules, [Buttons.LEFT])
	check_eq(f.facing, -1, "it can turn")
	_wait(s, rules, 10)
	check_eq(f.vel_x, 0, "and stops")
	f.slow_frames = 50
	for i in 12:
		_step(s, rules, [Buttons.RIGHT])
	check_eq(f.vel_x, speed / 2, "slowed: half again")
	f.slow_frames = 0
	f.root_frames = 50
	for i in 12:
		_step(s, rules, [Buttons.RIGHT])
	check_eq(f.vel_x, 0, "rooted: it stands")
	f.root_frames = 0
	# A loose weapon at its feet, and one where the held fighter is: neither is picked up.
	for k in 2:
		var p := s.props[k]
		p.clear()
		p.kind = Weapons.PROP_ITEM
		p.weapon = WeaponTable.BELAN
		p.supply = 5
		p.owner = -1
		p.pos_x = f.pos_x
		p.pos_y = 0 if k == 0 else s.fighters[1].pos_y
		p.grounded = k == 0
	_step(s, rules)
	check_eq([f.weapon, s.fighters[1].weapon], [Weapons.NONE, Weapons.NONE], "nothing is picked up mid-grab")


func test_mashing_counts_only_in_the_carry() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 100])
	_grab(s, rules)
	var v := s.fighters[1]
	_wait(s, rules, 4)
	# A fresh press on every frame of the lift: nothing but the 1 a frame.
	for i in 19:
		_step(s, rules, [0, Buttons.LIGHT if i % 2 == 0 else Buttons.HEAVY])
	check_eq([s.fighters[0].grab_phase, s.fighters[0].action_frame, v.grip_frames], [Powers.PHASE_LIFT, 19, 71], "the lift is closed to mashing")
	_step(s, rules)
	check_eq([s.fighters[0].grab_phase, v.grip_frames], [Powers.PHASE_CARRY, 70], "70 left when the carry starts")
	_step(s, rules, [0, Buttons.LIGHT])
	check_eq(v.grip_frames, 70 - 1 - 12, "a fresh press in the carry takes 12 off")
	_step(s, rules, [0, Buttons.LIGHT])
	check_eq(v.grip_frames, 70 - 2 - 12, "a held button is no press")
	_step(s, rules, [0, Buttons.LIGHT | Buttons.HEAVY | Buttons.JUMP])
	check_eq(v.grip_frames, 70 - 3 - 24, "several buttons on one frame count once")
	_step(s, rules, [0, Buttons.DODGE])
	check_eq(v.grip_frames, 70 - 4 - 24, "only Light, Heavy and Jump mash")
	# The throw starts: the grip stops.
	_step(s, rules, [THROW])
	var left := v.grip_frames
	_step(s, rules, [0, Buttons.LIGHT])
	_step(s, rules, [0, Buttons.HEAVY])
	check_eq([s.fighters[0].grab_phase, v.grip_frames], [Powers.PHASE_THROW, left], "a throw that has begun always comes out")


func test_a_limp_fighter_is_carried_70_frames_and_one_at_99_for_169() -> void:
	for josh: int in [0, 60, 99]:
		var rules := _rules()
		var s := _standing(rules, [0, 100])
		s.fighters[1].josh = josh
		_grab(s, rules)
		_to_carry(s, rules)
		var frames := 0
		while s.fighters[0].holding != 0 and frames < 400:
			_step(s, rules)
			frames += 1
		check_eq(frames, 70 + josh, "the carry on a limp fighter at %d" % josh)


func test_breaking_free_hops_the_held_fighter_and_stuns_the_thrower() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 100])
	_grab(s, rules)
	_to_carry(s, rules)
	var f := s.fighters[0]
	var v := s.fighters[1]
	var frames := 0
	while f.holding != 0 and frames < 100:
		_step(s, rules, [0, Buttons.LIGHT if frames % 2 == 0 else Buttons.NONE]) # a press every other frame
		frames += 1
	check_eq(frames, 10, "70 frames of grip, 14 gone every two frames: free on the 10th")
	check_eq([v.action, v.vel_x, v.vel_y, v.grounded], [IDLE, 0, Fx.ratio(3, 20), false], "a small hop")
	check_eq([v.held_by, v.grip_frames, v.grab_immune, v.air_jumps_left], [0, 0, 90, rules.tuning.air_jumps], "free, and not to be grabbed for 1.5 s")
	check_eq([f.action, f.hitstun_frames, f.stun_weapon, f.grab_phase, f.power_cooldown], [STUNNED, 24, 0, 0, 180], "the thrower is stunned 24 frames; cooldown")
	_wait(s, rules, 24)
	check_eq(f.action, IDLE, "then free again")
	check_eq(v.pos_y > 0 or v.grounded, true, "the hop comes down on the floor")


func test_a_throw_pressed_in_the_lift_always_comes_out_against_a_masher() -> void:
	for power: int in [VEER, DEWASHISH]:
		var rules := _rules(power)
		var s := _standing(rules, [0, 100])
		_grab(s, rules)
		var f := s.fighters[0]
		var v := s.fighters[1]
		var mash := [Buttons.LIGHT, Buttons.HEAVY, Buttons.JUMP]
		var pressed_at := -1
		var released := false
		for i in 60:
			# The held fighter rolls three buttons: a fresh press on every frame from the connect.
			var throw_now := f.grab_phase == Powers.PHASE_LIFT and f.action_frame == 5 and pressed_at < 0
			if throw_now:
				pressed_at = i
			_step(s, rules, [THROW if throw_now else 0, mash[i % 3]])
			if v.thrown_by == 1:
				released = true
				break
			check(f.grab_phase != Powers.PHASE_CARRY, "the throw starts the frame the lift ends: no carry frame to mash in")
		check(released, "power %d: thrown although they mashed from the connect" % power)
		check_eq([f.action, f.grab_phase, f.action_frame], [GRAB, Powers.PHASE_THROW, 12], "released on frame 12 of the throw")


# ---- The throw ----

func _check_release(power: int, ahead: int, up: int, damage: int, stun: int, stun_div: int) -> void:
	var rules := _rules(power)
	var s := _standing(rules, [0, 100])
	s.fighters[1].josh = 30
	_grab(s, rules)
	_to_carry(s, rules)
	_step(s, rules, [THROW])
	_wait(s, rules, 11)
	var f := s.fighters[0]
	var v := s.fighters[1]
	check_eq([f.action_frame, v.action, v.pos_y, v.josh], [11, HELD, Fx.ratio(13, 5), 30], "frame 11: still overhead")
	_step(s, rules)
	var josh := 30 + damage
	var kb: int = Powers.THROW_BASE[power] + Powers.THROW_GROWTH[power] * josh
	check_eq([v.pos_x, v.pos_y], [f.pos_x + ahead, up], "power %d: released ahead of the thrower" % power)
	check_eq([v.josh, v.hit_count, v.hit_stop], [josh, 1, 0], "the throw's damage, a soft hit")
	check_eq([v.vel_x, v.vel_y], [Fx.mul(kb, Powers.THROW_X[power]), Fx.mul(kb, Powers.THROW_Y[power])], "launched by the throw's numbers")
	check_eq([v.action, v.hitstun_frames, v.thrown_by, v.grounded], [HITSTUN, stun + josh / stun_div, 1, false], "tumbling, thrown by fighter 1")
	check_eq([v.held_by, v.grip_frames, v.grab_immune, f.holding], [0, 0, 90, 0], "out of the hands")
	check_eq([v.last_hit_by, v.last_hit_weapon], [1, Weapons.NONE], "credited to the thrower, with fists")
	check_eq(Simulation.damage_dealt(s, 0), damage, "and in the thrower's record")
	check_eq([f.action, f.grab_phase, f.power_cooldown], [GRAB, Powers.PHASE_THROW, 0], "the follow-through goes on")
	_wait(s, rules, 21)
	check_eq([f.action, f.action_frame], [GRAB, 33], "22 frames of follow-through")
	_step(s, rules)
	check_eq([f.action, f.grab_phase, f.power_cooldown], [IDLE, 0, 180], "34 frames in all, then the cooldown")
	# The tumble: thrown_by lasts as long as the hitstun.
	var tumbling := 0
	var probe := _standing(rules, [0, 100])
	probe.fighters[1].josh = 30
	_grab_and_throw(probe, rules)
	while probe.fighters[1].thrown_by != 0 and tumbling < 200:
		_step(probe, rules)
		tumbling += 1
	check_eq(tumbling, stun + josh / stun_div, "thrown_by clears when the hitstun ends")
	check_eq(probe.fighters[1].action, IDLE, "and they can act")


func test_veers_press_releases_flat_on_frame_12() -> void:
	_check_release(VEER, Fx.ratio(11, 4), Fx.ratio(4, 5), 8, Powers.THROW_STUN[VEER], Powers.THROW_STUN_DIV[VEER])
	check_eq([Powers.THROW_X[VEER], Powers.THROW_Y[VEER]], [Fx.ratio(9659, 10000), Fx.ratio(2588, 10000)], "15 degrees")


func test_dewashishs_hammer_releases_high_on_frame_12() -> void:
	_check_release(DEWASHISH, Fx.from_int(2), Fx.ratio(7, 2), 12, Powers.THROW_STUN[DEWASHISH], Powers.THROW_STUN_DIV[DEWASHISH])
	check_eq([Powers.THROW_X[DEWASHISH], Powers.THROW_Y[DEWASHISH]], [Fx.ratio(4226, 10000), Fx.ratio(9063, 10000)], "65 degrees")


func test_a_direction_held_on_the_throw_press_turns_the_thrower_first() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 100])
	_grab(s, rules)
	_to_carry(s, rules)
	_throw(s, rules, Buttons.LEFT)
	check_eq(s.fighters[0].facing, -1, "turned")
	check(s.fighters[1].vel_x < 0 and s.fighters[1].pos_x < s.fighters[0].pos_x, "thrown the way it turned")
	# Light and Heavy throw too.
	for button: int in [Buttons.LIGHT, Buttons.HEAVY]:
		s = _standing(rules, [0, 100])
		_grab(s, rules)
		_to_carry(s, rules)
		_step(s, rules, [button])
		check_eq(s.fighters[0].grab_phase, Powers.PHASE_THROW, "an attack button throws")


func test_the_release_point_is_clamped_to_the_platform_and_the_blast_zone() -> void:
	var rules := _rules()
	rules.stage = _arena() # a 32 m floor, the blast lines 1.2 m past its ends
	var s := _standing(rules, [1500, 1590])
	_grab_and_throw(s, rules)
	check_eq(s.fighters[1].pos_x, Fx.from_int(16), "never past the end of the platform (2.75 m ahead of 15 m is 17.75 m)")
	check(rules.stage.blast_zone.contains(s.fighters[1].pos_x, s.fighters[1].pos_y), "inside the blast zone: no KO by placement")
	check_eq(s.fighters[1].action, HITSTUN, "thrown, not knocked out")

	# A floor that runs to within 0.2 m of the blast line: half a metre is kept.
	var tight := StageDefinition.new()
	tight.id = "test-tight"
	tight.platforms = [FxRect.new(Fx.from_int(-16), Fx.from_int(-2), Fx.from_int(16), 0)]
	tight.spawn_x = PackedInt64Array([0, 0])
	tight.spawn_y = PackedInt64Array([0, 0])
	tight.blast_zone = FxRect.new(Fx.ratio(-81, 5), Fx.from_int(-10), Fx.ratio(81, 5), Fx.from_int(3))
	rules.stage = tight
	s = _standing(rules, [1500, 1590])
	_grab(s, rules)
	check_eq(s.fighters[1].pos_x, Fx.ratio(81, 5) - Fx.HALF, "held: never nearer than 0.5 m to the blast line")
	_to_carry(s, rules)
	check_eq(s.fighters[1].pos_y, Fx.from_int(3) - Fx.HALF, "nor to its top")
	_throw(s, rules)
	check_eq(s.fighters[1].pos_x, Fx.ratio(81, 5) - Fx.HALF, "released: the same")
	check_eq(s.fighters[1].action, HITSTUN, "thrown, not knocked out by the placing")


func test_a_wall_in_the_way_releases_straight_above() -> void:
	var rules := _rules()
	rules.weapons = true
	var s := _standing(rules, [0, 100])
	_grab(s, rules)
	_to_carry(s, rules)
	var p := s.props[s.props.size() - 1]
	p.clear()
	p.kind = Weapons.PROP_SHOT
	p.shot = Weapons.SHOT_WALL
	p.weapon = WeaponTable.MATKA
	p.owner = 1
	p.owner_clear = true
	p.pos_x = cm(150)
	p.pos_y = 0
	p.grounded = true
	p.timer = 1000
	_throw(s, rules)
	check_eq([s.fighters[1].pos_x, s.fighters[1].pos_y], [s.fighters[0].pos_x, Fx.ratio(4, 5)], "released above the thrower, not through the wall")
	check(s.fighters[1].vel_x > 0, "and still launched")
	# A wall between the two stops the grab itself.
	s = _standing(rules, [0, 100])
	var q := s.props[s.props.size() - 1]
	q.copy_from(p)
	q.pos_x = cm(50)
	_grab(s, rules)
	check_eq(s.fighters[0].holding, 0, "nobody is grabbed through a wall")


func test_rage_scales_the_throws_damage_not_its_launch() -> void:
	var rules := _rules()
	rules.rage_percent = 50
	rules.rage_josh = 100
	var s := _standing(rules, [0, 100])
	s.fighters[0].josh = 100
	_grab_and_throw(s, rules)
	var v := s.fighters[1]
	check_eq(v.josh, 12, "8 at full rage is 12")
	var kb: int = Powers.THROW_BASE[VEER] + Powers.THROW_GROWTH[VEER] * 12
	check_eq(v.vel_x, Fx.mul(kb, Powers.THROW_X[VEER]), "the launch only knows the Josh")


func test_a_throw_at_8_health_knocks_out_in_the_hands_with_credit() -> void:
	var rules := _rules().with_health()
	rules.guts = false
	var s := _standing(rules, [0, 100])
	s.fighters[1].josh = 92
	_grab_and_throw(s, rules)
	check_eq([s.fighters[1].action, s.fighters[1].falls, s.fighters[0].kos], [Fighter.Action.RESPAWNING, 1, 1], "knocked out by the throw, the thrower's KO")
	check_eq(Simulation.weapon_stat(s, 0, Weapons.NONE, 1), 1, "a KO with fists in the record")
	check_eq([s.fighters[1].thrown_by, s.fighters[1].held_by, s.fighters[1].grab_immune], [0, 0, 0], "a KO clears the power's fields")
	check_eq([s.fighters[0].action, s.fighters[0].holding], [GRAB, 0], "the thrower follows through")


func test_a_throw_off_the_edge_is_the_throwers_ko() -> void:
	var rules := _rules()
	rules.stage = _arena()
	var s := _standing(rules, [1400, 1490])
	s.fighters[1].josh = 80
	_grab_and_throw(s, rules)
	for i in 300:
		if not s.fighters[1].is_active():
			break
		_step(s, rules)
	check_eq([s.fighters[1].is_active(), s.fighters[1].falls, s.fighters[0].kos], [false, 1, 1], "rung out, and credited")


func test_a_thrown_fighter_cannot_be_grabbed_again_for_90_frames() -> void:
	var rules := _rules(DEWASHISH)
	var s := _standing(rules, [0, 100])
	_grab_and_throw(s, rules)
	var v := s.fighters[1]
	check_eq(v.grab_immune, 90, "immune from the release")
	_wait(s, rules, 30)
	check_eq(v.grab_immune, 60, "counting down")
	_wait(s, rules, 60)
	check_eq(v.grab_immune, 0, "over")


# ---- When it goes wrong ----

## Fighter 0 carries fighter 1; fighter 2 stands 2.4 m in front, facing them.
func _carried(rules: MatchRules) -> GameState:
	var s := _standing(rules, [0, 100, 5000])
	_grab(s, rules)
	_to_carry(s, rules)
	return s


func test_a_hit_on_the_thrower_drops_the_held_fighter() -> void:
	var rules := _rules(VEER, PackedInt32Array([0, 0]))
	var s := _carried(rules)
	s.fighters[2].pos_x = cm(100)
	_step(s, rules, [0, 0, Buttons.LIGHT])
	_wait(s, rules, 4)
	var f := s.fighters[0]
	var v := s.fighters[1]
	check_eq([f.action, f.josh, f.holding, f.grab_phase, f.power_cooldown], [HITSTUN, 6, 0, 0, 180], "jabbed: the grab is over")
	check_eq([v.action, v.held_by, v.grab_immune, v.grounded], [IDLE, 0, 90, false], "dropped, idle where they were")
	check(f.vel_x != 0, "the thrower takes the jab's knockback")
	check_eq([v.vel_x, v.vel_y], [0, 0], "the held fighter takes none of it: they drop where they were")
	check_eq(v.air_jumps_left, rules.tuning.air_jumps, "jumps given back")


func test_a_rescue_does_not_launch_the_rescued() -> void:
	# The held fighter's teammate hits a badly hurt thrower with a side heavy, near the floor's end.
	# The knockback is the thrower's alone: the rescued fighter just drops, whatever the thrower's damage.
	var rules := _rules(VEER, PackedInt32Array([0, 0]))
	rules.stage = _arena()
	rules.teams = PackedInt32Array([1, 2, 2])
	var s := _standing(rules, [1300, 1400, -1000])
	_grab(s, rules)
	_to_carry(s, rules)
	s.fighters[0].josh = 95
	var rescuer := s.fighters[2]
	rescuer.pos_x = cm(1190)
	rescuer.facing = 1
	_step(s, rules, [0, 0, Buttons.HEAVY | Buttons.RIGHT])
	var f := s.fighters[0]
	var v := s.fighters[1]
	for i in 40:
		if f.holding == 0:
			break
		_step(s, rules)
	check_eq([f.action, f.holding], [HITSTUN, 0], "the thrower is launched out of the grab")
	check(f.vel_x > Fx.ratio(3, 10), "hard: they were at 95")
	check_eq([v.action, v.held_by, v.vel_x, v.vel_y, v.josh], [IDLE, 0, 0, 0, 0], "the rescued fighter drops in place, unhurt")
	_wait(s, rules, 120)
	check_eq([v.is_active(), v.falls, v.grounded], [true, 0, true], "and lands on the floor")


func test_a_hit_on_the_held_fighter_knocks_them_out_of_the_hands() -> void:
	# Anyone who is not their ally can: here the thrower's own teammate.
	var rules := _rules(VEER, PackedInt32Array([0, 0]))
	rules.teams = PackedInt32Array([1, 2, 1])
	var s := _standing(rules, [0, 100, 240])
	_grab(s, rules)
	_step(s, rules, [0, 0, Buttons.LIGHT])
	_wait(s, rules, 4)
	var f := s.fighters[0]
	var v := s.fighters[1]
	check_eq([v.action, v.josh, v.last_hit_by], [HITSTUN, 6, 3], "jabbed out of the hands: an ordinary hit, the hitter's credit")
	check(v.vel_x < 0, "launched away from the hitter")
	_wait(s, rules, 10) # the jab's hit-stop, then the next grab pass
	check_eq([f.action, f.holding, f.grab_phase, f.power_cooldown > 0], [IDLE, 0, 0, true], "the thrower goes idle; cooldown")
	check_eq([v.held_by, v.grip_frames, v.grab_immune > 0], [0, 0, true], "the link is cleared")


func test_a_stun_weapon_on_a_held_fighter_is_an_ordinary_hit() -> void:
	var rules := _rules(VEER, PackedInt32Array([0, 0]))
	rules.weapons = true
	var s := _standing(rules, [0, 100, 240])
	s.fighters[2].weapon = WeaponTable.TASER
	s.fighters[2].weapon_supply = 5
	_grab(s, rules)
	_step(s, rules, [0, 0, Buttons.LIGHT])
	_wait(s, rules, WeaponTable.ROWS[WeaponTable.TASER][WeaponTable.C_S])
	var v := s.fighters[1]
	check_eq([v.action, v.stun_weapon, v.root_frames], [HITSTUN, 0, 0], "no stun takes on a held fighter: knocked out of the hands instead")
	check(v.josh > 0 and v.vel_x < 0, "hit and launched")


func test_an_armored_held_fighter_stays_in_the_hands_and_is_still_thrown() -> void:
	var rules := _rules(VEER, PackedInt32Array([0, 0]))
	var s := _standing(rules, [0, 100, 240])
	_grab(s, rules)
	var f := s.fighters[0]
	var v := s.fighters[1]
	v.armor_frames = 200 # Guts armor comes on in the hands
	_step(s, rules, [0, 0, Buttons.LIGHT])
	_wait(s, rules, 4)
	check_eq([v.action, v.josh, v.held_by, f.holding], [HELD, 6, 1, 2], "the jab adds Josh and does not knock them out of the hands")
	_to_carry(s, rules)
	_throw(s, rules)
	var kb: int = Powers.THROW_BASE[VEER] + Powers.THROW_GROWTH[VEER] * 14
	check_eq([v.josh, v.vel_x, v.vel_y], [14, Fx.mul(kb, Powers.THROW_X[VEER]), Fx.mul(kb, Powers.THROW_Y[VEER])], "still thrown, with the damage as Josh")
	check_eq([v.action, v.hitstun_frames, v.thrown_by, v.held_by], [IDLE, 0, 0, 0], "but with no hitstun: they can act at once")


func test_leaving_the_ground_drops_the_held_fighter() -> void:
	var rules := _rules()
	rules.stage = _arena()
	var s := _standing(rules, [1580, 1500])
	s.fighters[0].facing = -1
	s.fighters[1].facing = 1
	_grab(s, rules)
	_to_carry(s, rules)
	var f := s.fighters[0]
	var v := s.fighters[1]
	var frames := 0
	while f.holding != 0 and frames < 60:
		_step(s, rules, [Buttons.RIGHT])
		frames += 1
	check(f.pos_x > Fx.from_int(16) and not f.grounded, "walked off the end of the floor")
	check_eq([f.action, f.holding, f.power_cooldown], [IDLE, 0, 180], "the grab is over")
	check_eq([v.action, v.held_by, v.grab_immune], [IDLE, 0, 90], "dropped")
	check_eq(v.vel_x, f.vel_x, "with the thrower's speed")


func test_a_stunned_thrower_drops_and_a_rooted_one_still_throws() -> void:
	var rules := _rules()
	var s := _carried(rules)
	s.fighters[0].action = STUNNED
	s.fighters[0].hitstun_frames = 30
	_step(s, rules)
	check_eq([s.fighters[1].action, s.fighters[0].holding, s.fighters[0].grab_phase, s.fighters[0].power_cooldown], [IDLE, 0, 0, 180], "a stun drops the held fighter")
	s = _carried(rules)
	s.fighters[0].root_frames = 100
	s.fighters[0].slow_frames = 100
	s.fighters[0].dot_frames = 100
	s.fighters[0].dot_weapon = WeaponTable.BLOW_DARTS
	s.fighters[0].mark_frames = 100
	_wait(s, rules, 5)
	check_eq([s.fighters[0].action, s.fighters[0].holding], [GRAB, 2], "a root, slow, poison or mark does not")
	_throw(s, rules)
	check_eq(s.fighters[1].thrown_by, 1, "a rooted thrower still throws")


func test_poison_on_either_breaks_nothing() -> void:
	var rules := _rules()
	var s := _carried(rules)
	for i in 2:
		s.fighters[i].dot_frames = 60
		s.fighters[i].dot_by = 3
		s.fighters[i].dot_weapon = WeaponTable.BLOW_DARTS
	_wait(s, rules, 40)
	check(s.fighters[0].josh > 0 and s.fighters[1].josh > 0, "both took poison")
	check_eq([s.fighters[0].action, s.fighters[0].holding, s.fighters[1].action], [GRAB, 2, HELD], "and the carry goes on")
	check_eq(s.fighters[1].last_hit_by, 1, "the thrower keeps the KO credit")


func test_the_held_fighter_keeps_their_weapon_and_cannot_use_it() -> void:
	var rules := _rules()
	rules.weapons = true
	var s := _standing(rules, [0, 100])
	s.fighters[1].weapon = WeaponTable.BELAN
	s.fighters[1].weapon_supply = 5
	_grab(s, rules)
	_wait(s, rules, 10)
	_step(s, rules, [0, Buttons.LIGHT])
	_step(s, rules, [0, THROW])
	_step(s, rules, [0, Buttons.DODGE | Buttons.JUMP])
	var v := s.fighters[1]
	check_eq([v.action, v.weapon, v.weapon_supply, v.dodge_cooldown], [HELD, WeaponTable.BELAN, 5, 0], "held: no attack, throw, dodge or jump; the weapon is kept")


func test_a_ko_of_either_ends_the_grab() -> void:
	var rules := _rules()
	rules.stage = _arena()
	var s := _carried(rules)
	s.fighters[0].pos_y = Fx.from_int(-30) # the thrower is knocked out
	_step(s, rules)
	check_eq([s.fighters[0].action, s.fighters[0].holding, s.fighters[0].grab_phase, s.fighters[0].power_cooldown], [Fighter.Action.RESPAWNING, 0, 0, 0], "a KO clears the thrower's fields")
	_step(s, rules)
	var v := s.fighters[1]
	check_eq([v.action, v.held_by, v.grip_frames, v.grab_immune, v.vel_x, v.vel_y < 0], [IDLE, 0, 0, 89, 0, true], "the held fighter is let go, and falls")

	rules = _rules().with_health()
	rules.guts = false
	s = _carried(rules)
	s.fighters[1].josh = 99
	s.fighters[1].dot_frames = 200
	s.fighters[1].dot_by = 3
	s.fighters[1].dot_weapon = WeaponTable.BLOW_DARTS
	for i in 120:
		if not s.fighters[1].is_active():
			break
		_step(s, rules)
	check_eq([s.fighters[1].action, s.fighters[1].held_by, s.fighters[0].kos], [Fighter.Action.RESPAWNING, 0, 1], "poisoned out in the hands: the thrower's KO")
	_step(s, rules)
	check_eq([s.fighters[0].action, s.fighters[0].holding, s.fighters[0].power_cooldown], [IDLE, 0, 180], "the thrower goes idle; cooldown")


func _hazard_stage(kind: int) -> StageDefinition:
	var stage := StageDefinition.new()
	stage.id = "test-hazard"
	stage.platforms = [FxRect.new(Fx.from_int(-500), Fx.from_int(-2), Fx.from_int(500), 0)]
	stage.spawn_x = PackedInt64Array([0, 0])
	stage.spawn_y = PackedInt64Array([0, 0])
	stage.blast_zone = FxRect.new(Fx.from_int(-1000), Fx.from_int(-100), Fx.from_int(1000), Fx.from_int(1000))
	stage.hazard_kinds = PackedInt32Array([kind])
	stage.hazard_zones = [FxRect.new(Fx.from_int(-3), 0, Fx.from_int(3), Fx.from_int(6))]
	stage.hazard_dirs = PackedInt32Array([1])
	return stage


func test_hazards_and_a_carried_pair() -> void:
	# A pusher moves the thrower, and the held fighter follows without being pushed twice.
	var rules := _rules()
	rules.stage = _hazard_stage(Hazards.PUSH)
	rules.hazards = true
	var s := _carried(rules)
	s.frame = Hazards.ACTIVE_AT
	var at := s.fighters[0].pos_x
	_wait(s, rules, 10)
	check_eq(s.fighters[0].pos_x, at + Hazards.PUSH_SPEED * 10, "the pusher carries the thrower")
	check_eq([s.fighters[1].pos_x, s.fighters[1].action], [s.fighters[0].pos_x - Hazards.PUSH_SPEED, HELD],
		"the held fighter is not pushed: they follow the thrower (placed before this frame's push)")

	# A launch pad under the thrower sends it up: off the ground, so the held fighter is dropped.
	rules = _rules()
	rules.stage = _hazard_stage(Hazards.LAUNCH)
	rules.hazards = true
	s = _carried(rules)
	s.frame = Hazards.ACTIVE_AT
	_wait(s, rules, 2)
	check_eq([s.fighters[0].grounded, s.fighters[0].action, s.fighters[0].holding, s.fighters[0].power_cooldown > 0], [false, IDLE, 0, true], "launched: the grab is over")
	check_eq([s.fighters[1].action, s.fighters[1].held_by], [IDLE, 0], "dropped")

	# A hitter hits either: here both, so the pair breaks.
	rules = _rules()
	rules.stage = _hazard_stage(Hazards.HIT)
	rules.hazards = true
	s = _carried(rules)
	s.frame = Hazards.ACTIVE_AT
	_wait(s, rules, 2)
	check_eq([s.fighters[0].action, s.fighters[1].action], [HITSTUN, HITSTUN], "struck out of the grab")
	check_eq([s.fighters[0].holding, s.fighters[1].held_by], [0, 0], "the links are cleared")


func test_the_ring_hurts_both_and_a_held_ring_out_is_the_throwers_ko() -> void:
	var rules := MatchRules.battle_royale(_arena(), 2, PackedInt32Array(), PackedInt32Array(), PackedInt32Array([VEER, 0]))
	rules.guts = false
	rules.weapons = false
	rules.hazards = false
	rules.respawn_shield = 0
	rules.ring_hold_frames = 0
	rules.ring_close_frames = 1
	rules.ring_min_half = Fx.from_int(2)
	var s := _standing(rules, [1000, 1100])
	s.frame = 10
	s.fighters[1].josh = 90
	_grab(s, rules)
	_to_carry(s, rules)
	check(s.fighters[0].josh > 0 and s.fighters[1].josh > 90, "outside the ring both take its damage")
	for i in 200:
		if not s.fighters[1].is_active():
			break
		_step(s, rules)
	check_eq([s.fighters[1].is_active(), s.fighters[0].kos], [false, 1], "the held fighter is rung out in the hands: the thrower's KO")


func _boomerang_back(s: GameState, owner: int) -> Prop:
	var who := s.fighters[owner]
	var p := s.props[0]
	p.clear()
	p.kind = Weapons.PROP_SHOT
	p.shot = Weapons.SHOT_BOOMERANG
	p.weapon = WeaponTable.BOOMERANG
	p.supply = 3
	p.owner = owner
	p.owner_clear = true
	p.timer = 1 # on its way back
	p.pos_x = who.pos_x
	p.pos_y = who.pos_y + Fx.ratio(4, 5)
	return p


func test_a_boomerang_does_not_come_back_into_a_grabbing_or_held_hand() -> void:
	var rules := _rules(VEER, PackedInt32Array([0]))
	rules.weapons = true
	# The setup is a real catch: an idle thrower takes it back.
	var s := _standing(rules, [0, 100])
	_boomerang_back(s, 0)
	_step(s, rules)
	check_eq(s.fighters[0].weapon, WeaponTable.BOOMERANG, "idle: back into the hand")
	# In the reach, the lift and the carry it flies past the strongman.
	s = _standing(rules, [0, 100])
	_step(s, rules, [THROW])
	_boomerang_back(s, 0)
	_step(s, rules)
	check_eq([s.fighters[0].action, s.fighters[0].weapon], [GRAB, Weapons.NONE], "reaching: not caught")
	s = _carried(rules)
	_boomerang_back(s, 0)
	_step(s, rules)
	check_eq([s.fighters[0].holding, s.fighters[0].weapon], [2, Weapons.NONE], "carrying: not caught")
	# And past its thrower while they are held.
	s = _carried(rules)
	_boomerang_back(s, 1)
	_step(s, rules)
	check_eq([s.fighters[1].action, s.fighters[1].weapon], [HELD, Weapons.NONE], "held: not caught")


# ---- Fighters, duels and the state ----

func test_a_fighters_power_follows_its_moves_piece() -> void:
	check_eq([Powers.for_fighter("veer"), Powers.for_fighter("dewashish"), Powers.for_fighter("shahn"), Powers.for_fighter("")],
		[VEER, DEWASHISH, Powers.NONE, Powers.NONE], "the two strongmen")
	check_eq(Powers.for_fighter("mix.shahn.shahn.shahn.veer.Tank"), VEER, "a mixed fighter with Veer's moves has the press")
	check_eq(Powers.for_fighter("mix.akmal.veer.veer.dewashish."), DEWASHISH, "one with Dewashish's moves the hammer, whatever its name")
	check_eq(Powers.for_fighter("mix.veer.veer.veer.shahn.Veer"), Powers.NONE, "Veer's head, hands and feet alone bring nothing")
	check_eq(Powers.for_fighter("mix.veer"), Powers.NONE, "a broken id has none")
	check_eq(ArtLibrary.moves_of("mix.shahn.shahn.shahn.veer.Tank"), "veer", "ArtLibrary.moves_of gives the moves piece")
	check_eq(ArtLibrary.moves_of("dewashish"), "dewashish", "or the fighter itself")


func test_a_duels_rules_have_no_powers() -> void:
	var relay := FakeRelay.new(1)
	var session := OnlineSession.new("", "POWR", 2, func(): return relay.socket("POWR"))
	check(not session.rules.has_powers(), "1v1 online duels have no powers in v1")
	check_eq(NetProtocol.VERSION, 2, "and the duel protocol is unchanged")
	check_eq(Simulation.SIM_VERSION, 16, "the sim version")


func test_powers_are_part_of_the_rules_fingerprint() -> void:
	var plain := MatchRules.room(StageDefinition.by_id("rooftops"), 10)
	var with_powers := MatchRules.room(StageDefinition.by_id("rooftops"), 10, PackedInt32Array(), PackedInt32Array(), PackedInt32Array([VEER, 0]))
	check_eq(with_powers.power_of(0), VEER, "room rules take the powers")
	var odd := MatchRules.new()
	odd.powers = PackedInt32Array([3, -1, 200, DEWASHISH])
	check_eq([odd.power_of(0), odd.power_of(1), odd.power_of(2), odd.power_of(3), odd.power_of(4)],
		[Powers.NONE, Powers.NONE, Powers.NONE, DEWASHISH, Powers.NONE], "a number that is no power is none")
	check(plain.fingerprint() != with_powers.fingerprint(), "powers are in the fingerprint")
	check_eq(MatchRules.battle_royale(StageDefinition.by_id("rooftops"), 2, PackedInt32Array(), PackedInt32Array(), PackedInt32Array([0, DEWASHISH])).power_of(1),
		DEWASHISH, "a battle royale's too")


func test_a_match_without_powers_never_runs_the_grab() -> void:
	# Stale values of the new fields are left alone when nobody has a power: nothing reads them.
	var rules := _rules(Powers.NONE)
	var s := _standing(rules, [0, 100])
	s.fighters[0].power_cooldown = 0
	for i in 40:
		_step(s, rules, [THROW if i % 2 == 0 else 0, 0])
	check_eq([s.fighters[0].action, s.fighters[0].grab_phase, s.fighters[1].held_by], [IDLE, 0, 0], "Throw in empty hands still does nothing")


# ---- Determinism and rollback ----

## A whole grab scripted by frame: fighter 0 (the thrower) and fighter 1 (who mashes in the carry).
func _script(frame: int) -> Array:
	var a := 0
	var b := 0
	if frame == 2:
		a = THROW
	elif frame >= 40 and frame < 60:
		a = Buttons.RIGHT
	elif frame == 62:
		a = THROW | Buttons.LEFT
	if frame >= 30 and frame < 70 and frame % 12 == 0:
		b = Buttons.LIGHT
	if frame > 80:
		b = Buttons.LEFT | (Buttons.JUMP if frame % 20 == 0 else 0)
	return [a, b, Buttons.LIGHT if frame % 7 == 0 else Buttons.RIGHT]


func _run_script(rules: MatchRules, s: GameState, from: int, to: int) -> PackedInt64Array:
	var sums := PackedInt64Array()
	for frame in range(from, to):
		_step(s, rules, _script(frame))
		sums.append(s.checksum())
	return sums


func _scripted_rules() -> MatchRules:
	var rules := MatchRules.room(_arena(), 10, PackedInt32Array(), PackedInt32Array(), PackedInt32Array([DEWASHISH, 0, VEER]))
	return rules


func _scripted_state(rules: MatchRules) -> GameState:
	var s := _standing(rules, [0, 100, 600])
	s.prop_timer = 200
	return s


func test_the_same_inputs_give_the_same_checksums_through_a_whole_grab() -> void:
	var rules := _scripted_rules()
	var first := _scripted_state(rules)
	var seen := [false, false, false, false]
	var sums := PackedInt64Array()
	for frame in 240:
		_step(first, rules, _script(frame))
		sums.append(first.checksum())
		var f := first.fighters[0]
		var v := first.fighters[1]
		seen[0] = seen[0] or f.grab_phase == Powers.PHASE_LIFT
		seen[1] = seen[1] or (f.grab_phase == Powers.PHASE_CARRY and v.grip_frames < 60)
		seen[2] = seen[2] or v.thrown_by == 1
		seen[3] = seen[3] or (seen[2] and v.grounded)
	check_eq(seen, [true, true, true, true], "the script plays a lift, a mashed carry, a throw and a landing")
	check(sums == _run_script(rules, _scripted_state(rules), 0, 240), "the same inputs twice give the same checksum on every frame")


func test_rollback_through_a_grab_replays_the_same_checksums() -> void:
	var rules := _scripted_rules()
	var s := _scripted_state(rules)
	var sums := PackedInt64Array()
	var saves := {}
	var release := -1
	for frame in 240:
		# Saved before the reach, in the lift, in mid-carry and on the frame before the release.
		if frame == 0 or frame == 20 or frame == 50:
			saves[frame] = s.clone()
		if release < 0 and s.fighters[0].grab_phase == Powers.PHASE_THROW and s.fighters[0].action_frame == Powers.RELEASE_FRAME - 1:
			release = frame
			saves[frame] = s.clone()
		_step(s, rules, _script(frame))
		sums.append(s.checksum())
	check(release > 50, "the script reaches a release")
	check_eq(s.fighters[1].thrown_by + s.fighters[1].held_by, 0, "and the grab is long over at the end")
	for from: int in saves:
		var again := GameState.new(3, 0)
		again.copy_from(saves[from])
		var replay := _run_script(rules, again, from, 240)
		check(replay == sums.slice(from), "restored at frame %d and rerun: the same checksum every frame" % from)
		# And a prediction that went wrong first: different buttons for a while, then the restore.
		var wrong := GameState.new(3, 0)
		wrong.copy_from(saves[from])
		for i in 15:
			_step(wrong, rules, [Buttons.LEFT | Buttons.LIGHT, Buttons.HEAVY | Buttons.JUMP, THROW])
		wrong.copy_from(saves[from])
		check(_run_script(rules, wrong, from, 240) == sums.slice(from), "rolled back at frame %d after a wrong prediction" % from)


# ---- The CPU ----

func test_the_cpu_grabs_carries_to_the_edge_and_throws() -> void:
	var rules := _rules()
	rules.stage = _arena()
	var s := _standing(rules, [400, 500])
	s.fighters[1].josh = 60
	var grabbed := false
	var carried := false
	var thrown_at := 0
	var inputs := PackedInt32Array([0, 0])
	for i in 1200:
		inputs[0] = SparringBot.think(s, rules, 0, SparringBot.Level.HARD)
		inputs[1] = 0
		var f := s.fighters[0]
		if f.grab_phase == Powers.PHASE_CARRY and (inputs[0] & THROW) != 0:
			thrown_at = f.pos_x
			check((inputs[0] & Buttons.RIGHT) != 0, "it throws outward, towards the nearer end")
		Simulation.advance(s, rules, inputs)
		grabbed = grabbed or f.holding != 0
		carried = carried or (f.grab_phase == Powers.PHASE_CARRY and f.vel_x > 0)
		if s.fighters[1].thrown_by == 1:
			break
	check(grabbed, "the bot grabs a hurt opponent")
	check(carried, "walks them towards the nearer end")
	check_eq(s.fighters[1].thrown_by, 1, "and throws them")
	check(thrown_at >= Fx.from_int(16) - SparringBot.CARRY_THROW_WITHIN[VEER] - Fx.ONE, "from within its throwing distance of the end")
	check(s.fighters[0].pos_x <= Fx.from_int(16) - SparringBot.CARRY_STOP, "without walking off")


func test_the_cpu_grabs_more_often_near_an_edge() -> void:
	# A fresh opponent: grabbed near the floor's end, never in the middle of a wide floor.
	var rules := _rules()
	var s := _standing(rules, [0, 100])
	var presses := 0
	for frame in 200:
		s.frame = frame
		if (SparringBot.think(s, rules, 0, SparringBot.Level.HARD) & THROW) != 0:
			presses += 1
	check_eq(presses, 0, "in the middle a fresh opponent is punched, not grabbed")
	rules.stage = _arena()
	s = _standing(rules, [1200, 1300])
	for frame in 200:
		s.frame = frame
		if (SparringBot.think(s, rules, 0, SparringBot.Level.HARD) & THROW) != 0:
			presses += 1
	check(presses > 20, "within 8 m of the end it grabs (%d of 200 frames)" % presses)
	# No power, a weapon in hand, the cooldown, or an opponent who can't be grabbed: never.
	var none := _rules(Powers.NONE)
	none.stage = _arena()
	var blocked := 0
	for frame in 200:
		s.frame = frame
		if (SparringBot.think(s, none, 0, SparringBot.Level.HARD) & THROW) != 0:
			blocked += 1
		s.fighters[0].power_cooldown = 5
		if (SparringBot.think(s, rules, 0, SparringBot.Level.HARD) & THROW) != 0:
			blocked += 1
		s.fighters[0].power_cooldown = 0
		s.fighters[1].grab_immune = 5
		if (SparringBot.think(s, rules, 0, SparringBot.Level.HARD) & THROW) != 0:
			blocked += 1
		s.fighters[1].grab_immune = 0
	check_eq(blocked, 0, "never without the power, on the cooldown, or at someone who can't be grabbed")


func test_the_cpu_mashes_when_held_only_in_the_carry() -> void:
	var expected := [20, 12, 8]
	for level: int in [SparringBot.Level.EASY, SparringBot.Level.NORMAL, SparringBot.Level.HARD]:
		var rules := _rules()
		var s := _standing(rules, [0, 100])
		_grab(s, rules)
		var lift_presses := 0
		while s.fighters[0].grab_phase == Powers.PHASE_LIFT:
			var b := SparringBot.think(s, rules, 1, level)
			lift_presses += 1 if b != 0 else 0
			_step(s, rules, [0, b])
		check_eq(lift_presses, 0, "nothing in the lift")
		var presses := 0
		var frames := 0
		while s.fighters[0].holding != 0 and frames < 200:
			var b := SparringBot.think(s, rules, 1, level)
			check(b == 0 or b == Buttons.LIGHT, "only Light")
			if b != 0:
				presses += 1
				check_eq((s.frame + 1) % expected[level], 0, "on its beat")
			_step(s, rules, [0, b])
			frames += 1
		check(presses >= 2 and frames < 70, "level %d: it mashes out early (%d presses, %d frames)" % [level, presses, frames])
		check_eq(s.fighters[0].action, STUNNED, "and stuns the thrower")
		# The thrower's own think never changes the state.
		var before := s.checksum()
		SparringBot.think(s, rules, 0, level)
		check_eq(s.checksum(), before, "think is pure")
