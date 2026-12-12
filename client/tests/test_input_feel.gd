extends TestCase
## The feel pass on input and menus (audit input-touch-2/13, ui-ux-1..5): the input filter's tap
## latch and early-press buffer against the real sim, the safe-area arithmetic, button roles and
## press sizes, the haptics switch, and the result screen's reveal curves.


func _duel() -> GameState:
	var rules := MatchRules.new().with_health()
	var s := Simulation.create_initial_state(rules, 2, 1)
	var xs := [-3, 3] # metres
	for i in 2:
		var f := s.fighters[i]
		f.pos_x = Fx.from_int(xs[i])
		f.pos_y = 0
		f.vel_x = 0
		f.vel_y = 0
		f.grounded = true
	return s


func _step(s: GameState, rules: MatchRules, buttons: int) -> void:
	Simulation.advance(s, rules, PackedInt32Array([buttons, 0]))


## Counts how many attacks fighter 0 starts while `presses` (frame -> held buttons, tapped buttons)
## are played through a filter (with the fighter: the early-press buffer on).
func _attacks(presses: Dictionary, frames: int, buffered: bool) -> int:
	var rules := MatchRules.new().with_health()
	var s := _duel()
	var filter := InputFilter.new()
	var started := 0
	var was_attacking := false
	var last_frame := -1
	for t in frames:
		var p: Array = presses.get(t, [0, 0])
		var f := s.fighters[0]
		_step(s, rules, filter.step(int(p[0]), int(p[1]), f if buffered else null))
		var attacking := f.action == Fighter.Action.ATTACK
		if attacking and (not was_attacking or f.action_frame < last_frame):
			started += 1
		was_attacking = attacking
		last_frame = f.action_frame if attacking else -1
	return started


func test_a_tap_shorter_than_a_tick_is_still_sent() -> void:
	var filter := InputFilter.new()
	check_eq(filter.step(0, Buttons.LIGHT), Buttons.LIGHT, "a tap pressed and let go between two ticks is sent for one")
	check_eq(filter.step(0, 0), 0, "and only one")


func test_a_quick_second_press_reads_as_a_new_press() -> void:
	var filter := InputFilter.new()
	check_eq(filter.step(Buttons.LIGHT, Buttons.LIGHT), Buttons.LIGHT, "the first press")
	# Let go and pressed again between two ticks: held both times, but tapped again.
	check_eq(filter.step(Buttons.LIGHT, Buttons.LIGHT) & Buttons.LIGHT, 0, "a release first, so the sim sees an edge")
	check_eq(filter.step(Buttons.LIGHT, 0) & Buttons.LIGHT, Buttons.LIGHT, "then the press")
	check_eq(filter.step(Buttons.LIGHT, 0) & Buttons.LIGHT, Buttons.LIGHT, "and it stays held")


func test_holding_a_button_is_passed_through() -> void:
	var filter := InputFilter.new()
	for t in 10:
		check_eq(filter.step(Buttons.RIGHT, 0) & Buttons.RIGHT, Buttons.RIGHT, "held right on tick %d" % t)


func test_a_press_the_sim_takes_is_not_sent_twice() -> void:
	# One jab from idle: taken at once, never replayed.
	check_eq(_attacks({2: [Buttons.LIGHT, Buttons.LIGHT]}, 90, true), 1, "one press from idle is one attack")
	# Held for a long time: still one.
	var held := {}
	for t in range(2, 60):
		held[t] = [Buttons.LIGHT, Buttons.LIGHT if t == 2 else 0]
	check_eq(_attacks(held, 120, true), 1, "a held button is one attack")


func test_an_early_press_comes_out_once() -> void:
	# Find how long the first jab keeps the fighter busy.
	var rules := MatchRules.new().with_health()
	var s := _duel()
	_step(s, rules, Buttons.LIGHT)
	var busy := 1
	while s.fighters[0].action == Fighter.Action.ATTACK and busy < 200:
		_step(s, rules, 0)
		busy += 1
	check(busy > 4 and busy < 200, "the jab ends (%d ticks)" % busy)
	# A second press three ticks before it ends: lost without the buffer, one more attack with it.
	var presses := {0: [Buttons.LIGHT, Buttons.LIGHT], busy - 3: [Buttons.LIGHT, Buttons.LIGHT]}
	check_eq(_attacks(presses, busy + 60, false), 1, "without the buffer the early press is lost")
	check_eq(_attacks(presses, busy + 60, true), 2, "with it the early press comes out, once")
	# Far too early: not kept.
	var far := {0: [Buttons.LIGHT, Buttons.LIGHT], 1: [Buttons.LIGHT, Buttons.LIGHT]}
	if busy - 1 > InputFilter.WINDOW + 2:
		check_eq(_attacks(far, busy + 60, true), 1, "a press more than WINDOW ticks early is dropped")
	# Held from the early press until after: still exactly one more.
	var long := {0: [Buttons.LIGHT, Buttons.LIGHT]}
	for t in range(busy - 3, busy + 20):
		long[t] = [Buttons.LIGHT, Buttons.LIGHT if t == busy - 3 else 0]
	check_eq(_attacks(long, busy + 80, true), 2, "an early press held on is one attack, not two")


func test_can_take() -> void:
	var s := _duel()
	var f := s.fighters[0]
	check(InputFilter.can_take(f, Buttons.LIGHT), "idle takes a jab")
	check(InputFilter.can_take(f, Buttons.JUMP), "on the ground takes a jump")
	f.hit_stop = 3
	check(not InputFilter.can_take(f, Buttons.LIGHT), "frozen in hit-stop takes nothing")
	f.hit_stop = 0
	f.dodge_cooldown = 5
	check(not InputFilter.can_take(f, Buttons.DODGE), "no dodge on cooldown")
	f.dodge_cooldown = 0
	f.grounded = false
	f.air_jumps_left = 0
	check(not InputFilter.can_take(f, Buttons.JUMP), "no jump in the air with none left")


func test_safe_insets() -> void:
	# A 2400x1080 phone with a 90 px cut-out on the left, shown as a 2400x1080 viewport.
	var a := UiTheme.insets_for(Vector2(2400, 1080), Rect2(90, 0, 2310, 1080), Vector2(2400, 1080), 20.0)
	check_eq(a.x, 90.0, "the left inset")
	check_eq(a.z, 90.0, "the right matches the left, so the layout stays even")
	check_eq(a.y, 0.0, "no top inset")
	# The viewport is half the window's pixels: insets halve.
	var b := UiTheme.insets_for(Vector2(2400, 1080), Rect2(90, 0, 2220, 1040), Vector2(1200, 540), 0.0)
	check_eq(b.x, 45.0, "scaled to viewport units")
	check_eq(b.w, 20.0, "the bottom inset (a gesture bar)")
	# No report: the minimum only.
	var c := UiTheme.insets_for(Vector2(1920, 1080), Rect2(), Vector2(1920, 1080), 20.0)
	check_eq(c, Vector4(20, 0, 20, 0), "nothing reported")
	# Nonsense is capped at a fifth of the screen.
	var d := UiTheme.insets_for(Vector2(1920, 1080), Rect2(1000, 0, 920, 1080), Vector2(1920, 1080), 0.0)
	check(d.x <= 1920 * 0.2 + 0.01, "a stray report is capped")


func test_button_roles_and_press_sizes() -> void:
	var b := Button.new()
	b.text = "Back"
	check_eq(UiFx.sound_of(b), "back", "Back sounds like going back")
	b.text = "Fight as Shan"
	check_eq(UiFx.sound_of(b), "click", "an ordinary button clicks")
	UiTheme.make_primary(b)
	check_eq(UiFx.sound_of(b), "confirm", "a primary button confirms")
	b.toggle_mode = true
	b.remove_meta(&"ui_sound")
	check_eq(UiFx.sound_of(b), "toggle", "a chip toggles")
	b.free()
	check(UiFx.press_scale(100.0) < 1.0 and UiFx.press_scale(100.0) >= 0.9, "a small button dips a little")
	check(UiFx.press_scale(1600.0) > UiFx.press_scale(100.0), "a wide one dips less (the same few pixels)")


func test_haptics_switch() -> void:
	var before := GameSettings.haptics
	GameSettings.haptics = false
	var sent := UiFx.haptics_sent
	UiFx.haptic("ko")
	check_eq(UiFx.haptics_sent, sent, "off: nothing is sent")
	GameSettings.haptics = true
	UiFx.haptic("ko")
	check_eq(UiFx.haptics_sent, sent + 1, "on: a pulse")
	check_eq(UiFx.last_haptic, "ko", "the kind")
	UiFx.haptic("tap")
	check_eq(UiFx.haptics_sent, sent + 1, "a weaker pulse doesn't cut a stronger one short")
	UiFx.haptic("nonsense")
	check_eq(UiFx.haptics_sent, sent + 1, "an unknown kind is nothing")
	GameSettings.haptics = before


func test_result_reveal_curves() -> void:
	check(ResultScreen.rise_offset(0.0) > 50.0, "the panel starts below its place")
	check(absf(ResultScreen.rise_offset(ResultScreen.RISE_SEC)) < 0.01, "and ends on it")
	check(absf(ResultScreen.rise_offset(5.0)) < 0.01, "and stays")
	check_eq(ResultScreen.title_scale(0.0), ResultScreen.TITLE_FROM, "the headline starts big")
	check_eq(ResultScreen.title_scale(2.0), 1.0, "and lands at its size")
	check_eq(ResultScreen.counted(7, -0.1), 0, "a count waits for its row")
	check_eq(ResultScreen.counted(7, ResultScreen.COUNT_SEC), 7, "and reaches its value")
	check_eq(ResultScreen.counted(7, 10.0), 7, "and stops there")
	var mid := ResultScreen.counted(7, ResultScreen.COUNT_SEC / 2.0)
	check(mid > 0 and mid < 7, "passing through the numbers between (%d)" % mid)
	check_eq(ResultScreen.counted(0, 1.0), 0, "nothing to count")
	check(ResultScreen.CONFETTI <= 80, "the confetti is capped")
	check_eq(FighterStage.pop_scale(1.0), 1.0, "a fighter's pop ends at its size")
	check(FighterStage.pop_scale(0.0) < 1.0, "and starts small")


func test_suggested_name() -> void:
	var n := MenuScreen.suggested_name("Abhipray", 7)
	check_eq(n, "Abhipray07", "the fighter's name and two digits")
	check(MenuScreen.suggested_name("A very long fighter name", 123).length() <= 12, "never past 12 letters")
	check_eq(GameSettings.clean_name(n), n, "already clean")
