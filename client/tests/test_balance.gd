extends TestCase
## Balance v1 (docs/design/balance-v1.md): the jab is a poke and the heavies launch, the CPU
## finishes with heavies, Guts under health pays out after 2 s, and the big level's spawns fill
## from the middle out. The twins of BalanceTests.cs and of the balance tests in
## SparringBotTests.cs, HealthTests.cs and StageScalingTests.cs, on the graybox (stage 9 m either
## side, blast zone 18).


func _rules() -> MatchRules:
	var rules := MatchRules.new()
	rules.guts = false
	return rules


## Two fighters landed and standing on the main stage, P1 on the left facing right.
func _standing(rules: MatchRules, p1_x: int, p2_x: int) -> GameState:
	var s := Simulation.create_initial_state(rules, 2, 1)
	for i in 2:
		var f := s.fighters[i]
		f.pos_x = Fx.from_int(p1_x if i == 0 else p2_x)
		f.pos_y = 0
		f.vel_x = 0
		f.vel_y = 0
		f.grounded = true
		f.facing = 1 if i == 0 else -1
	return s


func _idle(s: GameState, rules: MatchRules, frames: int) -> void:
	var none := PackedInt32Array([0, 0])
	for i in frames:
		Simulation.advance(s, rules, none)


## P1 at x does the move once on P2, who stands 1 m to its right at this Josh and never presses
## anything. Returns the state 5 s later.
func _hit_once(x: int, josh: int, press: int) -> GameState:
	var rules := _rules()
	var s := _standing(rules, x, x + 1)
	s.fighters[1].josh = josh
	Simulation.advance(s, rules, PackedInt32Array([press, 0]))
	_idle(s, rules, 300)
	return s


func test_the_jab_grows_least_and_every_heavy_out_launches_it() -> void:
	var moves := MoveSet.all_rounder()
	check_eq(moves.jab.knockback_growth, Fx.ratio(1, 1000), "the jab's growth")
	check_eq(moves.neutral_heavy.knockback_growth, Fx.ratio(28, 10000), "the neutral heavy's growth")
	check_eq(moves.side_heavy.knockback_growth, Fx.ratio(32, 10000), "the side heavy's growth")
	check_eq(moves.down_heavy.knockback_growth, Fx.ratio(24, 10000), "the down heavy's growth")
	for heavy: MoveData in [moves.neutral_heavy, moves.side_heavy, moves.up_heavy, moves.down_heavy, moves.ground_slam]:
		check(heavy.knockback_growth >= moves.jab.knockback_growth * 2, "a heavy grows at least twice as fast as the jab")
		# At every Josh, not only past a crossover (the old jab out-launched the side heavy from 51).
		for josh: int in [0, 50, 100, 300]:
			check(heavy.base_knockback + heavy.knockback_growth * josh > moves.jab.base_knockback + moves.jab.knockback_growth * josh,
				"a heavy launches harder than the jab at %d Josh" % josh)
	check(moves.side_heavy.knockback_growth > moves.neutral_heavy.knockback_growth, "the side heavy grows fastest")
	check(moves.neutral_heavy.knockback_growth > moves.down_heavy.knockback_growth, "then the neutral heavy")


func test_a_jab_at_almost_no_health_leaves_them_on_the_stage_and_a_side_heavy_rings_them_out() -> void:
	# From the centre, at 94 Josh (one jab from 0 health under the standard 100): the old jab
	# carried a still target 16 m, to the blast line; now they land on the stage.
	var jabbed := _hit_once(0, 94, Buttons.LIGHT)
	check_eq(jabbed.fighters[1].josh, 100, "the jab landed")
	check_eq(jabbed.fighters[1].falls, 0, "no ring-out")
	check(jabbed.fighters[1].grounded, "back on the ground")
	check(jabbed.fighters[1].pos_x >= Fx.from_int(3) and jabbed.fighters[1].pos_x <= Fx.from_int(8), "a few metres away, on the stage")

	# From 4 m inside the edge, the side heavy carries a still target off the stage at 40 Josh; the
	# jab leaves them on it.
	var launched := _hit_once(4, 40, Buttons.HEAVY | Buttons.RIGHT)
	check_eq(launched.fighters[1].falls, 1, "the side heavy rings them out")
	check_eq(launched.fighters[0].kos, 1, "and scores")
	var poked := _hit_once(4, 40, Buttons.LIGHT)
	check_eq(poked.fighters[1].falls, 0, "the jab doesn't")
	check_eq(poked.fighters[1].josh, 46, "it landed")
	check(poked.fighters[1].grounded, "and they are standing")


func test_the_cpu_throws_heavy_finishers_only_at_high_josh_or_near_the_edge_and_never_lunges_off_it() -> void:
	var rules := MatchRules.new()
	# Mid-stage (the target is 10 m from the end it would be launched to): only from FINISHER_JOSH.
	var low := _standing(rules, -2, -1)
	low.fighters[1].josh = SparringBot.FINISHER_JOSH - 1
	var high := _standing(rules, -2, -1)
	high.fighters[1].josh = SparringBot.FINISHER_JOSH
	# Within EDGE_FINISHER_REACH of that end: already from EDGE_FINISHER_JOSH, and more often.
	var near_low := _standing(rules, 0, 1)
	near_low.fighters[1].josh = SparringBot.EDGE_FINISHER_JOSH - 1
	var near := _standing(rules, 0, 1)
	near.fighters[1].josh = SparringBot.EDGE_FINISHER_JOSH
	var edge := _standing(rules, 8, 9)
	edge.fighters[1].josh = 150
	check(SparringBot.EDGE_FINISHER_JOSH < SparringBot.FINISHER_JOSH, "the edge finisher comes earlier")
	check_eq(rules.stage.platforms[0].max_x - near.fighters[1].pos_x, SparringBot.EDGE_FINISHER_REACH, "the near target is just in reach of the end")

	var side_heavies := 0
	var near_heavies := 0
	var edge_heavies := 0
	for f in 600:
		for s: GameState in [low, high, near_low, near, edge]:
			s.frame = f
		check_eq(SparringBot.think(low, rules, 0) & Buttons.HEAVY, 0, "no heavy mid-stage under the finisher Josh")
		check_eq(SparringBot.think(near_low, rules, 0) & Buttons.HEAVY, 0, "no heavy near the end under the edge finisher Josh")
		var b := SparringBot.think(high, rules, 0)
		if (b & Buttons.HEAVY) != 0:
			check_eq(b, Buttons.HEAVY | Buttons.RIGHT, "room to lunge: the side heavy")
			side_heavies += 1
		var n := SparringBot.think(near, rules, 0)
		if (n & Buttons.HEAVY) != 0:
			check_eq(n, Buttons.HEAVY | Buttons.RIGHT, "near the end with room: the side heavy")
			near_heavies += 1
		var e := SparringBot.think(edge, rules, 0)
		if (e & Buttons.HEAVY) != 0:
			check_eq(e, Buttons.HEAVY, "a lunge would carry it off: the neutral heavy")
			edge_heavies += 1

	# About 1 attack in 2 frames (Hard); 1 attack in FINISHER_ODDS is a heavy, or 1 in
	# EDGE_FINISHER_ODDS on a target near the end.
	var expected := 600 / 2 / SparringBot.FINISHER_ODDS
	var expected_near := 600 / 2 / SparringBot.EDGE_FINISHER_ODDS
	check(side_heavies >= expected / 2 and side_heavies <= expected * 3 / 2, "side heavies mid-stage: %d" % side_heavies)
	check(near_heavies >= expected_near * 2 / 3 and near_heavies <= expected_near * 3 / 2, "side heavies near the end: %d" % near_heavies)
	check(edge_heavies >= expected_near * 2 / 3 and edge_heavies <= expected_near * 3 / 2, "neutral heavies at the edge: %d" % edge_heavies)
	check(near_heavies > side_heavies, "more often near the end")


func _lift(s: GameState) -> void:
	s.fighters[1].grounded = false
	s.fighters[1].pos_y = Fx.HALF


## Past jab range the bot lunges with the side heavy as a finisher, but only at a target who can't
## get a jab in first (in the air, in hitstun or in a dodge), within the lunge's reach, with room
## for it, and empty-handed.
func test_the_cpu_lunges_with_the_side_heavy_only_at_a_target_who_cannot_jab_first() -> void:
	var rules := MatchRules.new()
	var josh := SparringBot.FINISHER_JOSH
	var lunges: Array[GameState] = []
	var never: Array[GameState] = []
	for i in 8:
		var s := _standing(rules, -3, 0 if i == 5 else -1)
		s.fighters[1].josh = josh
		match i:
			0: _lift(s) # in the air
			1:
				s.fighters[1].action = Fighter.Action.HITSTUN
				s.fighters[1].hitstun_frames = 10
			2: s.fighters[1].action = Fighter.Action.DODGE
			3: pass # standing free: it could jab first
			4:
				_lift(s)
				s.fighters[1].josh = josh - 1 # not a finisher yet
			5: _lift(s) # 3 m: past the lunge's reach
			6:
				_lift(s)
				s.fighters[0].weapon = 1 # armed (a Belan)
				s.fighters[0].weapon_supply = 5
			7: # no room: the lunge would leave the stage
				_lift(s)
				s.fighters[0].pos_x = Fx.from_int(8)
				s.fighters[1].pos_x = Fx.from_int(10)
				s.fighters[1].josh = 150
		if i < 3:
			lunges.append(s)
		else:
			never.append(s)

	var counts := PackedInt32Array([0, 0, 0])
	for f in 600:
		for i in never.size():
			never[i].frame = f
			check_eq(SparringBot.think(never[i], rules, 0) & Buttons.HEAVY, 0, "no lunge in case %d" % (i + 3))
		for i in lunges.size():
			lunges[i].frame = f
			var b := SparringBot.think(lunges[i], rules, 0)
			if (b & Buttons.HEAVY) == 0:
				continue
			check_eq(b, Buttons.HEAVY | Buttons.RIGHT, "the side heavy, towards them")
			counts[i] += 1
	var expected := 600 / 2 / SparringBot.FINISHER_ODDS
	for i in counts.size():
		check(counts[i] >= expected / 2 and counts[i] <= expected * 3 / 2, "lunges in case %d: %d" % [i, counts[i]])


## Under health Guts pays out 2 s after the hit that started it, not 3 s (in rooms and battle
## royale too); without health it stays 3 s.
func test_under_health_guts_pays_out_after_two_seconds() -> void:
	check_eq(MatchRules.HEALTH_GUTS_DELAY_FRAMES, 120, "2 s")
	check_eq(MatchRules.new().guts_delay_frames, 180, "3 s without health")
	check_eq(MatchRules.room(StageDefinition.graybox(), 1).guts_delay_frames, 120, "rooms")
	check_eq(MatchRules.battle_royale(StageDefinition.graybox(), 3).guts_delay_frames, 120, "battle royale")

	var rules := MatchRules.new().with_health()
	check_eq(rules.guts_delay_frames, MatchRules.HEALTH_GUTS_DELAY_FRAMES, "with_health sets it")
	var s := _standing(rules, 0, 1)
	s.fighters[1].pos_x = Fx.ratio(4, 5)
	s.fighters[1].josh = MatchRules.HEALTH_GUTS_JOSH - 4
	Simulation.advance(s, rules, PackedInt32Array([Buttons.LIGHT, 0]))
	for f in 20:
		if s.fighters[1].guts_used:
			break
		_idle(s, rules, 1)
	var def := s.fighters[1]
	var josh := def.josh
	check(josh >= MatchRules.HEALTH_GUTS_JOSH, "the jab took them to the Guts line")
	check_eq(def.guts_timer, 120, "the countdown starts at 2 s")
	_idle(s, rules, def.hit_stop + 119) # timers wait out the hit-stop
	check_eq(def.guts_timer, 1, "one frame left")
	check_eq(def.armor_frames, 0, "no armor yet")
	_idle(s, rules, 1)
	check_eq(def.josh, josh - rules.guts_heal, "the heal")
	check_eq(def.armor_frames, rules.guts_armor_frames, "and the armor")


func test_the_big_level_spawns_fill_from_the_middle_out_and_nobody_starts_beside_the_blast_line() -> void:
	var big := StageDefinition.by_id("rooftops", StageDefinition.SIZE_BIG)
	var floor_rect := big.platforms[0]
	check_eq(big.spawn_x.size(), 15, "15 spawn points")
	var clear := Fx.ratio(28, 5) - 1 # 5.6 m, less a fixed-point step of rounding
	var sorted: Array = []
	for i in big.spawn_x.size():
		var x := big.spawn_x[i]
		sorted.append(x)
		check(x >= floor_rect.min_x and x <= floor_rect.max_x, "spawn %d is over the floor" % i)
		check_eq(big.spawn_y[i], Fx.from_int(2), "spawn %d's height" % i)
		check(x - big.blast_zone.min_x >= clear and big.blast_zone.max_x - x >= clear, "spawn %d is 5.6 m or more from the blast line" % i)
	sorted.sort()
	for i in range(1, sorted.size()):
		check(absi(sorted[i] - sorted[i - 1] - Fx.ratio(14, 5)) <= 1, "2.8 m apart")
	# From the middle out: fighter 0 (the player, offline) starts in the centre, the first 9 still
	# span the floor, and the two end slots are the last ones used.
	var first9: Array = []
	for tenths: int in [0, -112, 112, -56, 56, -168, 168, -140, 140]:
		first9.append(Fx.ratio(tenths, 10))
	check_eq(Array(big.spawn_x.slice(0, 9)), first9, "the first nine")
	check_eq(big.spawn_x[13], Fx.ratio(-98, 5), "the left end is used last but one")
	check_eq(big.spawn_x[14], Fx.ratio(98, 5), "the right end last")
	# The slots fill in mirrored pairs, so no first n leans to one side by more than one fighter.
	for n in range(1, 16, 2):
		var sum := 0
		for i in n:
			sum += big.spawn_x[i]
		check(absi(sum) <= 8, "the first %d are mirrored" % n)
	# Every arena's big level has them, and the match puts fighter 0 in the middle.
	var other := StageDefinition.by_id("abbas", StageDefinition.SIZE_BIG)
	check_eq(other.spawn_x, big.spawn_x, "every arena shares them")
	var rules := MatchRules.battle_royale(big, 1)
	var s := Simulation.create_initial_state(rules, 8, 1)
	check_eq(s.fighters[0].pos_x, 0, "fighter 0 starts in the middle")
	for f in s.fighters:
		check(absi(f.pos_x) <= Fx.from_int(17), "nobody of eight starts within 8 m of the blast line")
