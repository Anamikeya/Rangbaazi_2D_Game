extends TestCase
## The last knock-out's beat (audit combat-feel-5, match-vfx-1, ui-ux-1): FinishBeat's hold, skip
## and reveal; and CombatHaptics, the pulses for your own fighter, against the real sim.


func test_the_result_is_held_back_then_revealed_once() -> void:
	var beat := FinishBeat.new()
	check(not beat.track(false, 1000), "a running match starts nothing")
	check(not beat.showing(1000), "and shows no result")
	check(beat.track(true, 2000), "the first refresh of a finished match starts the beat")
	check(not beat.track(true, 2016), "and only that one")
	check(beat.held(2016), "the panel is held back")
	check(not beat.showing(2016) and not beat.take_reveal(2016), "so nothing is shown or revealed yet")
	check(beat.held(2000 + FinishBeat.HOLD_MSEC - 1), "until the hold is up")
	var after := 2000 + FinishBeat.HOLD_MSEC
	check(beat.showing(after), "then the result shows")
	check(beat.take_reveal(after), "and is revealed")
	check(not beat.take_reveal(after + 16), "once")
	check(FinishBeat.HOLD_MSEC >= 1600 and FinishBeat.HOLD_MSEC <= 2000, "the hold is 1.6 to 2 s")
	check(FinishBeat.HOLD_MSEC < RoomSession.RESULT_TICKS * 1000 / 60 / 4, "a small part of a room's result time")


func test_a_tap_skips_the_hold_but_not_the_press_that_landed_the_blow() -> void:
	var beat := FinishBeat.new()
	beat.track(true, 5000)
	check(not beat.skip(5000 + FinishBeat.SKIP_AFTER_MSEC - 1), "a press right after the blow doesn't skip")
	check(beat.held(5000 + FinishBeat.SKIP_AFTER_MSEC - 1), "the hold goes on")
	check(beat.skip(5000 + FinishBeat.SKIP_AFTER_MSEC), "a later one does")
	check(beat.showing(5000 + FinishBeat.SKIP_AFTER_MSEC), "and the result shows at once")
	check(not beat.skip(5600), "with nothing held, a press is not a skip")
	check(beat.take_reveal(5600), "the reveal still happens once")


func test_a_new_match_starts_the_beat_afresh_and_the_smoke_never_waits() -> void:
	var beat := FinishBeat.new()
	beat.track(true, 100)
	beat.skip(100 + FinishBeat.SKIP_AFTER_MSEC)
	beat.take_reveal(600)
	beat.track(false, 700) # play again
	check(not beat.showing(700) and not beat.skipped and not beat.revealed, "play again clears it")
	check(beat.track(true, 9000) and beat.held(9001), "and the next match's end is held again")
	var instant := FinishBeat.new()
	instant.instant = true
	check(instant.track(true, 100), "the smoke test's match end is still noted")
	check(not instant.held(100) and instant.showing(100) and instant.take_reveal(100), "but its result shows on the same refresh")


## Two fighters 0.8 m apart, facing each other, where the match put them.
func _duel(rules: MatchRules) -> GameState:
	var s := Simulation.create_initial_state(rules, 2, 1)
	s.fighters[1].pos_x = s.fighters[0].pos_x + Fx.ratio(8, 10)
	s.fighters[1].pos_y = s.fighters[0].pos_y
	s.fighters[0].facing = 1
	return s


## Plays `frames` of fighter 0 holding `buttons` from the fight's start, and returns the pulses
## each side's watcher asked for.
func _pulses(buttons: int, frames: int) -> Array:
	var rules := MatchRules.new().with_health()
	var s := _duel(rules)
	var mine := CombatHaptics.new()
	var theirs := CombatHaptics.new()
	var got: Array = [[], []]
	mine.observe(s, 0)
	theirs.observe(s, 1)
	for t in frames:
		var press := buttons if s.frame >= 60 and s.frame % 30 == 0 else 0
		Simulation.advance(s, rules, PackedInt32Array([press, 0]))
		for side in 2:
			var kind: String = (mine if side == 0 else theirs).observe(s, side)
			if kind != "":
				(got[side] as Array).append(kind)
	return got


func test_a_jab_buzzes_lightly_for_the_one_who_lands_it_and_more_for_the_one_hit() -> void:
	var was := GameSettings.haptics
	GameSettings.haptics = true
	var got := _pulses(Buttons.LIGHT, 110)
	GameSettings.haptics = was
	check((got[0] as Array).has("hit"), "landing a jab is a 'hit' pulse, got %s" % [got[0]])
	check(not (got[0] as Array).has("hurt"), "the one who lands it is not 'hurt'")
	check((got[1] as Array).has("hurt"), "taking it is a 'hurt' pulse, got %s" % [got[1]])
	check(not (got[1] as Array).has("hit"), "the one hit did not land anything")


func test_a_heavy_is_a_heavy_pulse_on_both_sides() -> void:
	var was := GameSettings.haptics
	GameSettings.haptics = true
	var got := _pulses(Buttons.HEAVY, 130)
	GameSettings.haptics = was
	check((got[0] as Array).has("heavy"), "landing a heavy is a 'heavy' pulse, got %s" % [got[0]])
	check((got[1] as Array).has("heavy"), "taking one too, got %s" % [got[1]])


func test_knock_outs_and_pick_ups_pulse_and_one_frame_pulses_once() -> void:
	var rules := MatchRules.new().with_health()
	var s := _duel(rules)
	var watch := CombatHaptics.new()
	check_eq(watch.observe(s, 0), "", "the first look at a match is silent")
	s.frame += 1
	s.fighters[0].weapon = 3
	check_eq(watch.observe(s, 0), "pickup", "a weapon in your empty hand")
	check_eq(watch.observe(s, 0), "", "the same frame seen again adds nothing")
	s.frame += 1
	s.fighters[0].kos += 1
	check_eq(watch.observe(s, 0), "ko", "a knock-out you scored")
	s.frame += 1
	s.fighters[0].falls += 1
	s.fighters[0].hit_count += 1
	check_eq(watch.observe(s, 0), "ko", "being knocked out outranks the hit that did it")
	s.frame += 1
	s.fighters[1].hit_count += 1
	s.fighters[1].last_hit_by = 0
	check_eq(watch.observe(s, 0), "", "someone else's hit on someone else is not yours")
	s.frame += 1
	s.fighters[1].hit_count += 1
	s.fighters[1].last_hit_by = 1
	check_eq(watch.observe(s, 0), "hit", "your shot landing is (offline, by last_hit_by)")
	# A new match (the frame goes back) and a watcher (no fighter) are silent.
	s.frame = 0
	s.fighters[0].falls = 0
	check_eq(watch.observe(s, 0), "", "a new match starts silent")
	check_eq(watch.observe(s, -1), "", "a watcher feels nothing")
	check_eq(watch.observe(null, 0), "", "no match, nothing")


func test_vibration_off_sends_nothing() -> void:
	var was := GameSettings.haptics
	var rules := MatchRules.new().with_health()
	var s := _duel(rules)
	var watch := CombatHaptics.new()
	watch.observe(s, 0)
	GameSettings.haptics = false
	var sent := UiFx.haptics_sent
	s.frame += 1
	s.fighters[0].falls += 1
	watch.observe(s, 0)
	check_eq(UiFx.haptics_sent, sent, "Settings' Vibration off: no pulse is sent")
	GameSettings.haptics = true
	UiFx._haptic_msec = -100000
	s.frame += 1
	s.fighters[0].falls += 1
	watch.observe(s, 0)
	check_eq(UiFx.haptics_sent, sent + 1, "on: one pulse")
	check_eq(UiFx.last_haptic, "ko", "the knock-out's")
	GameSettings.haptics = was


## Without the permission every pulse on Android fails with a log warning, so vibration silently
## never worked in the app (found by the phone bench, 2026-12-23).
func test_every_android_build_may_vibrate() -> void:
	var cfg := ConfigFile.new()
	check_eq(cfg.load("res://export_presets.cfg"), OK, "the export presets load")
	var android := 0
	for section in cfg.get_sections():
		if section.ends_with(".options") or cfg.get_value(section, "platform", "") != "Android":
			continue
		android += 1
		check(cfg.get_value(section + ".options", "permissions/vibrate", false) == true, "%s has the vibrate permission" % cfg.get_value(section, "name"))
	check(android == 2, "both Android presets are checked (%d)" % android)
