extends TestCase
## Battle royale v1 (docs/design/battle-royale-v1.md): the ring that closes, Josh rising outside
## it, a stock match one team can win, and bots that walk back inside. The twins of
## tests/Rangbaazi.Sim.Tests/BattleRoyaleTests.cs, on the graybox (stage 9 m either side, blast zone 18).


## Fists only, with a ring that holds 100 frames and closes over 400 to 6 m.
func _ringed(stocks := 3, teams := PackedInt32Array()) -> MatchRules:
	var rules := MatchRules.new()
	rules.stocks = stocks
	rules.teams = teams
	rules.ring_hold_frames = 100
	rules.ring_close_frames = 400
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


func test_the_ring_holds_then_closes_to_its_smallest_and_stays() -> void:
	var rules := _ringed()
	var open := Fx.from_int(18)
	check_eq(Simulation.ring_half(rules, 0), open, "wide open at the start")
	check_eq(Simulation.ring_half(rules, 100), open, "and while it holds")
	check_eq(Simulation.ring_half(rules, 300), Fx.from_int(12), "half way through closing it is half way in")
	var before := open
	for f in range(101, 501):
		var now := Simulation.ring_half(rules, f)
		check(now <= before, "the ring never widens (frame %d)" % f)
		before = now
	check_eq(Simulation.ring_half(rules, 500), rules.ring_min_half, "it ends at its smallest")
	check_eq(Simulation.ring_half(rules, 100000), rules.ring_min_half, "and stays there")


func test_at_the_end_the_ring_closes_to_nothing_and_that_ends_the_match() -> void:
	var rules := _ringed(1)
	rules.ring_end_hold_frames = 50
	rules.ring_end_close_frames = 200
	check_eq(Simulation.ring_half(rules, 500), rules.ring_min_half, "at its smallest")
	check_eq(Simulation.ring_half(rules, 550), rules.ring_min_half, "it waits there")
	check_eq(Simulation.ring_half(rules, 650), Fx.from_int(3), "half way through the last close")
	check_eq(Simulation.ring_half(rules, 750), 0, "then nothing is inside")
	check_eq(Simulation.ring_half(rules, 100000), 0, "for good")

	var s := _standing(rules, [-1, 1])
	s.frame = 750
	s.fighters[1].josh = 100
	_idle(s, rules, 1300)
	check(s.match_over, "nobody can stay inside nothing: the match ends")
	check_eq(s.winner_index, 0, "the one hurt less is the last in")
	check_eq(s.fighters[1].action, Fighter.Action.ELIMINATED, "the other went first")

	var small := _ringed()
	var b := _standing(small, [2, -1])
	b.fighters[0].pos_x = Fx.ratio(5, 2)
	b.frame = 600
	check_eq(SparringBot.think(b, small, 0), SparringBot.think(b, MatchRules.new(), 0), "2.5 m into a 6 m ring a bot fights as usual")


func test_with_no_ring_the_whole_level_is_always_inside() -> void:
	var rules := MatchRules.new()
	check_eq(Simulation.ring_half(rules, 99999), Fx.from_int(18), "no ring: the whole level")
	var s := _standing(rules, [-8, 8])
	_idle(s, rules, 1200)
	check_eq(s.fighters[0].josh, 0, "nobody's Josh rises")
	check_eq(s.fighters[1].josh, 0, "nobody's Josh rises")
	check_eq(s.fighters[0].falls, 0, "nobody is rung out")


func test_josh_rises_outside_the_ring_and_not_inside() -> void:
	var rules := _ringed()
	var s := _standing(rules, [0, 8]) # P2 stands 8 m out: outside once the ring is at 6 m
	_idle(s, rules, 100)
	check_eq(s.fighters[1].josh, 0, "the ring still holds the whole level")
	_idle(s, rules, 500)
	var josh := s.fighters[1].josh
	check(josh > 0, "outside the ring Josh rises")
	check_eq(s.fighters[0].josh, 0, "inside it doesn't")
	_idle(s, rules, 60)
	check_eq(s.fighters[1].josh, josh + 10, "by 1 every 6 frames")
	check_eq(s.fighters[1].falls, 0, "and they aren't out yet")


func test_at_the_most_josh_the_ring_rings_a_fighter_out_and_credits_the_last_hitter() -> void:
	var rules := _ringed(2)
	var s := _standing(rules, [0, 8])
	s.frame = 600
	s.fighters[1].josh = rules.max_josh - 1
	s.fighters[1].last_hit_by = 1
	s.fighters[1].last_hit_timer = 200
	_idle(s, rules, 7)
	check_eq(s.fighters[1].falls, 1, "rung out")
	check_eq(s.fighters[1].stocks, 1, "a life gone")
	check_eq(s.fighters[1].action, Fighter.Action.RESPAWNING, "and back they come")
	check_eq(s.fighters[1].josh, 0, "with no Josh")
	check_eq(s.fighters[0].kos, 1, "the last hitter gets the KO")
	check(not s.match_over, "the match goes on")


func test_the_last_life_lost_eliminates_and_the_last_fighter_in_wins() -> void:
	var rules := _ringed(1)
	var s := _standing(rules, [0, 8, -1])
	s.frame = 600
	s.fighters[1].josh = rules.max_josh
	_idle(s, rules, 1)
	check_eq(s.fighters[1].action, Fighter.Action.ELIMINATED, "no lives left: out")
	check(not s.match_over, "two are still in")
	s.fighters[2].pos_x = Fx.from_int(5000)
	_idle(s, rules, 1)
	check(s.match_over, "one left: over")
	check_eq(s.winner_index, 0, "and they win")


func test_a_stock_match_ends_when_one_team_is_left() -> void:
	var rules := _ringed(1, PackedInt32Array([1, 2, 1, 2]))
	var s := _standing(rules, [-1, 0, 1, 2])
	s.fighters[1].pos_x = Fx.from_int(5000)
	_idle(s, rules, 1)
	check(not s.match_over, "team 2 still has P4")
	s.fighters[3].pos_x = Fx.from_int(5000)
	_idle(s, rules, 1)
	check(s.match_over, "only team 1 is in: the team has won")
	check_eq(s.winner_index, 0, "its first fighter is the winner")

	s = _standing(rules, [-1, 0, 1, 2])
	s.fighters[0].pos_x = Fx.from_int(5000)
	s.fighters[2].pos_x = Fx.from_int(5000)
	_idle(s, rules, 1)
	check(s.match_over, "only team 2 is in")
	check_eq(s.winner_index, 1, "the first of the side still in")

	s = _standing(rules, [-1, 0, 1, 2])
	for f in s.fighters:
		f.pos_x = Fx.from_int(5000)
	_idle(s, rules, 1)
	check(s.match_over, "everyone out on one frame ends it")
	check_eq(s.winner_index, -1, "with no winner")


func test_battle_royale_rules_match_the_design() -> void:
	var rules := MatchRules.battle_royale(StageDefinition.rooftops(), 3)
	check_eq(rules.stocks, 3, "lives")
	check_eq(rules.time_limit_frames, 0, "no clock")
	check_eq(rules.ring_hold_frames, 45 * 60, "the ring holds 45 s")
	check_eq(rules.ring_close_frames, 135 * 60, "and closes over 135 s")
	check_eq(rules.ring_min_half, Fx.from_int(6), "to 6 m")
	check_eq(rules.ring_tick_frames, 6, "10 Josh a second outside")
	check_eq(rules.ring_end_hold_frames, 20 * 60, "it waits 20 s at its smallest")
	check_eq(rules.ring_end_close_frames, 20 * 60, "then closes to nothing over 20 s")
	check_eq(rules.rage_percent, 50, "rage")
	check_eq(rules.respawn_shield, 20, "second wind")
	check(rules.weapons and rules.hazards and rules.flurry, "weapons, hazards and the flurry")
	var plain := MatchRules.battle_royale(StageDefinition.rooftops(), 3)
	plain.ring_close_frames = 0
	check(plain.fingerprint() != rules.fingerprint(), "the ring is part of the fingerprint")


func test_a_bot_outside_the_ring_walks_back_in() -> void:
	var rules := _ringed()
	var s := _standing(rules, [8, -1])
	s.frame = 600
	check_eq(SparringBot.think(s, rules, 0), Buttons.LEFT, "outside on the right: it walks left")
	s.fighters[0].pos_x = Fx.from_int(-8)
	check_eq(SparringBot.think(s, rules, 0), Buttons.RIGHT, "outside on the left: it walks right")
	s.fighters[0].pos_x = Fx.from_int(5)
	check_eq(SparringBot.think(s, rules, 0), Buttons.LEFT, "within 2 m of the edge counts too")
	var unringed := MatchRules.new()
	s.fighters[0].pos_x = Fx.from_int(1)
	check_eq(SparringBot.think(s, rules, 0), SparringBot.think(s, unringed, 0), "well inside, it does as it always did")


# ---- on screen (presentation only) ----

func test_placings_follow_the_order_fighters_were_knocked_out_in() -> void:
	var rules := MatchRules.battle_royale(StageDefinition.rooftops(), 1)
	check(Standings.is_royale(rules), "a stock match with a ring is a battle royale")
	check(not Standings.is_royale(MatchRules.new()), "a plain stock match isn't")
	check(not Standings.is_royale(MatchRules.room(StageDefinition.rooftops(), 10)), "nor a timed room match")
	var s := Simulation.create_initial_state(rules, 5, 3)
	Standings.watch(null)
	Standings.watch(s)
	check_eq(Standings.still_in(s), 5, "everyone starts in")
	s.frame = 100
	s.fighters[3].action = Fighter.Action.ELIMINATED
	Standings.watch(s)
	s.frame = 200
	s.fighters[0].action = Fighter.Action.ELIMINATED
	Standings.watch(s)
	s.frame = 300
	s.fighters[4].action = Fighter.Action.ELIMINATED
	s.fighters[2].kos = 2
	Standings.watch(s)
	check_eq(Array(Standings.out_order), [3, 0, 4], "the order they went out in")
	check_eq(Standings.still_in(s), 2, "two are left")
	check_eq(Standings.fighters_ranked(s, rules), [2, 1, 4, 0, 3], "still in first (the most KOs), then the last out first")
	s.fighters[2].action = Fighter.Action.ELIMINATED
	s.match_over = true
	s.winner_index = 1
	Standings.watch(s)
	check_eq(Standings.fighters_ranked(s, rules), [1, 2, 4, 0, 3], "the winner, then everyone by when they went out")
	check_eq(Standings.royale_place(s, 0), 4, "fighter 0 placed 4th")
	check_eq(ResultScreen.tiebreak_line(s, rules), "", "a battle royale is never won on falls")
	# A new match (the frame goes back) forgets the last one's order.
	var fresh := Simulation.create_initial_state(rules, 5, 4)
	Standings.watch(fresh)
	check_eq(Standings.out_order.size(), 0, "a new match starts the order afresh")
	check_eq(Standings.fighters_ranked(fresh), [0, 1, 2, 3, 4], "without royale rules the KO ranking is unchanged")
	Standings.watch(null)


func test_ordinals_read_right() -> void:
	check_eq(Standings.ordinal(1), "1st", "1")
	check_eq(Standings.ordinal(2), "2nd", "2")
	check_eq(Standings.ordinal(3), "3rd", "3")
	check_eq(Standings.ordinal(4), "4th", "4")
	check_eq(Standings.ordinal(11), "11th", "11")
	check_eq(Standings.ordinal(12), "12th", "12")
	check_eq(Standings.ordinal(13), "13th", "13")
	check_eq(Standings.ordinal(15), "15th", "15")


func test_the_ring_banner_warns_counts_down_and_tells_you_to_get_inside() -> void:
	var rules := _ringed()
	var s := _standing(rules, [0, 8])
	check_eq(ArenaView.ring_banner(s, MatchRules.new(), 0), "", "no ring, no banner")
	s.frame = 0
	check_eq(ArenaView.ring_banner(s, rules, 0), "The ring closes in 2", "the last seconds before it closes are counted")
	s.frame = 100
	check_eq(ArenaView.ring_banner(s, rules, 0), "The ring is closing!", "then it says so")
	s.frame = 300
	check_eq(ArenaView.ring_banner(s, rules, 0), "", "and goes")
	s.frame = 600
	check_eq(ArenaView.ring_banner(s, rules, 1), "Get inside the ring!", "outside it, you are told")
	check_eq(ArenaView.ring_banner(s, rules, 0), "", "inside, nothing")
	check_eq(ArenaView.ring_banner(s, rules, -1), "", "nor while watching")
	s.match_over = true
	check_eq(ArenaView.ring_banner(s, rules, 1), "", "nor once it is over")


func test_rollback_in_a_ringed_match_gives_the_same_match() -> void:
	var rules := MatchRules.battle_royale(StageDefinition.by_id("rooftops", StageDefinition.SIZE_BIG), 2, PackedInt32Array(), PackedInt32Array([1, 1, 2, 2, 3, 3]))
	rules.ring_hold_frames = 120
	rules.ring_close_frames = 900
	rules.ring_end_hold_frames = 120
	rules.ring_end_close_frames = 300
	var s := Simulation.create_initial_state(rules, 6, 5)
	var inputs := PackedInt32Array()
	inputs.resize(6)
	var saved: GameState = null
	var sums: Array[int] = []
	var f := 0
	while f < 3000 and not s.match_over:
		if f == 400:
			saved = s.clone()
		for p in 6:
			inputs[p] = SparringBot.think(s, rules, p)
		Simulation.advance(s, rules, inputs)
		if f >= 400:
			sums.append(s.checksum())
		f += 1
	check(s.frame > 400, "the match got past frame 400")
	var rung := 0
	for fighter in s.fighters:
		rung += fighter.falls
	check(rung > 0, "lives were lost (%d)" % rung)
	var again := saved.clone()
	var same := true
	for i in sums.size():
		for p in 6:
			inputs[p] = SparringBot.think(again, rules, p)
		Simulation.advance(again, rules, inputs)
		same = same and again.checksum() == sums[i]
	check(same, "restored and replayed, every checksum is the same (the ring is no state)")
