extends TestCase
## Owner pass v2, batch 4, in the GDScript sim (combat spec v0.4, section 14d): stuck to someone or
## something (Fighter.stuck_frames, stuck_weapon, stuck_to). The Badminton shuttle that ties the
## hands for 2 s but leaves the feet and the head free; the Glue Gun that glues its target to the
## nearest one or two opponents, who drag each other; the Bowling Ball that scoops whoever it rolls
## into up to ride on it and flings them off, and its road roller (the throw button, hidden row 110)
## that flattens everyone in its path. Each mirrors a test in
## tests/Rangbaazi.Sim.Tests/OwnerPassV2StuckTests.cs.


static var RACKET: PackedInt64Array:
	get:
		return WeaponTable.ROWS[WeaponTable.BADMINTON_RACKET]
static var GLUE: PackedInt64Array:
	get:
		return WeaponTable.ROWS[WeaponTable.GLUE_GUN]
static var BALL: PackedInt64Array:
	get:
		return WeaponTable.ROWS[WeaponTable.BOWLING_BALL]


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


func _find_shot(s: GameState, kind: int) -> int:
	for i in s.props.size():
		if s.props[i].kind == Weapons.PROP_SHOT and s.props[i].shot == kind:
			return i
	return -1


## A glue blob of owner's, about to burst on the fighter standing at x.
func _put_glue(s: GameState, owner: int, x: int) -> void:
	var p := s.props[s.props.size() - 1]
	p.clear()
	p.kind = Weapons.PROP_SHOT
	p.shot = Weapons.SHOT_BOMB
	p.weapon = WeaponTable.GLUE_GUN
	p.owner = owner
	p.owner_clear = true
	p.pos_x = cm(x)
	p.pos_y = Fx.ONE
	p.timer = GLUE[WeaponTable.C_FUSE]


## A rolling bowling ball of owner's at x, rolling right, in the given slot (the last by default).
func _put_ball(s: GameState, owner: int, x: int, slot := -1) -> int:
	if slot < 0:
		slot = s.props.size() - 1
	var p := s.props[slot]
	p.clear()
	p.kind = Weapons.PROP_SHOT
	p.shot = Weapons.SHOT_ROLL
	p.weapon = WeaponTable.BOWLING_BALL
	p.owner = owner
	p.owner_clear = true
	p.pos_x = cm(x)
	p.vel_x = BALL[WeaponTable.C_VX]
	p.grounded = true
	return slot


func _tie(f: Fighter, by: int) -> void:
	f.stuck_frames = RACKET[WeaponTable.C_EFFECT_N]
	f.stuck_weapon = WeaponTable.BADMINTON_RACKET
	f.stuck_to = by + 1


# ---- The Badminton shuttle ----

func test_a_racket_hit_sticks_the_shuttle_on_for_two_seconds() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 100])
	_arm(s, 0, WeaponTable.BADMINTON_RACKET)
	_step(s, rules, [Buttons.LIGHT])
	var frames := 0
	while s.fighters[1].hit_count == 0 and frames < 30:
		_step(s, rules)
		frames += 1
	var t := s.fighters[1]
	check_eq(t.hit_count, 1, "hit")
	check_eq([t.stuck_weapon, t.stuck_to], [WeaponTable.BADMINTON_RACKET, 1], "the shuttle, put on by fighter 1")
	check_eq(t.stuck_frames, RACKET[WeaponTable.C_EFFECT_N], "for its effectN")
	check_eq(RACKET[WeaponTable.C_EFFECT_N], 120, "2 s")
	check(Simulation.hands_tied(t), "hands tied")
	check_eq(t.josh, RACKET[WeaponTable.C_DMG], "and the hit's own damage")
	_wait(s, rules, RACKET[WeaponTable.C_EFFECT_N] + 20) # it counts down out of hit-stop
	check(not Simulation.hands_tied(t), "free again")
	check(t.stuck_frames < 0, "then nothing sticks for a while")
	check_eq([t.stuck_weapon, t.stuck_to], [0, 0], "cleared")


func test_tied_hands_cant_attack_throw_or_pick_up_but_can_move_jump_and_headbutt() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 500])
	_arm(s, 0, WeaponTable.UZI)
	_tie(s.fighters[0], 1)
	var f := s.fighters[0]
	_step(s, rules, [Buttons.LIGHT])
	check_eq(f.action, Fighter.Action.IDLE, "no shot")
	_step(s, rules, [0])
	_step(s, rules, [Buttons.DROP_WEAPON])
	check_eq([f.action, f.weapon], [Fighter.Action.IDLE, WeaponTable.UZI], "no throw")
	_step(s, rules, [0])
	_step(s, rules, [Buttons.HEAVY])
	check_eq([f.action, f.move], [Fighter.Action.ATTACK, MoveData.Id.UP_HEAVY], "the headbutt")
	check_eq(f.weapon, WeaponTable.UZI, "still holding it")
	_wait(s, rules, 60)
	for i in 20:
		_step(s, rules, [Buttons.RIGHT])
	check(f.vel_x > 0, "feet still work")
	_step(s, rules, [Buttons.JUMP])
	check(not f.grounded, "and jumps")

	var p := _standing(rules, [0, 500])
	_tie(p.fighters[0], 1)
	var item := p.props[0]
	item.kind = Weapons.PROP_ITEM
	item.weapon = WeaponTable.TALWAR
	item.supply = 5
	item.owner = -1
	item.grounded = true
	_wait(p, rules, 5)
	check_eq(p.fighters[0].weapon, Weapons.NONE, "no pickup")
	check_eq(p.props[0].kind, Weapons.PROP_ITEM, "the item stays there")
	_wait(p, rules, RACKET[WeaponTable.C_EFFECT_N])
	check_eq(p.fighters[0].weapon, WeaponTable.TALWAR, "hands free again: picked up")


func test_a_shuttle_never_sticks_on_someone_already_stuck_or_just_freed() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 100])
	_arm(s, 0, WeaponTable.BADMINTON_RACKET)
	s.fighters[1].stuck_frames = -30
	_step(s, rules, [Buttons.LIGHT])
	var frames := 0
	while s.fighters[1].hit_count == 0 and frames < 30:
		_step(s, rules)
		frames += 1
	check_eq(s.fighters[1].hit_count, 1, "hit")
	check_eq(s.fighters[1].stuck_weapon, 0, "nothing stuck")
	check(s.fighters[1].stuck_frames < 0, "still counting up")


# ---- The Glue Gun ----

func test_glue_sticks_its_target_to_the_two_nearest_opponents_who_drag_each_other() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 300, 400, 500, 900])
	_arm(s, 0, WeaponTable.GLUE_GUN)
	_step(s, rules, [Buttons.LIGHT])
	var frames := 0
	while s.fighters[1].stuck_frames <= 0 and frames < 40:
		_step(s, rules)
		frames += 1
	check_eq([s.fighters[1].stuck_weapon, s.fighters[1].stuck_to], [WeaponTable.GLUE_GUN, 3], "to the nearest, fighter 2")
	check_eq([s.fighters[2].stuck_weapon, s.fighters[2].stuck_to], [WeaponTable.GLUE_GUN, 2], "the others to the target")
	check_eq([s.fighters[3].stuck_weapon, s.fighters[3].stuck_to], [WeaponTable.GLUE_GUN, 2], "both of them")
	check_eq(s.fighters[4].stuck_frames, 0, "6 m away: free")
	check_eq(s.fighters[0].stuck_frames, 0, "the shooter: free")
	for i in range(1, 4):
		check(s.fighters[i].slow_frames > 0, "fighter %d is slowed" % i)
	var x1 := s.fighters[1].pos_x
	for i in 60:
		_step(s, rules, [0, 0, 0, Buttons.RIGHT])
		if not check(absi(s.fighters[3].pos_x - s.fighters[1].pos_x) <= Weapons.GLUE_ROPE + cm(1), "frame %d" % i):
			return
	check(s.fighters[1].pos_x > x1 + Fx.ONE, "the target is dragged")
	check(absi(s.fighters[2].pos_x - s.fighters[1].pos_x) <= Weapons.GLUE_ROPE + cm(1), "and stays by their own partner")
	_wait(s, rules, GLUE[WeaponTable.C_EFFECT_N])
	for i in range(1, 4):
		check(s.fighters[i].stuck_frames < 0, "fighter %d is free" % i)


func test_glue_catches_only_opponents_and_alone_it_only_slows() -> void:
	var rules := _rules(false, PackedInt32Array([1, 2, 1]))
	var s := _standing(rules, [0, 500, 600])
	_put_glue(s, 0, 500)
	_step(s, rules)
	check_eq(s.fighters[1].hit_count, 1, "hit")
	check_eq(s.fighters[1].stuck_frames, 0, "the only one near is the shooter's teammate: not glued")
	check_eq(s.fighters[2].stuck_frames, 0, "nor the teammate")
	check_eq(s.fighters[1].slow_frames, GLUE[WeaponTable.C_EFFECT_N], "but slowed")
	check_eq(s.fighters[1].josh, 1, "soft: the glue's 1 damage")
	check_eq(s.fighters[1].action, Fighter.Action.IDLE, "no knockback")


func test_a_strand_snaps_when_the_partner_is_knocked_out() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 500, 600])
	_put_glue(s, 0, 500)
	_step(s, rules)
	check_eq(s.fighters[1].stuck_to, 3, "glued to fighter 3")
	s.fighters[2].pos_y = Fx.from_int(-200)
	_step(s, rules)
	check(not s.fighters[2].is_active(), "knocked out")
	check_eq(s.fighters[2].stuck_frames, 0, "a KO clears it")
	_step(s, rules)
	check_eq(s.fighters[1].stuck_to, 0, "the strand snapped")
	check(s.fighters[1].stuck_frames > 0, "still glued (and slowed) until it wears off")


# ---- The Bowling Ball ----

func test_the_bowling_ball_scoops_up_whoever_it_rolls_into_flings_them_off_then_lies_there() -> void:
	var rules := _rules()
	var s := _standing(rules, [0, 300, 500])
	s.fighters[2].facing = -1
	_arm(s, 0, WeaponTable.BOWLING_BALL)
	_step(s, rules, [Buttons.LIGHT])
	_wait(s, rules, BALL[WeaponTable.C_S])
	check_eq(s.fighters[0].weapon, Weapons.NONE, "it left the hand")
	var ball := _find_shot(s, Weapons.SHOT_ROLL)
	check(ball >= 0, "rolling")
	var frames := 0
	while s.fighters[1].stuck_frames <= 0 and frames < 60:
		_step(s, rules)
		frames += 1
	check_eq([s.fighters[1].stuck_weapon, s.fighters[1].stuck_to], [WeaponTable.BOWLING_BALL, -(ball + 1)], "riding the ball")
	check_eq(s.fighters[1].josh, 0, "scooped, not hurt")
	_step(s, rules)
	var rolling := s.props[ball]
	check_eq(s.fighters[1].pos_x, rolling.pos_x, "on top of it")
	check_eq(s.fighters[1].pos_y, rolling.pos_y + Weapons.shot_half(rolling) * 2, "on its top")
	check_eq(s.fighters[1].action, Fighter.Action.HITSTUN, "in hitstun")
	_wait(s, rules, BALL[WeaponTable.C_RIDE])
	check_eq(s.fighters[1].josh, 14, "flung off with the ball's hit")
	check(s.fighters[1].stuck_frames < 0, "and for a while nothing sticks")
	check(s.fighters[1].vel_x > 0, "the way it rolls")
	_wait(s, rules, 15)
	check_eq(s.fighters[2].josh, 14, "the second pin rode it too")
	_wait(s, rules, BALL[WeaponTable.C_LIFE])
	var items := 0
	for p in s.props:
		if p.kind == Weapons.PROP_ITEM and p.weapon == WeaponTable.BOWLING_BALL:
			items += 1
	check_eq(items, 1, "it lies there for anyone")


func test_a_rider_is_knocked_off_by_a_hit_and_flung_when_the_ball_stops() -> void:
	var rules := _rules()
	var s := _standing(rules, [-2000, 0])
	var ball := _put_ball(s, 0, -100)
	_step(s, rules)
	check_eq(s.fighters[1].stuck_to, -(ball + 1), "riding")
	var hit := s.clone()
	var rider := hit.fighters[1]
	var arrow := hit.props[0]
	arrow.kind = Weapons.PROP_SHOT
	arrow.shot = Weapons.SHOT_ARROW
	arrow.weapon = WeaponTable.BOW
	arrow.owner = 0
	arrow.owner_clear = true
	arrow.pos_x = rider.pos_x + cm(60)
	arrow.pos_y = rider.pos_y + cm(80)
	arrow.vel_x = -WeaponTable.ROWS[WeaponTable.BOW][WeaponTable.C_VX]
	_step(hit, rules)
	check_eq(rider.hit_count, 1, "the arrow hit")
	check(rider.stuck_frames < 0, "off the ball")
	_wait(hit, rules, 5)
	check(hit.props[ball].pos_x != rider.pos_x, "flying with the hit, not the ball")

	s.props[ball].age = BALL[WeaponTable.C_LIFE] - 1
	_step(s, rules)
	check_eq(s.props[ball].kind, Weapons.PROP_ITEM, "the ball came to rest")
	check(s.fighters[1].stuck_frames < 0, "flung off")
	check_eq(s.fighters[1].josh, BALL[WeaponTable.C_DMG], "with its hit")
	check_eq(s.fighters[1].last_hit_by - 1, 0, "credited to the bowler")


func test_a_ball_rolls_into_someone_already_stuck_and_hits_them_as_before() -> void:
	var rules := _rules()
	var s := _standing(rules, [-2000, 0])
	_tie(s.fighters[1], 0)
	_put_ball(s, 0, -100)
	_step(s, rules)
	check_eq(s.fighters[1].stuck_weapon, WeaponTable.BADMINTON_RACKET, "still the shuttle")
	check_eq(s.fighters[1].josh, BALL[WeaponTable.C_DMG], "hit")
	check_eq(s.fighters[1].action, Fighter.Action.HITSTUN, "knocked back")


func test_a_rider_carried_off_the_stage_is_the_bowlers_knock_out() -> void:
	var rules := MatchRules.new()
	rules.stage = StageDefinition.graybox()
	rules.weapons = true
	rules.guts = false
	var s := _standing(rules, [0, 300])
	_put_ball(s, 0, 200)
	var rode := false
	for i in 400:
		if s.fighters[1].falls > 0:
			break
		_step(s, rules)
		rode = rode or s.fighters[1].stuck_frames > 0
	check(rode, "rode it")
	check_eq(s.fighters[1].falls, 1, "out")
	check_eq(s.fighters[0].kos, 1, "the bowler's KO")


func test_the_throw_button_bowls_the_road_roller_that_flattens_everyone_in_its_path() -> void:
	var roller := WeaponTable.ROWS[WeaponTable.BOWLED_BALL]
	check_eq(BALL[WeaponTable.C_THROWN_AS], WeaponTable.BOWLED_BALL, "thrown as the road roller")
	check_eq([roller[WeaponTable.C_CREDIT], roller[WeaponTable.C_CRATE], roller[WeaponTable.C_EFFECT]],
		[WeaponTable.BOWLING_BALL, 0, WeaponTable.EFFECT_FLATTEN], "a hidden row that flattens")
	var rules := _rules()
	var s := _standing(rules, [0, 400, 600])
	_arm(s, 0, WeaponTable.BOWLING_BALL)
	_step(s, rules, [Buttons.DROP_WEAPON])
	_wait(s, rules, rules.tuning.moves.get_move(MoveData.Id.WEAPON_THROW).startup)
	check_eq(s.fighters[0].weapon, Weapons.NONE, "it left the hand")
	var shot := _find_shot(s, Weapons.SHOT_ROLL)
	if not check(shot >= 0, "rolling"):
		return
	check_eq(s.props[shot].weapon, WeaponTable.BOWLED_BALL, "as row 110")
	check(s.props[shot].vel_x > BALL[WeaponTable.C_VX], "much faster than a roll")
	var flat1 := false
	var flat2 := false
	for i in 40:
		_step(s, rules)
		flat1 = flat1 or (s.fighters[1].action == Fighter.Action.STUNNED and s.fighters[1].stun_weapon == WeaponTable.BOWLING_BALL)
		flat2 = flat2 or (s.fighters[2].action == Fighter.Action.STUNNED and s.fighters[2].stun_weapon == WeaponTable.BOWLING_BALL)
		if s.fighters[1].action == Fighter.Action.STUNNED:
			check(FighterPainter.is_flat(s.fighters[1]), "drawn flat: the ball's thrown row flattens")
	check(flat1 and flat2, "both flattened, one after the other")
	check_eq([s.fighters[1].josh, s.fighters[2].josh], [roller[WeaponTable.C_DMG], roller[WeaponTable.C_DMG]], "its damage each")
	check_eq(s.fighters[1].stuck_frames, 0, "flattened, not scooped")
	_wait(s, rules, roller[WeaponTable.C_LIFE])
	check_eq(_find_shot(s, Weapons.SHOT_ROLL), -1, "and then it is gone")


# ---- Rollback ----

func test_rollback_through_a_tie_a_glue_and_a_ride() -> void:
	var rules := _rules(true)
	var s := _standing(rules, [-150, 0, 400, 500, 900])
	_arm(s, 0, WeaponTable.BADMINTON_RACKET)
	_put_ball(s, 4, -1200, 0)
	_put_glue(s, 4, 400)
	var inputs := func(g: GameState) -> Array:
		return [Buttons.LIGHT if g.frame % 6 == 0 else Buttons.RIGHT, Buttons.HEAVY if g.frame % 11 == 0 else Buttons.LEFT,
			SparringBot.think(g, rules, 2, SparringBot.Level.HARD), Buttons.JUMP if g.frame % 5 == 0 else Buttons.RIGHT,
			SparringBot.think(g, rules, 4, SparringBot.Level.NORMAL)]
	var saved := s.clone()
	var sums := []
	var tied := false
	var glued := false
	var rode := false
	for i in 150:
		_step(s, rules, inputs.call(s))
		sums.append(s.checksum())
		for f in s.fighters:
			tied = tied or Simulation.hands_tied(f)
			glued = glued or (f.stuck_frames > 0 and f.stuck_weapon == WeaponTable.GLUE_GUN and f.stuck_to > 0)
			rode = rode or (f.stuck_frames > 0 and f.stuck_to < 0)
	check(glued, "someone was glued")
	check(rode, "someone rode the ball")
	check(tied, "someone's hands were tied")
	var replay := s.clone()
	replay.copy_from(saved)
	for i in 150:
		_step(replay, rules, inputs.call(replay))
		if not check_eq(replay.checksum(), sums[i], "the replay %d frames after the save" % (i + 1)):
			return

	var a := _standing(rules, [0, 500])
	for field in ["stuck_frames", "stuck_weapon", "stuck_to"]:
		var b := a.clone()
		b.fighters[1].set(field, -5 if field == "stuck_to" else 5)
		check(a.checksum() != b.checksum(), "%s is in the checksum" % field)
		var c := a.clone()
		c.copy_from(b)
		check_eq(c.checksum(), b.checksum(), "%s is in the copy" % field)
