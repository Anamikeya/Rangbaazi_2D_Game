extends "res://tests/test_case.gd"
## The match's effects (ArenaView, audit round "match-vfx"): the effect list's cap, damage numbers
## that never share a place, a KO's direction and confetti, the Guts heal number, the final KO's
## beat, the punch-in, and the arena moods. All watched from the state alone, headless.


func _view(n: int) -> ArenaView:
	var rules := MatchRules.new()
	rules.stage = StageDefinition.by_id("rooftops")
	var view := ArenaView.new()
	view.rules = rules
	view.state = Simulation.create_initial_state(rules, n, 3)
	view._watch_fx()
	return view


func _step(view: ArenaView) -> void:
	var inputs := PackedInt32Array()
	inputs.resize(view.state.fighters.size())
	Simulation.advance(view.state, view.rules, inputs)


func _kinds(view: ArenaView, kind: String) -> Array:
	return view._fx.filter(func(fx: Dictionary) -> bool: return fx["kind"] == kind)


func test_every_effect_goes_through_one_cap_that_keeps_the_knock_outs() -> void:
	var view := _view(2)
	view._fx.clear()
	view._push_fx({"kind": "ko", "x": 0.0, "y": 0.0, "age": 0, "life": 50, "color": Color.WHITE, "size": 1.0})
	view._push_fx({"kind": "soul", "i": 0, "x": 0.0, "y": 0.0, "age": 0, "life": 80, "color": Color.WHITE, "size": 1.0})
	for k in ArenaView.FX_CAP * 3:
		view._add_fx("hit", float(k), 0.0, 14, "", 1.0)
		view._add_spawn(0, 0.0, 0.0, 0)
		view._add_damage(k % 2, float(k) * 5.0, 0.0, 30, true, true)
	check_eq(view._fx.size(), ArenaView.FX_CAP, "the list stops at the cap, whichever way an effect is started")
	check_eq(_kinds(view, "ko").size(), 1, "the KO burst is still there")
	check_eq(_kinds(view, "soul").size(), 1, "and the knocked-out fighter's rise")
	view.free()


func test_damage_numbers_never_share_a_place() -> void:
	var view := _view(4)
	view._fx.clear()
	# Four fighters in a pile take a hit each on the same frame.
	for i in 4:
		view._add_damage(i, 1.0 + 0.1 * i, 0.0, 7)
	var numbers := _kinds(view, "dmg")
	check_eq(numbers.size(), 4, "a number each")
	for a in 4:
		for b in range(a + 1, 4):
			var apart := absf(float(numbers[a]["x"]) - float(numbers[b]["x"])) >= 1.4 or absf(float(numbers[a]["y"]) - float(numbers[b]["y"])) >= 0.55
			check(apart, "numbers %d and %d are apart (%.2f, %.2f) (%.2f, %.2f)" % [a, b, numbers[a]["x"], numbers[a]["y"], numbers[b]["x"], numbers[b]["y"]])
	# A second hit on the same fighter joins its number; a tick joins without starting it over.
	view._add_damage(0, 1.0, 0.0, 5)
	check_eq(_kinds(view, "dmg").size(), 4, "a combo adds to the number")
	check_eq(int(numbers[0]["amount"]), 12, "7 and 5 read 12")
	numbers[0]["age"] = 30
	view._add_damage(0, 1.0, 0.0, 1, false)
	check_eq(int(numbers[0]["amount"]), 13, "a tick is added quietly")
	check_eq(int(numbers[0]["age"]), 30, "without starting the number over")
	# Knocked out: the number goes at once.
	view._fade_damage(0)
	check(int(numbers[0]["age"]) >= int(numbers[0]["life"]) - 5, "a KO clears the number off the burst")
	view.free()


func test_a_ring_out_points_back_into_the_arena_and_throws_confetti() -> void:
	var view := _view(2)
	_step(view)
	var zone := view.rules.stage.blast_zone
	view._fx.clear()
	view._specks.clear()
	# Fighter 1 was last seen at the right blast line, and has now fallen.
	view._seen[1][4] = Fx.to_float(zone.max_x) - 0.2
	view._seen[1][5] = 3.0
	view.state.fighters[1].falls += 1
	view.state.fighters[1].stocks -= 1
	view.state.frame += 1
	view._watch_fx()
	var kos := _kinds(view, "ko")
	check_eq(kos.size(), 1, "one KO burst")
	if kos.size() == 1:
		check_eq(kos[0]["dir"], Vector2(-1.0, 0.0), "off the right side: it points left, into the arena")
	check_eq(_kinds(view, "soul").size(), 0, "a ring-out has no rise")
	check(view._specks.count >= 30, "confetti flies (%d specks)" % view._specks.count)
	check(view._shake >= 20.0 and view._shake_dir.x < 0.0, "the shake goes that way too")
	check_eq(view._feed.size(), 1, "and the feed says who")
	# In place (well inside): no direction, and the killing blow is shown.
	view._fx.clear()
	view._seen[0][4] = 0.0
	view._seen[0][5] = 0.0
	view._seen[0][0] = 60
	view._poses[0] = ["idle", 0, 1]
	view.state.fighters[0].falls += 1
	view.state.frame += 1
	view._watch_fx()
	kos = _kinds(view, "ko")
	check(kos.size() == 1 and kos[0]["dir"] == Vector2.ZERO, "knocked out where they stood: no direction")
	check_eq(_kinds(view, "soul").size(), 1, "their body rises")
	check_eq(_kinds(view, "impact").size(), 1, "and the blow that did it gets its sparks")
	view.free()


func test_guts_shows_the_health_it_gives_back() -> void:
	var view := _view(2)
	_step(view)
	view._watch_fx()
	view._fx.clear()
	var f := view.state.fighters[0]
	view._seen[0][0] = 50      # josh last frame
	view._seen[0][14] = 0      # no armor last frame
	f.josh = 20
	f.guts_used = true
	f.armor_frames = 30
	view.state.frame += 1
	view._watch_fx()
	var numbers := _kinds(view, "dmg")
	check_eq(numbers.size(), 1, "one number")
	if numbers.size() == 1:
		check(bool(numbers[0]["heal"]) and int(numbers[0]["amount"]) == 30, "+30, as a heal")
	# A life-steal hit lowers josh too, but is no Guts: no heal number.
	view._fx.clear()
	view._seen[1][0] = 50
	view.state.fighters[1].josh = 40
	view.state.frame += 1
	view._watch_fx()
	check_eq(_kinds(view, "dmg").size(), 0, "health back from anything else shows no number")
	view.free()


func test_the_final_beat_plays_once_a_match() -> void:
	var view := _view(2)
	view._specks.clear()
	view.final_ko_beat(Vector2(2.0, 1.0), 0)
	var specks := view._specks.count
	check(specks > 40, "confetti and streaks (%d)" % specks)
	check(view._punch >= 0.09 and view._flash >= 1.0 and view._shake >= 18.0, "a punch-in, a flash and a shake")
	view.final_ko_beat(Vector2(2.0, 1.0), 0)
	check_eq(view._specks.count, specks, "a second call does nothing")
	view.final_ko_beat(Vector2.ZERO, -1)
	check_eq(view._specks.count, specks, "nor a third, for a draw")
	view.free()


func test_shake_and_flash_settings_are_respected() -> void:
	var view := ArenaView.new()
	view.shake_enabled = false
	check(not view.flash_enabled, "until it has a setting of its own, the flash follows the shake setting")
	view.add_camera_punch(0.1)
	check_eq(view._punch, 0.0, "no punch-in with the shake off")
	view.flash_enabled = true
	view.shake_enabled = false
	check(view.flash_enabled, "once set, the flash keeps its own setting")
	view.shake_enabled = true
	view.add_camera_punch(0.05)
	view.add_camera_punch(0.02)
	check(is_equal_approx(view._punch, 0.05), "a smaller punch than is running changes nothing")
	view.add_camera_punch(9.0)
	check(view._punch <= 0.2, "and it is capped")
	view._shake_to(8.0, Vector2(3.0, 0.0))
	view._shake_to(4.0, Vector2(0.0, 1.0))
	check(view._shake == 8.0 and view._shake_dir == Vector2(1.0, 0.0), "the bigger shake keeps its direction")
	view.free()


func test_the_arena_mood_follows_its_sky() -> void:
	check_eq(ArenaView.ambient_for(Color("1b1429"), ""), ArenaView.AMBIENT_FIREFLIES, "a night sky: fireflies")
	check_eq(ArenaView.ambient_for(Color("dcebf0"), ""), ArenaView.AMBIENT_MOTES, "daylight: dust motes")
	check_eq(ArenaView.ambient_for(Color("8b1d2c"), ""), ArenaView.AMBIENT_EMBERS, "a red sky: embers")
	check_eq(ArenaView.ambient_for(Color("7ec4a8"), ""), ArenaView.AMBIENT_LEAVES, "a green one: leaves")
	check_eq(ArenaView.ambient_for(Color("dcebf0"), "none"), 0, "an arena can ask for nothing")
	check_eq(ArenaView.ambient_for(Color("1b1429"), "leaves"), ArenaView.AMBIENT_LEAVES, "or say what it wants")
	check(ArenaView.AMBIENT_MAX <= 40, "never more than 40 of them")


func test_the_shadow_stays_on_the_surface_below() -> void:
	var view := _view(2)
	var stage := view.rules.stage
	var floor_top := stage.platforms[0].max_y
	var x := (stage.platforms[0].min_x + stage.platforms[0].max_x) / 2
	check_eq(view._surface_below(x, floor_top + Fx.from_int(1)), Simulation.top_below(stage, x, floor_top + Fx.from_int(1))[0], "the same answer as the sim's query")
	check_eq(view._surface_below(stage.blast_zone.max_x, Fx.from_int(5)), ArenaView.NO_SURFACE, "past the floor's end there is nothing below")
	check(Simulation.top_below(stage, stage.blast_zone.max_x, Fx.from_int(5)).is_empty(), "as the sim says")
	view.free()
