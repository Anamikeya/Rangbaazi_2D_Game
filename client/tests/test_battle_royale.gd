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


## In a room the server's order wins, so every screen shows the same placings.
func test_the_servers_order_wins_for_those_already_seen_to_go() -> void:
	var rules := MatchRules.battle_royale(StageDefinition.rooftops(), 1)
	var s := Simulation.create_initial_state(rules, 5, 3)
	Standings.watch(null)
	s.frame = 100
	s.fighters[1].action = Fighter.Action.ELIMINATED
	s.fighters[3].action = Fighter.Action.ELIMINATED
	Standings.watch(s)
	check_eq(Array(Standings.out_order), [1, 3], "worked out here: index order when both are first seen out at once")
	Standings.watch(s, PackedInt32Array([3, 1, 0]))
	check_eq(Array(Standings.out_order), [3, 1], "the server saw 3 go first; 0 is still in on this screen")
	check_eq(Standings.royale_place(s, 1), 4, "so 1 placed 4th")
	check_eq(Standings.still_in(s), 3, "three still in")
	s.frame = 103
	s.fighters[0].action = Fighter.Action.ELIMINATED
	s.fighters[4].action = Fighter.Action.ELIMINATED
	Standings.watch(s, PackedInt32Array([3, 1, 0]))
	check_eq(Array(Standings.out_order), [3, 1, 0, 4], "0 is seen to go; 4, not in the list yet, comes after")
	Standings.watch(s, PackedInt32Array([3, 1, 4, 0, 77]))
	check_eq(Array(Standings.out_order), [3, 1, 4, 0], "until the server says otherwise; a stray index is ignored")
	Standings.watch(null)


func test_sides_in_counts_a_team_once() -> void:
	var stage := StageDefinition.rooftops()
	var solo := MatchRules.battle_royale(stage, 1)
	var s := Simulation.create_initial_state(solo, 4, 3)
	check_eq(Standings.sides_in(s, solo), 4, "everyone for themselves")
	var teamed := MatchRules.battle_royale(stage, 1, PackedInt32Array(), PackedInt32Array([1, 1, 2, 2]))
	check_eq(Standings.sides_in(s, teamed), 2, "two teams")
	s.fighters[0].action = Fighter.Action.ELIMINATED
	check_eq([Standings.sides_in(s, teamed), Standings.sides_in(s, solo)], [2, 3], "one of a team out: the team is in")
	s.fighters[1].action = Fighter.Action.ELIMINATED
	check_eq(Standings.sides_in(s, teamed), 1, "the whole team out")
	for f in s.fighters:
		f.action = Fighter.Action.ELIMINATED
	check_eq(Standings.sides_in(s, teamed), 0, "nobody left")


# ---- main.gd, without its scene: what it makes of the state ----

const MAIN := preload("res://game/main.gd")


func test_knocked_out_you_are_told_your_place_and_your_teams_chances() -> void:
	var solo := MatchRules.battle_royale(StageDefinition.rooftops(), 1)
	var s := Simulation.create_initial_state(solo, 4, 3)
	Standings.watch(null)
	check(not MAIN.out_of(s, solo, 0), "still in")
	s.fighters[0].action = Fighter.Action.ELIMINATED
	Standings.watch(s)
	check(MAIN.out_of(s, solo, 0), "out of a match that goes on")
	check(not MAIN.out_of(s, MatchRules.new(), 0), "only a battle royale is watched to its end")
	check(not MAIN.out_of(s, solo, -1), "a watcher was never in")
	check_eq(MAIN.out_line(s, solo, 0), "You placed 4th of 4. Watching the rest of the fight.", "alone")
	var teamed := MatchRules.battle_royale(StageDefinition.rooftops(), 1, PackedInt32Array(), PackedInt32Array([1, 1, 2, 3]))
	check_eq(MAIN.out_line(s, teamed, 0), "You placed 4th of 4. Your team is still in!", "a teammate fights on")
	s.fighters[1].action = Fighter.Action.ELIMINATED
	Standings.watch(s)
	check_eq(MAIN.out_line(s, teamed, 0), "You placed 4th of 4. Your team is out too.", "nobody does")
	s.match_over = true
	check(not MAIN.out_of(s, solo, 0), "once it is over the result says it")
	Standings.watch(null)


## A RoomSession with no server that keeps what it would have sent.
class Recorder extends RoomSession:
	var sent: Array = []

	func _init() -> void:
		super("TEST", true, 10, "Ravi", "shahn", false)

	func _send(message: Dictionary) -> void:
		sent.append(message)


func test_the_rooms_royale_requests() -> void:
	var s := Recorder.new()
	s.set_mode("royale")
	s.set_lives(9)
	s.set_lives(0)
	check_eq(s.sent, [{"type": "mode", "id": "royale"}, {"type": "lives", "count": 5}, {"type": "lives", "count": 1}], "as the server reads them")


func test_the_hosts_remembered_mode_lives_and_teams_are_sent_once() -> void:
	var before := [GameSettings.room_mode, GameSettings.room_lives, GameSettings.room_teams]
	GameSettings.room_mode = "royale"
	GameSettings.room_lives = 1
	GameSettings.room_teams = 3
	var main := MAIN.new()
	var s := Recorder.new()
	main._room_mode_pending = true
	main._room_teams_pending = true
	main._send_room_choices(s)
	check_eq(s.sent, [], "not before the lobby says we are the host")
	s.my_id = 0
	s.host_id = 0
	main._send_room_choices(s)
	check_eq(s.sent, [{"type": "mode", "id": "royale"}, {"type": "lives", "count": 1}, {"type": "teams", "count": 3}], "the mode, the lives, the teams")
	main._send_room_choices(s)
	check_eq(s.sent.size(), 3, "once: after that the lobby is the host's to change")
	# A room that already is as remembered is asked for nothing.
	s.sent.clear()
	s.mode = "royale"
	s.lives = 1
	s.team_count = 3
	main._room_mode_pending = true
	main._room_teams_pending = true
	main._send_room_choices(s)
	check_eq(s.sent, [], "nothing to change")
	main.free()
	GameSettings.room_mode = before[0]
	GameSettings.room_lives = before[1]
	GameSettings.room_teams = before[2]
	check_eq([GameSettings.room_mode_choice("capture"), GameSettings.room_mode_choice("royale")], ["timed", "royale"], "a saved mode is one the lobby has")
	check_eq([GameSettings.room_lives_choice(0), GameSettings.room_lives_choice(4), GameSettings.room_lives_choice(12)], [1, 4, 5], "and the lives are 1 to 5")


func test_knocked_out_in_a_room_you_stop_fighting_and_watch() -> void:
	var main := MAIN.new()
	var s := Recorder.new()
	main._room_session = s
	main._mode = MAIN.Mode.ROOM
	var fighters := [{"id": 0, "name": "Ravi"}, {"id": 1, "name": "Neha"}, {"id": 2, "name": "CPU 1", "cpu": true}]
	var start := {"type": "start", "mode": "royale", "lives": 1, "stage": "rooftops", "size": "big", "you": 0, "teams": 0,
		"time_limit_frames": 0, "fighters": fighters, "out": []}
	s._on_text(JSON.stringify(start))
	check(main._fighting() and not main._watching_out(), "in it")
	s.state.fighters[0].action = Fighter.Action.ELIMINATED
	check(not main._fighting(), "out: the touch controls and Auto play go")
	check(main._watching_out(), "and you watch")
	check(not main._out_buttons(), "Leave waits a moment")
	main._out_msec = Time.get_ticks_msec() - MAIN.OUT_LEAVE_MSEC
	if main._out_msec > 0: # not in a test run younger than that
		check(main._out_buttons(), "then it shows")
	s.state.match_over = true
	check(not main._watching_out() and not main._fighting(), "over: the result panel")
	# A timed match: nobody is ever out of it, whatever the frame says.
	start["mode"] = "timed"
	start["time_limit_frames"] = 36000
	s._on_text(JSON.stringify(start))
	s.state.fighters[0].action = Fighter.Action.RESPAWNING
	check(main._fighting() and not main._watching_out(), "a timed match goes on")
	main.free()


## The ring closes on the middle, so that is where the fight you are watching ends up: the
## knocked-out screen's buttons stay left of it.
func test_the_knocked_out_buttons_stay_off_the_middle() -> void:
	check(40.0 + 2.0 * MAIN.OUT_BUTTON.x + 24.0 < 1920.0 * 0.36, "both fit left of the closed ring")


## The line is worked out on the frame somebody goes out, so that frame's knock-outs count already.
func test_your_place_is_right_on_the_frame_of_the_knock_out_itself() -> void:
	for room: bool in [true, false]:
		var main := MAIN.new()
		main._arena = ArenaView.new()
		main._out_msec = 1 # no buzz
		var rules := MatchRules.battle_royale(StageDefinition.rooftops(), 1)
		var s := Simulation.create_initial_state(rules, 8, 3)
		var session := Recorder.new()
		if room:
			main._mode = MAIN.Mode.ROOM
			main._room_session = session
			session.phase = RoomSession.Phase.PLAYING
			session.state = s
			session.rules = rules
			session.my_fighter = 0
		else:
			main._mode = MAIN.Mode.PRACTICE
			main._royale = true
			main._state = s
			main._rules = rules
		Standings.watch(null)
		var order := PackedInt32Array()
		for step: Array in [[10, 5], [20, 0], [30, 2]]: # frame, who goes out on it
			s.frame = step[0]
			s.fighters[step[1]].action = Fighter.Action.ELIMINATED
			order.append(step[1])
			session.out_order = order
			main._refresh_out(s, rules, 0)
			if step[0] >= 20:
				check(main._arena.status_small[0].begins_with("You placed 7th of 8."), "frame %d, room %s: %s" % [step[0], room, main._arena.status_small[0]])
		Standings.watch(null)
		main._arena.free()
		main.free()


## A mode the server turns down ("update_needed") isn't kept for the next room.
func test_the_mode_is_remembered_only_once_the_room_has_it() -> void:
	var before := [GameSettings.room_mode, GameSettings.room_lives]
	GameSettings.room_mode = "timed"
	var main := MAIN.new()
	var s := Recorder.new()
	s.my_id = 0
	s.host_id = 0
	main._mode_tapped = "royale"
	main._send_room_choices(s)
	check_eq([GameSettings.room_mode, main._mode_tapped], ["timed", "royale"], "asked for, not there yet")
	# Already remembered as royale, so that taking it writes nothing to the player's real file.
	GameSettings.room_mode = "royale"
	s.mode = "royale"
	main._send_room_choices(s)
	check_eq([GameSettings.room_mode, main._mode_tapped], ["royale", ""], "the room has it")
	s.host_id = 1
	main._mode_tapped = "timed"
	main._send_room_choices(s)
	check_eq(main._mode_tapped, "", "no longer the host: nothing to remember")
	main.free()
	GameSettings.room_mode = before[0]
	GameSettings.room_lives = before[1]


## The HUD edges the plate of the team with the most left in it, not of the best single fighter.
func test_the_leading_team_of_a_royale_has_the_most_lives_left() -> void:
	var teams := PackedInt32Array([1, 1, 1, 1, 2, 2, 2, 2])
	var rules := MatchRules.battle_royale(StageDefinition.rooftops(), 2, PackedInt32Array(), teams)
	var s := Simulation.create_initial_state(rules, 8, 3)
	check_eq(Standings.leading_team(s, rules), 0, "level at the start")
	for i in 8:
		s.fighters[i].stocks = 1 if i > 3 else 0
		if i in [1, 2, 3]:
			s.fighters[i].action = Fighter.Action.ELIMINATED
	s.fighters[0].stocks = 2
	s.fighters[4].kos = 12
	check_eq(Standings.leading_team(s, rules), 2, "four lives between them beat one fighter with two")
	s.fighters[0].stocks = 4
	check_eq(Standings.leading_team(s, rules), 2, "level on lives: the KOs")
	s.fighters[0].kos = 12
	check_eq(Standings.leading_team(s, rules), 0, "level on both")
	for f in s.fighters:
		f.action = Fighter.Action.ELIMINATED
	check_eq(Standings.leading_team(s, rules), 0, "nobody left")
	var timed := MatchRules.room(StageDefinition.rooftops(), 10, PackedInt32Array(), teams)
	check_eq(Standings.leading_team(s, timed), 0, "a timed match, level on KOs and falls")
	s.fighters[0].falls = 1
	check_eq(Standings.leading_team(s, timed), 2, "fewer falls")
	s.fighters[0].kos = 13
	check_eq(Standings.leading_team(s, timed), 1, "more KOs")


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
	rules.ring_end_close_frames = 60
	s.frame = 100000
	for i in 2:
		check_eq(ArenaView.ring_banner(s, rules, i), ArenaView.RING_GONE, "closed to nothing: no inside to send fighter %d to" % i)
	check_eq(ArenaView.ring_banner(s, rules, -1), "", "nor a watcher")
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
