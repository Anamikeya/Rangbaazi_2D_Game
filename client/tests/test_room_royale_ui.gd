extends TestCase
## Battle royale in rooms, on screen (docs/design/battle-royale-v1.md, sections 2 and 4): the lobby's
## match chips and Lives slider for the host and the guest's read-only chips, the announcer's lines
## ("5 LEFT", "FINAL 3", "FINAL DUEL") as a banner and a sound, the HUD strip's life pips, and the
## result's lines. Presentation only.


## A lobby as the server sends it: you are the host, or (host false) its first guest. The members
## after the first `people` are CPUs.
func _session(mode: String, members: int, teams := 0, host := true, lives := 3, people := 2) -> RoomSession:
	var s := RoomSession.new("TEST", host, 10, "Raju", "shahn", false)
	_lobby(s, mode, members, teams, host, lives, people)
	return s


func _lobby(s: RoomSession, mode: String, members: int, teams := 0, host := true, lives := 3, people := 2) -> void:
	var players: Array = []
	for i in members:
		players.append({"id": i, "name": "P%d" % i, "cpu": i >= people, "character": "shahn", "team": 1 + i % teams if teams > 0 else 0})
	s._on_text(JSON.stringify({"type": "lobby", "protocol": RoomSession.PROTOCOL_VERSION, "room": "TEST", "phase": "lobby",
		"minutes": 12, "stage": "rooftops", "you": 0 if host else 1, "host": 0, "teams": teams, "mode": mode, "lives": lives, "players": players}))


## The lobby screen, built but not in a tree (the runner has none).
func _screen() -> RoomScreen:
	var screen := RoomScreen.new()
	screen._ready()
	return screen


func test_the_host_picks_the_match_and_the_lives_slider_takes_the_minutes_place() -> void:
	var screen := _screen()
	var s := _session("timed", 4)
	screen.show_lobby(s, "")
	check(screen.match_row().visible and not screen.match_row().is_locked(), "the host has the match chips")
	check_eq(screen.match_row().selected(), 0, "Timed match is lit")
	check(screen._minutes_line.visible and not screen._lives_line.visible, "a timed match has the match length")
	check(not screen.big_arena_chip().visible, "four play the normal level")
	var minutes_high := screen._minutes_line.get_combined_minimum_size().y + screen._minutes_label.get_combined_minimum_size().y
	var asked: Array = []
	screen.mode_changed.connect(func(id: String) -> void: asked.append(id))
	screen.match_row().chip_at(1).pressed.emit()
	screen.match_row().chip_at(0).pressed.emit()
	check_eq(asked, ["royale", "timed"], "each chip asks for its mode")
	_lobby(s, "royale", 4, 0, true, 2)
	screen.show_lobby(s, "")
	check_eq(screen.match_row().selected(), 1, "Battle royale is lit once the server says so")
	check(screen._lives_line.visible and not screen._minutes_line.visible and not screen._minutes_label.visible, "the lives take the minutes' place")
	check_eq(screen._lives_line.get_combined_minimum_size().y + screen._lives_label.get_combined_minimum_size().y, minutes_high, "in the same height")
	check_eq(int(screen.lives_slider().value), 2, "at the room's lives")
	check_eq(screen._lives_label.text, "Lives: 2", "and says so")
	check(screen.big_arena_chip().visible, "a battle royale always plays the big level")
	check(not screen.start_button().disabled, "four can start")
	check_eq(int(screen.lives_slider().min_value), 1, "one life at least")
	check_eq(int(screen.lives_slider().max_value), 5, "five at most")
	screen.free()


func test_a_battle_royale_alone_cannot_start_and_says_why() -> void:
	var screen := _screen()
	var s := _session("timed", 1)
	screen.show_lobby(s, "")
	check(not screen.start_button().disabled, "a timed match can start alone")
	_lobby(s, "royale", 1)
	screen.show_lobby(s, "")
	check(screen.start_button().disabled, "a battle royale can't")
	check_eq(screen.status_text(), RoomScreen.STATUS_PLAYERS, "and the status says what to add")
	_lobby(s, "royale", 1, 2)
	screen.show_lobby(s, "")
	check_eq(screen.status_text(), RoomScreen.STATUS_PLAYERS, "in teams too, before the second team")
	_lobby(s, "royale", 2, 0, true, 3, 1)
	screen.show_lobby(s, "")
	check(not screen.start_button().disabled, "one CPU is enough")
	check(screen.status_text().contains("standing"), "then it says how it is won: %s" % screen.status_text())
	screen.free()


func test_a_drag_of_the_lives_slider_is_not_pulled_back() -> void:
	var screen := _screen()
	var s := _session("royale", 4)
	screen.show_lobby(s, "")
	var asked: Array = []
	screen.lives_changed.connect(func(n: int) -> void: asked.append(n))
	screen.lives_slider().set_value_no_signal(5)
	screen.lives_slider().value_changed.emit(5.0) # (a slider outside a tree doesn't say it moved)
	check_eq(asked, [5], "the slider asks for its lives")
	_lobby(s, "royale", 4, 0, true, 4) # the server, one step behind the thumb
	screen.show_lobby(s, "")
	check_eq(int(screen.lives_slider().value), 5, "the thumb's value stays while the server catches up")
	screen._local_until_msec = 0
	screen.show_lobby(s, "")
	check_eq(int(screen.lives_slider().value), 4, "and after that the server's counts")
	check_eq(asked, [5], "setting it from the server asks for nothing")
	screen.free()


func test_a_refused_battle_royale_puts_the_chip_back() -> void:
	var screen := _screen()
	var s := _session("timed", 4)
	screen.show_lobby(s, "")
	for k in 2:
		# A tap lights the chip by itself (the button group), then asks.
		screen.match_row().select(1)
		screen.match_row().chip_at(1).pressed.emit()
		s._on_text(JSON.stringify({"type": "error", "code": "update_needed", "message": "Someone in the room needs to update the game first."}))
		check_eq(s.phase, RoomSession.Phase.LOBBY, "a refusal is a notice: the room goes on")
		screen._recheck_at = mini(screen._recheck_at, maxi(1, Time.get_ticks_msec())) # its second is up
		screen.show_lobby(s, "")
		check_eq(screen.match_row().selected(), 0, "refusal %d: Timed match is lit again" % (k + 1))
		check(screen.status_text().contains("update the game"), "and the status says why")
	screen.free()


func test_a_guest_sees_the_hosts_match_as_chips() -> void:
	var screen := _screen()
	var s := _session("timed", 4, 0, false)
	screen.show_lobby(s, "")
	check(not screen.match_row().visible and not screen.mode_row().visible and not screen.host_box().visible, "no controls for a guest")
	check(screen.guest_box().visible, "but the host's choices")
	check_eq(screen.guest_chips().map(func(l: Label) -> String: return l.text), ["Timed match", "12 min", "2 CPUs", "Free-for-all"], "a timed match's")
	_lobby(s, "royale", 4, 2, false, 1)
	screen.show_lobby(s, "")
	check_eq(screen.guest_chips().map(func(l: Label) -> String: return l.text), ["Battle royale", "1 life", "2 CPUs", "2 teams"], "a battle royale's")
	_lobby(s, "royale", 4, 2, false, 4)
	screen.show_lobby(s, "")
	check_eq(screen.guest_chips()[1].text, "4 lives", "a change of lives alone is shown")
	screen.free()


func test_the_longest_arena_name_fits_beside_big_arena() -> void:
	var screen := _screen()
	var s := _session("royale", 4)
	for row: Array in ArenaStages.IDS:
		s.stage_id = row[0]
		screen.show_lobby(s, "")
		var w := screen._arena_name.get_combined_minimum_size().x + 18.0 + screen.big_arena_chip().get_combined_minimum_size().x
		check(w <= RoomScreen.COLUMN_WIDTH + 1.0, "%s is %.0f px with its chip" % [screen._arena_name.text, w])
	screen.free()


# ---- the announcer ----

func _royale(n: int, teams := PackedInt32Array()) -> Array:
	var rules := MatchRules.battle_royale(StageDefinition.by_id("rooftops", StageDefinition.SIZE_BIG), 1, PackedInt32Array(), teams)
	return [rules, Simulation.create_initial_state(rules, n, 1)]


## Knocks fighters out for good, `frames` later.
func _out(s: GameState, who: Array, frames := 1) -> void:
	s.frame += frames
	for i: int in who:
		s.fighters[i].action = Fighter.Action.ELIMINATED


func test_the_lines_come_as_the_number_drops_to_them() -> void:
	var m := _royale(7)
	var rules: MatchRules = m[0]
	var s: GameState = m[1]
	var few := ArenaView.LastFew.new()
	check_eq(few.step(s, rules), "", "nothing at the start")
	_out(s, [])
	check_eq(few.step(s, rules), "", "nor with everyone in")
	var said: Array = []
	for i in 6:
		_out(s, [i], 60)
		said.append(few.step(s, rules))
		check_eq(few.step(s, rules), "", "the same frame drawn again says nothing")
	check_eq(said, ["", "5 LEFT", "", "FINAL 3", "FINAL DUEL", ""], "6, 5, 4, 3, 2 and 1 left")
	# The next match starts over, whether or not the screen saw a frame without one.
	var next: GameState = _royale(7)[1]
	few.step(next, rules)
	_out(next, [])
	check_eq(few.step(next, rules), "", "a new match starts quiet")
	_out(next, [0, 1])
	check_eq(few.step(next, rules), "5 LEFT", "and has its own lines")


func test_several_out_at_once_say_only_the_number_left() -> void:
	var cases := {3: "5 LEFT", 4: "", 5: "FINAL 3", 6: "FINAL DUEL", 7: ""}
	for gone: int in cases:
		var m := _royale(8)
		var few := ArenaView.LastFew.new()
		_out(m[1], [])
		few.step(m[1], m[0])
		_out(m[1], range(gone), 40)
		check_eq(few.step(m[1], m[0]), cases[gone], "8 down to %d" % (8 - gone))


func test_a_late_watcher_hears_only_what_happens_next() -> void:
	var m := _royale(8)
	var s: GameState = m[1]
	var few := ArenaView.LastFew.new()
	few.step(GameState.new(8, 0), m[0]) # the empty state a session starts with, at frame 0
	_out(s, [0, 1, 2, 3, 4], 4000)
	check_eq(few.step(s, m[0]), "", "three were left before you came")
	_out(s, [5])
	check_eq(few.step(s, m[0]), "FINAL DUEL", "then one goes while you watch")
	var first := ArenaView.LastFew.new()
	check_eq(first.step(s, m[0]), "", "or with no frame 0 at all")


func test_a_knock_out_taken_back_is_not_announced_twice() -> void:
	var m := _royale(4)
	var s: GameState = m[1]
	var few := ArenaView.LastFew.new()
	_out(s, [], 500)
	few.step(s, m[0])
	_out(s, [2])
	check_eq(few.step(s, m[0]), "FINAL 3", "three left")
	s.frame -= 5
	s.fighters[2].action = Fighter.Action.IDLE
	check_eq(few.step(s, m[0]), "", "rolled back")
	_out(s, [2], 6)
	check_eq(few.step(s, m[0]), "", "and it happens again: once is enough")
	_out(s, [3], 6)
	check_eq(few.step(s, m[0]), "FINAL DUEL", "the next one is said")


func test_a_duel_is_between_two_sides_and_nothing_is_said_after_the_end() -> void:
	var m := _royale(6, PackedInt32Array([1, 1, 1, 2, 2, 2]))
	var s: GameState = m[1]
	_out(s, [0, 1, 4, 5])
	check_eq(ArenaView.last_few_line(s, m[0]), "FINAL DUEL", "one of each team")
	s.fighters[3].action = Fighter.Action.ELIMINATED
	s.fighters[1].action = Fighter.Action.IDLE
	check_eq(ArenaView.last_few_line(s, m[0]), "", "two of one team are no duel")
	var f := _royale(4)
	_out(f[1], [0])
	check_eq(ArenaView.last_few_line(f[1], f[0]), "FINAL 3", "three left")
	(f[1] as GameState).match_over = true
	check_eq(ArenaView.last_few_line(f[1], f[0]), "", "nothing once it is over")
	check_eq(ArenaView.last_few_line(f[1], MatchRules.room(StageDefinition.rooftops(), 10)), "", "nor in a timed match")
	check_eq(ArenaView.last_few_line(null, f[0]), "", "nor without one")


func test_the_line_keeps_under_what_is_already_said() -> void:
	var bar := 90.0
	var alone := ArenaView.last_few_top(bar, 0.0, 0.0)
	check(alone >= bar + 10.0 and alone + ArenaView.LAST_FEW_HEIGHT < 1080.0 * 0.2, "alone, right under the strip (%.0f)" % alone)
	check(ArenaView.last_few_top(bar, bar + 74.0, 0.0) >= bar + 74.0 + 16.0, "under the ring's banner")
	check(ArenaView.last_few_top(bar, bar + 74.0, 270.0) >= 280.0, "under the status lines")


func test_the_sting_goes_with_the_line() -> void:
	var m := _royale(7)
	var s: GameState = m[1]
	var cast := PackedStringArray(["shahn", "shahn", "shahn", "shahn", "shahn", "shahn", "shahn"])
	var sound := SoundDirector.new() # not in the tree: it notes its cues and plays nothing
	sound.trace_on = true
	sound.observe(s, cast, -1, 0, m[0]) # a room's frames say 0 left in a battle royale
	_out(s, [])
	sound.observe(s, cast, -1, 0, m[0])
	check(not sound.trace.has("warning"), "no last-second tick from a clock that isn't there")
	_out(s, [0, 1])
	sound.observe(s, cast, -1, 0, m[0])
	check_eq(sound.trace.count("last_few"), 1, "5 LEFT has its sting")
	_out(s, [2, 3], 60)
	sound.observe(s, cast, -1, 0, m[0])
	check_eq(sound.trace.count("last_few"), 2, "FINAL 3 too, after a skip longer than the sound follows")
	_out(s, [4])
	sound.observe(s, cast, -1, 0, m[0])
	check_eq(sound.trace.count("final_duel"), 1, "and the duel its own")
	_out(s, [5])
	s.match_over = true
	s.winner_index = 6
	sound.observe(s, cast, -1, 0, m[0])
	check_eq(sound.trace.count("last_few") + sound.trace.count("final_duel"), 3, "nothing after the end")
	# A watcher who joins with three left hears none of it.
	sound.observe(null, cast, -1, -1)
	sound.trace.clear()
	var late := _royale(7)
	_out(late[1], [0, 1, 2, 3], 4000)
	sound.observe(late[1], cast, -1, 0, late[0])
	check_eq(sound.trace.count("last_few"), 0, "a late watcher starts quiet")
	sound.free()


# ---- the strip and the result ----

func test_life_pips_fit_the_narrowest_chip() -> void:
	check_eq(ArenaView.pip_gap(3, 17.0, 80.0), 9.0, "room to spare: 9 px apart")
	# Five lives on the narrowest chip, with a two-digit KO count at its foot.
	var end := ArenaView.CHIP_MIN - 5.0 - 22.0 - 9.0
	var gap := ArenaView.pip_gap(5, 17.0, end)
	check(gap >= 4.0, "pips stay apart (%.1f)" % gap)
	check(17.0 + 4.0 * ArenaView.pip_gap(5, 17.0, ArenaView.CHIP_MIN - 9.0) <= ArenaView.CHIP_MIN - 9.0 + 0.01, "and inside the chip")


func test_a_narrow_strip_keeps_those_still_in() -> void:
	var teams := PackedInt32Array()
	teams.resize(15)
	var kos := PackedInt32Array()
	for i in 15:
		kos.append(14 - i + (ArenaView.STILL_IN_FIRST if i >= 12 else 0)) # only the last three are in
	var layout := ArenaView.hud_strip(1300.0, 310.4, teams, 0, kos)
	check(bool(layout["collapsed"]), "1300 px collapses")
	var shown: Array = []
	for item: Dictionary in layout["items"]:
		if item["kind"] == "chip":
			shown.append(int(item["i"]))
	for i: int in [0, 12, 13, 14]:
		check(shown.has(i), "fighter %d is shown (%s)" % [i, shown])


func test_the_longest_winners_line_stays_beside_the_portrait() -> void:
	var font := ThemeDB.fallback_font
	check_eq(ResultScreen.fit_line(font, "Still standing: A and B", 34, 1192.0), ["Still standing: A and B", 34], "a short one is left alone")
	for who: String in ["Abhipraychan", "SUPERMANRAJU", "Wwwwwwwwwwww"]:
		for room: float in [1192.0, 900.0, 500.0]:
			var line := "Still standing: %s, %s, %s and %s" % [who, who, who, who]
			var fitted := ResultScreen.fit_line(font, line, 34, room)
			var w := font.get_string_size(fitted[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fitted[1]).x
			check(w <= room and fitted[1] >= ResultScreen.LINE_MIN, "%s in %d: %d px at size %d" % [who, room, w, fitted[1]])
			check(fitted[0] == line or fitted[0].ends_with("…"), "cut with an ellipsis: %s" % fitted[0])


func test_the_result_says_who_was_still_in() -> void:
	var m := _royale(6, PackedInt32Array([1, 1, 1, 2, 2, 2]))
	var s: GameState = m[1]
	var names := PackedStringArray(["A", "B", "C", "D", "E", "F"])
	_out(s, [3, 4, 5])
	s.match_over = true
	s.winner_index = 0
	check_eq(ResultScreen.standing_line(s, m[0], names), "Still standing: A, B and C", "three of the winning team")
	s.fighters[0].action = Fighter.Action.ELIMINATED
	s.fighters[2].action = Fighter.Action.ELIMINATED
	s.winner_index = 1
	check_eq(ResultScreen.standing_line(s, m[0], names), "Last one standing: B", "one")
	s.winner_index = -1
	check_eq(ResultScreen.standing_line(s, m[0], names), "", "nobody won")
	check_eq(ResultScreen.standing_line(s, MatchRules.room(StageDefinition.rooftops(), 10), names), "", "a timed match has its MVP")
