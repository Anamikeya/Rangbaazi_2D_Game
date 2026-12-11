extends TestCase
## Health (polish v1): with MatchRules.health, a fighter whose Josh reaches it (0 health left) is
## knocked out where they stand. The twins of tests/Rangbaazi.Sim.Tests/HealthTests.cs, on the
## graybox (stage 9 m either side, blast zone 18).


func _with_health(stocks := 2) -> MatchRules:
	var rules := MatchRules.new().with_health()
	rules.stocks = stocks
	return rules


func _standing(rules: MatchRules, xs: Array) -> GameState:
	var s := Simulation.create_initial_state(rules, xs.size(), 1)
	for i in xs.size():
		var f := s.fighters[i]
		f.pos_x = Fx.from_int(xs[i])
		f.pos_y = 0
		f.vel_x = 0
		f.vel_y = 0
		f.grounded = true
		f.facing = 1 if i == 0 else -1
	return s


func _idle(s: GameState, rules: MatchRules, frames: int) -> void:
	var none := PackedInt32Array()
	none.resize(s.fighters.size())
	for i in frames:
		Simulation.advance(s, rules, none)


func test_with_health_sets_the_standard_health_and_moves_guts_and_rage_under_it() -> void:
	var rules := _with_health(4)
	check_eq(rules.health, MatchRules.STANDARD_HEALTH, "standard health")
	check_eq(rules.health, 100, "which is 100")
	check_eq(rules.guts_josh, MatchRules.HEALTH_GUTS_JOSH, "Guts under it")
	check_eq(rules.rage_josh, rules.health, "rage full at no health")
	check_eq(rules.ko_josh(), rules.health, "knocked out at no health")
	check_eq(rules.stocks, 4, "the rest kept")
	check_eq(MatchRules.new().health, 0, "off unless asked for")
	check_eq(MatchRules.new().ko_josh(), 300, "off, the ring's max Josh")
	check_eq(MatchRules.room(StageDefinition.graybox(), 1).health, MatchRules.STANDARD_HEALTH, "rooms have health")
	check_eq(MatchRules.battle_royale(StageDefinition.graybox(), 3).health, MatchRules.STANDARD_HEALTH, "battle royale has health")


func test_at_no_health_left_a_fighter_is_knocked_out_where_they_stand() -> void:
	var rules := _with_health()
	var s := _standing(rules, [0, 3])
	s.fighters[1].josh = rules.health
	s.fighters[1].last_hit_by = 1
	s.fighters[1].last_hit_timer = 200
	_idle(s, rules, 1)
	check_eq(s.fighters[1].falls, 1, "knocked out")
	check_eq(s.fighters[1].stocks, 1, "a life gone")
	check_eq(s.fighters[1].action, Fighter.Action.RESPAWNING, "and back they come")
	check_eq(s.fighters[1].josh, 0, "with full health")
	check_eq(s.fighters[0].kos, 1, "the last hitter gets the KO")
	check(not s.match_over, "the match goes on")


func test_with_any_health_left_they_stay_in() -> void:
	var rules := _with_health()
	var s := _standing(rules, [0, 3])
	s.fighters[1].josh = rules.health - 1
	_idle(s, rules, 60)
	check_eq(s.fighters[1].falls, 0, "not knocked out")
	check(s.fighters[1].is_active(), "still in")


func test_without_health_josh_past_a_hundred_knocks_nobody_out() -> void:
	var rules := MatchRules.new()
	rules.stocks = 2
	var s := _standing(rules, [0, 3])
	s.fighters[1].josh = 250
	_idle(s, rules, 60)
	check_eq(s.fighters[1].falls, 0, "not knocked out")
	check_eq(s.fighters[1].josh, 250, "Josh kept")


func test_the_last_life_lost_at_no_health_eliminates_and_the_other_wins() -> void:
	var rules := _with_health(1)
	var s := _standing(rules, [0, 3])
	s.fighters[0].josh = rules.health + 20
	_idle(s, rules, 1)
	check_eq(s.fighters[0].action, Fighter.Action.ELIMINATED, "out")
	check(s.match_over, "over")
	check_eq(s.winner_index, 1, "the other wins")


func test_with_health_the_ring_knocks_out_at_no_health_not_at_max_josh() -> void:
	var rules := _with_health()
	rules.ring_hold_frames = 100
	rules.ring_close_frames = 400
	var s := _standing(rules, [0, 8])
	s.frame = 600
	s.fighters[1].josh = rules.health - 1
	_idle(s, rules, 7)
	check_eq(s.fighters[1].falls, 1, "rung out at no health")
	check_eq(s.fighters[1].action, Fighter.Action.RESPAWNING, "and back they come")


func test_bots_knock_each_other_out_at_no_health_and_rollback_gives_the_same_match() -> void:
	var rules := _with_health()
	var s := Simulation.create_initial_state(rules, 4, 7)
	var inputs := PackedInt32Array()
	inputs.resize(4)
	var saved: GameState = null
	var sums: Array[int] = []
	var in_place := 0
	var f := 0
	while f < 4000 and not s.match_over:
		if f == 300:
			saved = s.clone()
		for p in 4:
			inputs[p] = SparringBot.think(s, rules, p)
		var before: Array[int] = []
		for x in s.fighters:
			before.append(x.falls)
		Simulation.advance(s, rules, inputs)
		for p in 4:
			var x := s.fighters[p]
			if x.falls > before[p] and rules.stage.blast_zone.contains(x.pos_x, x.pos_y):
				in_place += 1
		if f >= 300:
			sums.append(s.checksum())
		f += 1
	check(in_place > 0, "somebody was knocked out where they stood (%d)" % in_place)
	var again := saved.clone()
	var same := true
	for k in sums.size():
		for p in 4:
			inputs[p] = SparringBot.think(again, rules, p)
		Simulation.advance(again, rules, inputs)
		if again.checksum() != sums[k]:
			same = false
			break
	check(same, "the replay from frame 300 matches every checksum")
