extends "res://tests/test_case.gd"
## The effects' particle pool (client/game/particles.gd): its arrays never grow, ordinary specks
## stop short of the cap and important ones always get in, and specks move, fall and die on time.


func test_the_pool_is_made_once_and_never_grows() -> void:
	var p := Particles.new()
	check_eq(p.x.size(), Particles.CAP, "the arrays are CAP long from the start")
	for i in Particles.CAP * 3:
		p.emit(0.0, 0.0, 0.1, 0.0, 30.0, 0.1, Color.WHITE)
	check_eq(p.count, Particles.SOFT_CAP, "ordinary specks stop at the soft cap")
	check(not p.emit(0.0, 0.0, 0.0, 0.0, 30.0, 0.1, Color.WHITE), "and the next one is dropped")
	for i in Particles.CAP * 2:
		check(p.emit(1.0, 1.0, 0.0, 0.0, 30.0, 0.1, Color.RED, Particles.SHARD, 0.0, 1.0, 0.0, true), "an important speck always gets in")
	check_eq(p.count, Particles.CAP, "the pool is full, not over")
	check_eq(p.x.size(), Particles.CAP, "and the arrays are the size they were")
	check_eq(p.colour.size(), Particles.CAP, "colours too")
	p.clear()
	check_eq(p.count, 0, "clear empties it")


func test_specks_move_fall_slow_and_die() -> void:
	var p := Particles.new()
	p.emit(0.0, 5.0, 0.2, 0.0, 10.0, 0.1, Color.WHITE, Particles.DOT, 0.01, 0.5)
	p.emit(3.0, 0.0, 0.0, 0.1, 4.0, 0.2, Color.WHITE, Particles.ROUND, 0.0, 1.0, 0.05)
	p.step()
	check(is_equal_approx(p.x[0], 0.1), "drag halves the speed before the move (%.3f)" % p.x[0])
	check(is_equal_approx(p.y[0], 4.99), "gravity pulls it down (%.3f)" % p.y[0])
	check(is_equal_approx(p.size[1], 0.25), "a puff grows")
	p.step()
	p.step()
	check_eq(p.count, 2, "both alive after 3 frames")
	p.step()
	check_eq(p.count, 1, "the 4-frame one is gone")
	check(is_equal_approx(p.life[0], 10.0), "and the other one is still the first")
	for i in 10:
		p.step()
	check_eq(p.count, 0, "all gone after their lives")


func test_a_dead_speck_is_replaced_by_the_last() -> void:
	var p := Particles.new()
	p.emit(1.0, 0.0, 0.0, 0.0, 2.0, 0.1, Color.WHITE)
	p.emit(2.0, 0.0, 0.0, 0.0, 9.0, 0.1, Color.WHITE)
	p.emit(3.0, 0.0, 0.0, 0.0, 9.0, 0.1, Color.BLUE)
	p.step()
	p.step()
	check_eq(p.count, 2, "one died")
	check(is_equal_approx(p.x[0], 3.0) and p.colour[0] == Color.BLUE, "the last live one took its slot, whole")
	check(is_equal_approx(p.age[0], 2.0), "with its age")


func test_a_burst_stays_inside_its_fan() -> void:
	var p := Particles.new()
	p.burst(0.0, 0.0, 50, 0.1, 0.3, PI / 2.0, 0.4, 20.0, 0.1, Color.WHITE)
	check_eq(p.count, 50, "50 specks")
	for k in p.count:
		var v := Vector2(p.vx[k], p.vy[k])
		check(v.length() >= 0.099 and v.length() <= 0.301, "speed in range (%.3f)" % v.length())
		check(absf(v.angle() - PI / 2.0) <= 0.401, "thrown upwards, within the spread")
	var r := p.rand()
	check(r >= 0.0 and r < 1.0, "rand is in [0, 1)")


# ---- what ArenaView starts them for ----

func _view(n: int) -> ArenaView:
	var rules := MatchRules.new()
	rules.stage = StageDefinition.by_id("rooftops")
	var view := ArenaView.new()
	view.rules = rules
	view.state = Simulation.create_initial_state(rules, n, 3)
	view._watch_fx()
	return view


func _crate(view: ArenaView, slot: int, x: int, y: int, grounded: bool) -> void:
	var p: Prop = view.state.props[slot]
	p.kind = Weapons.PROP_BOX
	p.pos_x = x
	p.pos_y = y
	p.grounded = grounded


func test_two_crates_side_by_side_are_each_their_own() -> void:
	var view := _view(2)
	var top: FxRect = view.rules.stage.platforms[0]
	var x := (top.min_x + top.max_x) / 2
	_crate(view, 0, x, top.max_y, true)
	_crate(view, 1, x + Fx.ONE, top.max_y, true)
	view._watch_props(1)
	view._specks.clear()
	view._fx.clear()
	for k in 5:
		view._watch_props(1)
	check_eq(view._specks.count, 0, "no planks while both are still there")
	check_eq(view._fx.size(), 0, "and no ring")
	view.state.props[1].clear()
	view._watch_props(1)
	check_eq(view._specks.count, 10, "planks for the one that was opened")
	check_eq(view._fx.size(), 1, "and its ring")
	view.free()


func test_a_crate_lands_with_a_thump_without_the_sims_word_for_it() -> void:
	# A room's props carry no `grounded`: the landing is told by its foot on a platform's top.
	var view := _view(2)
	var top: FxRect = view.rules.stage.platforms[0]
	var x := (top.min_x + top.max_x) / 2
	_crate(view, 0, x, top.max_y + Fx.ONE / 2, false)
	view._watch_props(1)
	view._fx.clear()
	_crate(view, 0, x, top.max_y, false)
	view._watch_props(1)
	check_eq(view._fx.size(), 1, "a ring where it landed")
	view._watch_props(1)
	check_eq(view._fx.size(), 1, "once")
	view.free()


func test_a_fall_nobody_caused_is_nobodys_ko() -> void:
	var view := _view(2)
	view.state.frame += 1
	view.state.fighters[0].falls += 1
	view._watch_fx()
	check_eq(view._feed.size(), 1, "the feed has it")
	check_eq(int(view._feed[0]["killer"]), -1, "with no killer")
	check(not view._ko_scored.has(1), "and the other's KO counter doesn't flash")
	view.free()


func test_a_room_fighter_gets_its_dust_from_where_it_moved() -> void:
	# A room's frames carry positions only: no speeds, no air jumps left.
	var view := _view(2)
	var f: Fighter = view.state.fighters[0]
	view._specks.clear()
	f.grounded = false
	f.pos_y += Fx.ONE / 4
	view.state.frame += 1
	view._watch_fx()
	check(view._specks.count > 0, "dust for a jump")
	f.pos_y += Fx.ONE / 50
	view.state.frame += 1
	view._watch_fx()
	view._fx.clear()
	f.pos_y += Fx.ONE / 4
	view.state.frame += 1
	view._watch_fx()
	check_eq(view._fx.filter(func(fx: Dictionary) -> bool: return fx["kind"] == "airjump").size(), 1, "a ring for an air jump")
	view.free()


func test_the_final_beat_is_for_a_ko_that_has_just_happened() -> void:
	var view := _view(2)
	view._knocked_out(0, 1, 3.0, 1.0, 40, Color.RED)
	check(view._last_ko_set and view._last_ko_frame == view.state.frame, "the KO's frame is kept")
	check(view.state.frame + 600 - view._last_ko_frame > ArenaView.FINAL_KO_WITHIN, "a minute later it is stale")
	# A view whose first sight of a match is its end plays no beat.
	var late := ArenaView.new()
	late.rules = view.rules
	late.state = Simulation.create_initial_state(view.rules, 2, 3)
	late.state.frame = 900
	late.state.match_over = true
	late._watch_fx()
	late._specks.clear()
	late.final_ko_beat(Vector2.ZERO, 0)
	check_eq(late._specks.count, 0, "nothing on arriving at a finished match")
	late.free()
	view.free()


func test_damage_numbers_come_in_few_sizes() -> void:
	var view := _view(2)
	var seen := {}
	for ppm in range(30, 80):
		view._ppm = float(ppm)
		seen[view._damage_zoom()] = true
	check_eq(seen.size(), 3, "three zoom steps over the whole camera range")
	view.free()
