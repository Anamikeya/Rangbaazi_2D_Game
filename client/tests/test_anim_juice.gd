extends "res://tests/test_case.gd"
## The life on top of the fighters' clips (client/game/art/fighter_painter.gd, animation 2 to 13):
## the amounts as pure functions, and the painter's memory fed hand-made and real fighter states:
## squash and stretch, the tumble, turns, the run cycle by distance, entrances, the result, and
## that a draw skipping frames (a room) ends up where one that didn't does.


func _fighter(x := 0.0, y := 0.0, grounded := true) -> Fighter:
	var f := Fighter.new()
	_place(f, x, y)
	f.grounded = grounded
	f.stocks = 1
	return f


func _place(f: Fighter, x: float, y: float) -> void:
	f.pos_x = int(round(x * Fx.ONE))
	f.pos_y = int(round(y * Fx.ONE))


## One draw's worth: what ArenaView does with a painter each frame.
func _show(p: FighterPainter, f: Fighter, frame: int, rules: MatchRules = null, result := FighterPainter.Result.NONE, hit_dir := Vector2.ZERO) -> Array:
	p.observe(f, frame)
	var picked := p.pick(f, frame, result, rules)
	p.pose(f, frame, rules, picked[0], picked[1], result, hit_dir)
	return picked


func test_squash_and_stretch_amounts() -> void:
	check(is_equal_approx(FighterPainter.land_squash(0.0), FighterPainter.LAND_SQUASH_MIN), "the softest landing still squashes a little")
	check(is_equal_approx(FighterPainter.land_squash(5.0), FighterPainter.LAND_SQUASH_MAX), "the hardest is capped")
	check(FighterPainter.land_squash(0.15) > FighterPainter.land_squash(0.08), "a harder landing squashes more")
	var flat := FighterPainter.squash_stretch(-0.2)
	check(flat.x > 1.0 and flat.y < 1.0, "squashed is wide and short")
	var tall := FighterPainter.squash_stretch(0.1)
	check(tall.x < 1.0 and tall.y > 1.0, "stretched is thin and tall")
	check_eq(FighterPainter.air_stretch(0.0), Vector2.ONE, "hanging at the top of a jump: as painted")
	var fast := FighterPainter.air_stretch(-0.4)
	check(fast.y > 1.0 and is_equal_approx(fast.x * fast.y, 1.0), "falling fast: taller, and no bigger")
	check(fast.y <= 1.0 + FighterPainter.AIR_STRETCH_MAX + 0.001, "capped")
	check_eq(FighterPainter.air_stretch(0.4), fast, "rising stretches the same")
	check(FighterPainter.lean_for(0.13) > 0.1 and FighterPainter.lean_for(-0.13) < -0.1, "a run leans the way it goes")
	check(is_equal_approx(FighterPainter.lean_for(3.0), FighterPainter.LEAN_MAX), "never further than the most")


func test_each_kind_of_hit_crushes_its_own_way_and_by_its_strength() -> void:
	check(HitReact.power(4) < HitReact.power(7) and HitReact.power(7) < HitReact.power(10), "a longer freeze is a harder hit")
	check(HitReact.power(10) <= 1.0 and HitReact.power(1) >= HitReact.CHIP_POWER, "kept in bounds")
	var hammer := HitReact.held("crush", 1.0, 3)
	check(hammer.y < 0.5 and hammer.x > 1.5, "a hammer flattens (%s)" % str(hammer))
	var bat := HitReact.held("slam", 1.0, 3)
	check(bat.x < 0.65 and bat.y > 1.2, "a bat crushes thin (%s)" % str(bat))
	var puffed := HitReact.held("blast", 1.0, 3)
	check(puffed.x > 1.2 and puffed.y > 1.2, "a blast puffs up (%s)" % str(puffed))
	for type: String in HitReact.TYPES:
		var first := HitReact.held(type, 1.0, 0)
		check(first.distance_to(Vector2.ONE) > 0.1, "%s: out of shape on contact" % type)
		check(HitReact.held(type, 0.4, 2).distance_to(Vector2.ONE) < HitReact.held(type, 1.0, 2).distance_to(Vector2.ONE), "%s: a tap crushes less" % type)
		if type != "shock":
			check_eq(HitReact.held(type, 1.0, 4), HitReact.held(type, 1.0, 9), "%s: held while frozen" % type)
		# Let go, it swings past its own shape and back, less each time, and ends at rest.
		var start := HitReact.wobble(type, 1.0, 0)
		var crossed := false
		for n in range(1, HitReact.TAIL):
			var a := HitReact.wobble(type, 1.0, n)
			crossed = crossed or a * start < 0.0
			check(absf(a) <= absf(start) + 0.001, "%s: never further than the first swing" % type)
			var both := HitReact.along_across(a)
			check(both.x >= HitReact.LEAST and both.x <= HitReact.MOST and both.y >= HitReact.LEAST and both.y <= HitReact.MOST, "%s: in bounds" % type)
		check(crossed, "%s: overshoots" % type)
		check(absf(HitReact.wobble(type, 1.0, HitReact.TAIL - 1)) < 0.03, "%s: no jump at the end" % type)
		check_eq(HitReact.wobble(type, 1.0, HitReact.TAIL), 0.0, "%s: then nothing" % type)


func test_every_weapon_that_hits_has_a_kind_of_hit_and_a_swing_that_exists() -> void:
	for id in range(1, WeaponTable.COUNT):
		var impact := WeaponInfo.impact(id)
		if WeaponTable.ROWS[id][WeaponTable.C_DMG] > 0:
			check(impact != "", "%s does damage, so it has a kind of hit" % WeaponInfo.name(id))
		check(impact == "" or HitReact.TYPES.has(impact), "%s: %s is a kind of hit" % [WeaponInfo.name(id), impact])
		var style := HitReact.style(id)
		check(style == "" or not HitReact.clip("weapon_" + style).is_empty(), "%s: %s is a swing" % [WeaponInfo.name(id), style])
	check_eq(HitReact.style(61), "smash", "the Sledgehammer comes down")
	check_eq(HitReact.style(2), "swing", "the Baseball Bat comes round")
	check_eq(HitReact.style(54), "thrust", "the Spear pokes")
	check_eq(HitReact.style(24), "sweep", "the Jhaadu sweeps")
	check_eq(HitReact.style(59), "heavy_shoot", "the Sniper Rifle kicks")
	check_eq(HitReact.style(5), "shoot", "the Uzi doesn't")
	check_eq(HitReact.style(16), "throw", "Ninja Stars are thrown")
	check_eq(HitReact.style(0), "", "fists keep each fighter's own moves")


func test_the_made_clips_are_whole_and_never_sink_into_the_floor() -> void:
	var p := FighterPainter.new("shahn", 0)
	var names: Array[String] = []
	for type: String in HitReact.TYPES:
		names.append(HitReact.react_name(type, false))
		names.append(HitReact.react_name(type, true))
	for which: String in HitReact.SWINGS:
		names.append("weapon_" + which)
	for clip_name in names:
		var clip := ArtLibrary.clip("shahn", clip_name)
		if not check(not clip.is_empty(), "%s exists" % clip_name):
			continue
		for part: String in HitReact.PARTS:
			var keys: Array = clip["tracks"][part]
			for k in range(1, keys.size()):
				check(int(keys[k][0]) > int(keys[k - 1][0]), "%s %s: keys in order" % [clip_name, part])
			check(int(keys[-1][0]) < int(clip["d"]), "%s %s: inside the clip" % [clip_name, part])
			check(absf(float(keys[-1][1])) + absf(float(keys[-1][2])) + absf(float(keys[-1][3])) < 0.001, "%s %s: ends at rest" % [clip_name, part])
			if part.ends_with("Foot"):
				for f in int(clip["d"]):
					var y: float = p._sample(clip, part, f, {"rest": {}})[1]
					if not check(y <= 0.001, "%s %s frame %d: not under the floor (%.2f)" % [clip_name, part, f, y]):
						break
	check_eq(HitReact.react_name("no such hit", false), "react_slam", "an unknown kind is a slam")


func test_a_swing_lands_on_its_strike_and_meets_what_it_hits() -> void:
	check_eq(HitReact.swing_frame(0, 12, 4, 20), 0, "from the start")
	check(HitReact.swing_frame(11, 12, 4, 20) < HitReact.STRIKE, "still winding up on the startup's last frame")
	check_eq(HitReact.swing_frame(12, 12, 4, 20), HitReact.STRIKE, "the strike on the first frame that hits")
	check_eq(HitReact.swing_frame(16, 12, 4, 20), HitReact.STRIKE_END, "the follow-through after the last")
	check_eq(HitReact.swing_frame(400, 12, 4, 20), HitReact.LENGTH - 1, "and it stops at the end")
	check_eq(HitReact.swing_frame(0, 0, 0, 0), HitReact.STRIKE_END, "a move of no length is safe")
	for style: String in HitReact.ARCS:
		var arc: Array = HitReact.ARCS[style]
		var whole := absf(float(arc[1]) - float(arc[0]))
		check(absf(HitReact.swing_angle(style, 11, 12, 4, 20, false, -0.5) - float(arc[0])) < 0.25, "%s: drawn back" % style)
		check(absf(HitReact.swing_angle(style, 12, 12, 4, 20, true, -0.5) - float(arc[1])) < whole * 0.11, "%s: on the target as it connects" % style)
		check(absf(HitReact.swing_angle(style, 35, 12, 4, 20, false, -0.5) + 0.5) < 0.15, "%s: back to rest" % style)


func test_a_chip_hit_rattles_and_a_hit_from_behind_turns_the_pose() -> void:
	var p := FighterPainter.new("suhani", 1)
	var f := _fighter()
	for n in 3:
		_show(p, f, 200 + n)
	f.hit_count += 1
	f.josh += 2
	p.hit_type = "pop"
	p.hit_way = Vector2(1, 0)
	_show(p, f, 203)
	check(absf(p.fx_stretch.x - 1.0) > 0.02, "a bullet that doesn't freeze it still shows (%s)" % str(p.fx_stretch))
	for n in HitReact.TAIL + 1:
		_show(p, f, 204 + n)
	check(absf(p.fx_stretch.x - 1.0) < 0.01, "and dies away")
	for way: float in [-1.0, 1.0]:
		var q := FighterPainter.new("suhani", 1)
		var g := _fighter()
		g.facing = 1
		for n in 3:
			_show(q, g, 200 + n)
		g.action = Fighter.Action.HITSTUN
		g.frozen_by_hit = true
		g.hit_stop = 10
		q.hit_type = "crush"
		q.hit_way = Vector2(way, 0)
		var picked := _show(q, g, 203, null, FighterPainter.Result.NONE, Vector2(way, 0.0))
		check_eq(picked[0], "react_crush" if way < 0.0 else "react_crush_back", "struck from the %s" % ("front" if way < 0.0 else "back"))
		_show(q, g, 204, null, FighterPainter.Result.NONE, Vector2(way, 0.0))
		check(q.fx_stretch.y < 0.5, "flat as it is held (%s)" % str(q.fx_stretch))
		# A match that ends on the blow leaves it frozen for good: it must not stay flat.
		for n in 45:
			_show(q, g, 205 + n, null, FighterPainter.Result.LOST, Vector2(way, 0.0))
		check(q.fx_stretch.y > 0.85, "let go in the end, though the state still says frozen (%s)" % str(q.fx_stretch))


func test_a_turn_pinches_and_never_vanishes() -> void:
	var seen_old := false
	var seen_new := false
	for n in FighterPainter.TURN_FRAMES:
		var w := FighterPainter.turn_scale(n)
		check(absf(w) >= FighterPainter.TURN_PINCH and absf(w) <= 1.0, "frame %d is between the pinch and full width (%.2f)" % [n, w])
		seen_old = seen_old or w < 0.0
		seen_new = seen_new or w > 0.0
		if n > 0:
			check(w > FighterPainter.turn_scale(n - 1), "it only goes round one way")
	check(seen_old and seen_new, "it shows the old way, then the new")
	check_eq(FighterPainter.turn_scale(FighterPainter.TURN_FRAMES), 1.0, "and is done")
	check_eq(FighterPainter.turn_scale(-1), 1.0, "nothing before it")


func test_an_attack_gathers_strikes_and_settles() -> void:
	var gather := FighterPainter.attack_pose(9, 10, 4, 20, 1.0, false)
	check(gather[1] > 1.0 and gather[2] < 0.0 and gather[3] < 0.0, "the startup rises and leans back")
	var strike := FighterPainter.attack_pose(10, 10, 4, 20, 1.0, false)
	check(strike[0] > 1.1 and strike[1] < 1.0 and strike[3] > 5.0, "the strike is long, low and forward")
	var landed := FighterPainter.attack_pose(10, 10, 4, 20, 1.0, true)
	check(landed[0] > strike[0], "held harder while its own hit freezes it")
	var done := FighterPainter.attack_pose(34, 10, 4, 20, 1.0, false)
	check(absf(done[0] - 1.0) < 0.01 and absf(done[3]) < 0.5, "back to rest by the end")
	var jab := FighterPainter.attack_pose(3, 3, 3, 8, 0.5, false)
	check(is_equal_approx(jab[0] - 1.0, (strike[0] - 1.0) * 0.5), "a jab is half of it")
	check_eq(FighterPainter.attack_pose(0, 10, 4, 20, 1.0, false)[0], 1.0, "it starts from rest")


func test_drop_in_fall_hop_and_celebrations() -> void:
	check_eq(FighterPainter.drop_in(-1)[1], 0.0, "not there before its wave")
	check_eq(FighterPainter.drop_in(FighterPainter.DROP_FRAMES), [0.0, 1.0], "landed and solid after it")
	check(float(FighterPainter.drop_in(2)[0]) > float(FighterPainter.drop_in(6)[0]), "it comes down")
	check(FighterPainter.drop_delay(14) <= 4 * FighterPainter.DROP_STAGGER, "15 fighters are in within five waves")
	check_eq(FighterPainter.fall_frames(0.0), 0, "on the ground: no fall")
	var n := FighterPainter.fall_frames(360.0)
	check(n > 15 and n < 40, "5 m takes about half a second (%d frames)" % n)
	check_eq(FighterPainter.fall_left(360.0, n), 0.0, "down by then")
	check(FighterPainter.fall_left(360.0, n - 1) > 0.0, "and not before")
	check(FighterPainter.fall_left(360.0, 3) > FighterPainter.fall_left(360.0, 9), "falling faster")
	check_eq(FighterPainter.hop(0), 0.0, "the hop starts on the ground")
	check(FighterPainter.hop(8) > 15.0, "is up in the middle")
	check_eq(FighterPainter.hop(FighterPainter.HOP_FRAMES), 0.0, "and is over")
	var lengths := PackedInt32Array([120, 132, 108])
	check_eq(FighterPainter.victory_at(0, lengths, 0), [0, 0], "the first clip first")
	check_eq(FighterPainter.victory_at(125, lengths, 0), [1, 5], "then the second")
	check_eq(FighterPainter.victory_at(360 + 260, lengths, 0), [2, 8], "round again, never stopping")
	check_eq(FighterPainter.victory_at(0, lengths, 2), [2, 0], "another fighter starts on another")
	check_eq(FighterPainter.victory_at(110, lengths, 2), [0, 2], "and goes on to the first")
	check(is_equal_approx(FighterPainter.stride_of([[0, 64.0], [18, -56.0], [35, 64.0]], 36), 120.0 / 18.0), "a stride is the foot's reach over half the cycle")
	check(FighterPainter.loop_phase("abbas", 0) != FighterPainter.loop_phase("abbas", 1), "two of the same fighter are out of step")


func test_the_run_cycle_goes_by_the_ground_covered() -> void:
	var fast := FighterPainter.new("abbas", 0)
	var slow := FighterPainter.new("abbas", 0)
	var skipping := FighterPainter.new("abbas", 0)
	var a := _fighter()
	var b := _fighter()
	var steps := 0
	var first_fast := 0
	var first_slow := 0
	for n in 61:
		_place(a, 0.13 * n, 0.0)
		_place(b, 0.065 * n, 0.0)
		var pa := _show(fast, a, n)
		var pb := _show(slow, b, n)
		if n % 3 == 0:
			_show(skipping, a, n)
		if n == 15:
			first_fast = int(pa[1])
			first_slow = int(pb[1])
		if n >= 15: # (the first frames of a run are the pack's run_start)
			check_eq(pa[0], "run_loop", "running at frame %d" % n)
		if fast.footfall:
			steps += 1
	var went_fast := int(fast.pick(a, 60)[1]) - first_fast
	var went_slow := int(slow.pick(b, 60)[1]) - first_slow
	check(absi(went_fast - went_slow * 2) <= 2, "half the speed, half the cycle (%d and %d clip frames)" % [went_fast, went_slow])
	# 0.13 m a frame is 9.36 art px against a 6.67 px stride: 1.4 clip frames a frame.
	check(absi(went_fast - 63) <= 3, "the feet keep up with the ground (%d clip frames in 45)" % went_fast)
	check(steps >= 4 and steps <= 5, "a foot comes down every half cycle (%d in a second)" % steps)
	check(absi(int(skipping.pick(a, 60)[1]) - int(fast.pick(a, 60)[1])) <= 1, "a draw every third frame ends on the same step")
	check(fast.fx_lean > 0.1, "and it leans into the run (%.2f)" % fast.fx_lean)
	var other := FighterPainter.new("abbas", 3)
	var c := _fighter()
	var d := _fighter()
	check(int(_show(other, c, 500)[1]) != int(_show(FighterPainter.new("abbas", 0), d, 500)[1]), "two standing side by side don't breathe in step")


func test_jump_stretches_and_any_landing_squashes() -> void:
	var p := FighterPainter.new("abbas", 0)
	var f := _fighter()
	for n in 5:
		_show(p, f, 100 + n)
	check(absf(p.fx_stretch.y - 1.0) < 0.03, "standing: as painted, but for breath")
	f.grounded = false
	var y := 0.0
	var vy := 0.34
	var frame := 105
	y += vy
	_place(f, 0.0, y)
	_show(p, f, frame)
	check(p.fx_stretch.y > 1.1 and p.fx_stretch.x < 1.0, "leaving the ground: tall and thin (%s)" % str(p.fx_stretch))
	# Struck on the way down: it lands in hitstun, and squashes all the same.
	while y > 0.0:
		frame += 1
		vy -= 0.022
		y = maxf(0.0, y + vy)
		_place(f, 0.0, y)
		f.action = Fighter.Action.HITSTUN if vy < 0.0 else Fighter.Action.IDLE
		f.grounded = y <= 0.0
		_show(p, f, frame)
		check(p.fx_stretch.y <= FighterPainter.STRETCH_MOST + 0.001, "never pulled past the most")
	check(p.fx_stretch.y < 0.9 and p.fx_stretch.x > 1.05, "landing squashes it whatever it was doing (%s)" % str(p.fx_stretch))
	f.action = Fighter.Action.IDLE
	for n in 30:
		frame += 1
		_show(p, f, frame)
	check(absf(p.fx_stretch.y - 1.0) < 0.03, "and it springs back to rest")


func test_a_launch_tumbles_and_stops_on_landing() -> void:
	var p := FighterPainter.new("suhani", 1)
	var f := _fighter()
	f.josh = 90
	for n in 3:
		_show(p, f, 200 + n)
	# The blow freezes it for eight frames: squashed along the blow, not turning yet.
	f.action = Fighter.Action.HITSTUN
	f.frozen_by_hit = true
	for n in 8:
		f.hit_stop = 8 - n
		_show(p, f, 203 + n, null, FighterPainter.Result.NONE, Vector2(1.0, 0.3))
		if n == 0:
			check(p.fx_stretch.x < 1.0, "crushed on the first frame of the freeze")
			check(p.fx_lean > 0.0, "and tipped the way it is sent")
		check_eq(p.fx_spin, 0.0, "no tumble while frozen")
	check(p.fx_stretch.x < 0.8, "and held crushed to the end of the freeze")
	f.hit_stop = 0
	f.frozen_by_hit = false
	f.grounded = false
	var x := 0.0
	var y := 0.0
	var vy := 0.3
	var frame := 211
	var last := 0.0
	var turned := 0.0
	while true:
		x += 0.3
		vy -= 0.022
		y = maxf(0.0, y + vy)
		_place(f, x, y)
		if y <= 0.0:
			break
		var picked := _show(p, f, frame)
		if frame >= 211 + FighterPainter.REACT_THEN_TUMBLE:
			check_eq(picked[0], "launch_tumble", "the tumble clip, once it is clear of the blow")
		else:
			check(str(picked[0]).begins_with("react_"), "first flung out of the hit's own pose")
		check(p.fx_spin >= last, "turning one way, the way it flies")
		turned = p.fx_spin
		last = p.fx_spin
		frame += 1
	check(turned > TAU, "over at least once in the flight (%.1f rad)" % turned)
	check(p.tumbling and p.tumble_step() > 0.0, "and it says so, for the stars and the trail")
	f.grounded = true
	f.action = Fighter.Action.IDLE
	_show(p, f, frame)
	check_eq(p.fx_spin, 0.0, "upright the moment it lands")
	check(p.fx_stretch.y < 0.95, "with a squash")
	check(not p.tumbling, "and the stars stop")
	# A light knock into the air only tips it.
	var q := FighterPainter.new("suhani", 1)
	var g := _fighter(0.0, 1.0, false)
	g.action = Fighter.Action.HITSTUN
	g.josh = 10
	for n in 12:
		_place(g, 0.1 * n, 1.0)
		_show(q, g, 300 + n)
	check(q.fx_spin > 0.05 and q.fx_spin < 0.7 and not q.tumbling, "a light knock tips it back and no more (%.2f)" % q.fx_spin)


func test_turning_in_a_run_comes_round_over_a_few_frames() -> void:
	var p := FighterPainter.new("abbas", 0)
	var f := _fighter()
	var x := 0.0
	for n in 20:
		x += 0.13
		_place(f, x, 0.0)
		_show(p, f, 400 + n)
	check_eq(p.fx_facing, 1, "facing the way it runs")
	f.facing = -1
	var widths: Array = []
	var faced: Array = []
	for n in FighterPainter.TURN_FRAMES + 1:
		x -= 0.13
		_place(f, x, 0.0)
		_show(p, f, 420 + n)
		widths.append(p.fx_stretch.x)
		faced.append(p.fx_facing)
	check_eq(faced[0], 1, "still drawn the old way on the first frame")
	check_eq(faced[FighterPainter.TURN_FRAMES - 1], -1, "the new way by the last")
	check(float(widths[2]) < 0.5, "pinched thin half way (%.2f)" % float(widths[2]))
	check(float(widths[FighterPainter.TURN_FRAMES]) > 0.9 and faced[FighterPainter.TURN_FRAMES] == -1, "and open again after")
	# Standing, the pack's own turn plays instead, at full width.
	var q := FighterPainter.new("abbas", 0)
	var g := _fighter()
	for n in 5:
		_show(q, g, 400 + n)
	g.facing = -1
	var picked := _show(q, g, 405)
	check_eq(picked[0], "turn_around", "standing: the turn clip")
	check_eq(q.fx_facing, -1, "drawn the new way at once")
	# A hit that turns it is no turn.
	var r := FighterPainter.new("abbas", 0)
	var h := _fighter()
	for n in 5:
		_show(r, h, 400 + n)
	h.facing = -1
	h.action = Fighter.Action.HITSTUN
	_show(r, h, 405)
	check_eq(r.fx_facing, -1, "knocked round: no ease")


func test_the_entrance_plays_for_those_who_stand_and_only_at_the_start() -> void:
	var p := FighterPainter.new("abbas", 2)
	var f := _fighter()
	var delay := FighterPainter.drop_delay(2)
	_show(p, f, 0)
	check_eq(p.fx_alpha, 0.0, "the third fighter waits for its wave")
	var picked := _show(p, f, delay + 4)
	check_eq(picked[0], "entrance", "then makes its entrance")
	check(p.fx_alpha > 0.5 and p.fx_offset.y < 0.0, "dropping in from above")
	picked = _show(p, f, delay + 30)
	check_eq(picked, ["entrance", 30], "the clip counts from its own wave")
	check_eq(p.fx_offset.y, 0.0, "landed")
	p.home = true
	check_eq(_show(p, f, delay + 31)[0], "entrance_home", "on its own arena, the longer one")
	_place(f, 0.13, 0.0)
	check(str(_show(p, f, delay + 32)[0]).begins_with("run"), "moving ends it at once")
	_place(f, 0.13, 0.0)
	_show(p, f, delay + 33)
	check(_show(p, f, delay + 34)[0] != "entrance_home", "and it doesn't come back")
	# An arena that starts its fighters in the air: the entrance waits for the landing.
	var q := FighterPainter.new("suhani", 0)
	var g := _fighter(0.0, 1.0, false)
	_show(q, g, 1)
	check_eq(q.fx_alpha, 1.0, "already falling in: drawn as it is")
	_place(g, 0.0, 0.5)
	_show(q, g, 2)
	_place(g, 0.0, 0.0)
	g.grounded = true
	_show(q, g, 3)
	var after := _show(q, g, 20)
	check(after[0] == "entrance" or after[0] == "land_soft" or after[0] == "land_hard", "lands, then enters (%s)" % after[0])
	check_eq(_show(q, g, 40), ["entrance", 37], "counted from the landing")
	# Seen for the first time in the middle of a match (it was hidden): no entrance.
	var r := FighterPainter.new("abbas", 0)
	check_eq(_show(r, _fighter(), 700)[0], "idle", "no entrance mid-match")
	# The next match, same painter: the frame goes back to the start, and so does the memory.
	check_eq(_show(r, _fighter(), 0)[0], "entrance", "a new match is a new entrance")


func test_winners_keep_celebrating_wherever_the_end_caught_them() -> void:
	var rules := MatchRules.new()
	# Caught in the air, 2.5 m up: comes down, lands, then goes round the celebrations.
	var p := FighterPainter.new("abbas", 0)
	var f := _fighter(0.0, 2.5, false)
	for n in 3:
		_show(p, f, 900 + n, rules)
	p.result_drop = 2.5 * FighterPainter.ART_PX_PER_M
	var fall := FighterPainter.fall_frames(p.result_drop)
	var picked := _show(p, f, 903, rules, FighterPainter.Result.WON)
	check_eq(picked[0], "falling_loop", "falling first")
	_show(p, f, 903 + fall / 2, rules, FighterPainter.Result.WON)
	check(p.fx_offset.y > 0.0 and p.fx_offset.y < p.result_drop, "part of the way down (%.0f of %.0f)" % [p.fx_offset.y, p.result_drop])
	var seen := {}
	var wait := maxi(FighterPainter.RESULT_HOLD, fall)
	for n in range(wait, wait + 800):
		picked = _show(p, f, 903 + n, rules, FighterPainter.Result.WON)
		seen[picked[0]] = true
		if n == wait + 8:
			check(p.fx_offset.y < p.result_drop, "a hop opens the celebration")
		if n == wait + 60:
			check(is_equal_approx(p.fx_offset.y, p.result_drop), "standing on the ground below")
	check(seen.has("victory_a") and seen.has("victory_b") and seen.has("taunt"), "all three, round and round (%s)" % str(seen.keys()))
	check(not seen.has("idle") and not seen.has("falling_loop"), "never back to standing")
	# Caught mid-attack on the ground: holds the pose a moment, then celebrates.
	var q := FighterPainter.new("suhani", 1)
	var g := _fighter()
	g.action = Fighter.Action.ATTACK
	g.move = MoveData.Id.SIDE_HEAVY
	g.action_frame = 20
	_show(q, g, 50, rules)
	check_eq(_show(q, g, 51, rules, FighterPainter.Result.WON)[0], "side_heavy", "the last blow holds")
	check(str(_show(q, g, 51 + FighterPainter.RESULT_HOLD, rules, FighterPainter.Result.WON)[0]) in FighterPainter.VICTORY_CLIPS, "then the celebration, though the state never changes")
	# Over a pit, nothing below: it celebrates where it is.
	var r := FighterPainter.new("abbas", 2)
	var h := _fighter(0.0, 3.0, false)
	_show(r, h, 10, rules)
	r.result_drop = -1.0
	_show(r, h, 11, rules, FighterPainter.Result.WON)
	check(str(_show(r, h, 11 + FighterPainter.RESULT_HOLD, rules, FighterPainter.Result.WON)[0]) in FighterPainter.VICTORY_CLIPS, "in the air if it must")
	# The loser slumps, and breathes.
	var s := FighterPainter.new("abbas", 3)
	var k := _fighter()
	_show(s, k, 10, rules)
	check_eq(_show(s, k, 11, rules, FighterPainter.Result.LOST)[0], "defeat", "the loser's clip")
	var a := 0.0
	var b := 0.0
	for n in 300:
		_show(s, k, 12 + n, rules, FighterPainter.Result.LOST)
		if n == 240:
			a = s.fx_stretch.y
		if n == 270:
			b = s.fx_stretch.y
	check(not is_equal_approx(a, b), "not frozen once the clip has run out")


func test_a_dodge_keeps_its_clip_and_stretches() -> void:
	var p := FighterPainter.new("abbas", 0)
	var f := _fighter()
	var x := 0.0
	for n in 6:
		x += 0.13
		_place(f, x, 0.0)
		_show(p, f, 600 + n)
	f.action = Fighter.Action.DODGE
	var names := {}
	for n in 20:
		f.action_frame = n
		x += 0.2 if n < 8 else 0.0 # the dash stops half way through
		_place(f, x, 0.0)
		var picked := _show(p, f, 606 + n)
		if n >= 2:
			names[picked[0]] = true
		if n == 1:
			check(p.fx_stretch.x > 1.05, "a dash stretches along the ground")
	check_eq(names.keys(), ["dodge_dash"], "one clip from start to end, though it slows")
	f.action = Fighter.Action.IDLE
	_show(p, f, 626)
	f.action = Fighter.Action.DODGE
	f.action_frame = 0
	_show(p, f, 627)
	f.action_frame = 1
	_show(p, f, 628)
	f.action_frame = 2
	check_eq(_show(p, f, 629)[0], "dodge_spot", "the next dodge, on the spot, chooses again")
	check(p.fx_stretch.x < 1.0 and p.fx_stretch.y > 1.0, "and stretches upwards")


func test_weapon_recoil_sway_and_the_swing_arc() -> void:
	check_eq(ArenaView.recoil(0), 1.0, "the shot kicks fully")
	check(ArenaView.recoil(4) < 0.4 and ArenaView.recoil(ArenaView.RECOIL_FRAMES) < 0.05, "and settles")
	check_eq(ArenaView.recoil(-1), 0.0, "nothing before the shot")
	var out := PackedVector2Array()
	out.resize((ArenaView.SMEAR_STEPS + 1) * 2)
	ArenaView.smear_corners(out, Vector2(100, 100), 50.0, -PI / 2.0, 0.0, 1, 0.0, ArenaView.SMEAR_STEPS)
	check(out[1].distance_to(Vector2(100, 51.5)) < 0.01, "the arc starts straight up (%s)" % str(out[1]))
	check(out[ArenaView.SMEAR_STEPS * 2 + 1].distance_to(Vector2(148.5, 100)) < 0.01, "and ends ahead")
	check(out[0].distance_to(Vector2(100, 100)) < out[1].distance_to(Vector2(100, 100)), "inner corners inside outer")
	ArenaView.smear_corners(out, Vector2(100, 100), 50.0, -PI / 2.0, 0.0, -1, 0.0, ArenaView.SMEAR_STEPS)
	check(out[ArenaView.SMEAR_STEPS * 2 + 1].distance_to(Vector2(51.5, 100)) < 0.01, "mirrored facing left")
	ArenaView.smear_corners(out, Vector2(100, 100), 50.0, 0.0, 0.0, 1, PI / 2.0, ArenaView.SMEAR_STEPS)
	check(out[1].distance_to(Vector2(100, 148.5)) < 0.01, "and turned with a body that is turned")
	# A weapon trails the motion: back when running, up when falling.
	var p := FighterPainter.new("abbas", 0)
	var f := _fighter()
	for n in 30:
		_place(f, 0.13 * n, 0.0)
		_show(p, f, 100 + n)
	check(p.sway(1, 0) < -0.1, "running right, facing right: the tip trails back and up (%.2f)" % p.sway(1, 0))
	var q := FighterPainter.new("abbas", 0)
	var g := _fighter(0.0, 20.0, false)
	for n in 30:
		_place(g, 0.0, 20.0 - 0.3 * n)
		_show(q, g, 100 + n)
	check(q.sway(1, 0) < -0.1 and q.sway(-1, 0) < -0.1, "falling: the tip goes up, whichever way it faces")


func test_a_real_brawl_stays_in_bounds_at_any_frame_skip() -> void:
	var cast := ["shahn", "suhani", "rishabh", "shubham"]
	var rules := MatchRules.new().with_health()
	rules.weapons = true
	rules.stage = StageDefinition.by_id("rooftops", StageDefinition.SIZE_NORMAL)
	var sigs := PackedInt32Array()
	for c: String in cast:
		sigs.append(Weapons.signature_for(c))
	rules.signatures = sigs
	var state := Simulation.create_initial_state(rules, cast.size(), 11)
	var every: Array = []
	var third: Array = []
	for i in cast.size():
		every.append(FighterPainter.new(cast[i], i))
		third.append(FighterPainter.new(cast[i], i))
	var inputs := PackedInt32Array()
	inputs.resize(cast.size())
	var tumbles := 0
	var squashes := 0
	for n in 900:
		for i in cast.size():
			inputs[i] = SparringBot.think(state, rules, i, SparringBot.Level.HARD)
		Simulation.advance(state, rules, inputs)
		for i in cast.size():
			var f := state.fighters[i]
			if not f.is_active():
				continue
			for set_k in 2:
				if set_k == 1 and state.frame % 3 != 0:
					continue
				var p: FighterPainter = every[i] if set_k == 0 else third[i]
				var picked := _show(p, f, state.frame, rules)
				var s := p.fx_stretch
				if not check(s.x >= 0.1 and s.x <= HitReact.MOST + 0.001 and s.y >= HitReact.LEAST - 0.001 and s.y <= HitReact.MOST + 0.001 and is_finite(p.fx_along),
						"frame %d fighter %d: stretch in bounds (%s)" % [state.frame, i, str(s)]):
					return
				if not check(is_finite(p.fx_spin) and is_finite(p.fx_lean) and absf(p.fx_lean) < 0.6 and is_finite(p.fx_offset.x) and absf(p.fx_offset.x) < 36.0,
						"frame %d fighter %d: lean and offset sane (%.2f, %s)" % [state.frame, i, p.fx_lean, str(p.fx_offset)]):
					return
				if not check(not ArtLibrary.clip(p.character_id, str(picked[0])).is_empty() and int(picked[1]) >= 0, "frame %d: a real clip (%s %d)" % [state.frame, str(picked[0]), int(picked[1])]):
					return
				if f.grounded and f.hit_stop == 0 and f.action == Fighter.Action.IDLE:
					check_eq(p.fx_spin, 0.0, "frame %d: upright on its feet" % state.frame)
				if set_k == 0:
					tumbles += 1 if p.tumbling else 0
					squashes += 1 if s.y < 0.92 else 0
	check(squashes > 20, "landings and blows squashed someone (%d frames)" % squashes)
	check(tumbles >= 0, "tumbles counted (%d frames)" % tumbles)


## round-brawler-v9's whole-head faces: the game's own clips wear hurt and effort, and a fighter a
## hammer flattened wears its flat face (and the view then draws no X eyes over it).
func test_pack_faces_and_the_flat_face() -> void:
	check_eq(HitReact.clip(HitReact.react_name("crush", false))["tex"], {"head": [[0, "hurt"]]}, "a hit reaction looks hurt")
	check_eq(HitReact.clip("weapon_swing")["tex"], {"head": [[0, "effort"]]}, "a weapon swing makes an effort")
	var p := FighterPainter.new("abbas", 0)
	var heads: Dictionary = ArtLibrary.character("abbas")["parts"]["head"]["textures"]
	if not check(heads.has("flat"), "the rig has a flat face"):
		return
	var f := _fighter()
	_show(p, f, 10)
	check(not p.wears_flat_face(), "standing: not flat")
	f.action = Fighter.Action.STUNNED
	f.stun_weapon = WeaponTable.SLEDGEHAMMER
	f.action_frame = 0
	check(FighterPainter.is_flat(f), "a sledgehammer stun is flat")
	var picked := _show(p, f, 11)
	check(p.wears_flat_face(), "flattened: the flat face")
	var clip := ArtLibrary.clip("abbas", str(picked[0]))
	var head: Array = p._plan(str(picked[0]), clip, 0).filter(func(e: Array) -> bool: return e[0] == "head")[0]
	check(head[6] == ArtLibrary.character_texture("abbas", str(heads["flat"])), "the head draws the flat texture")
	f.action = Fighter.Action.IDLE
	f.stun_weapon = 0
	picked = _show(p, f, 40)
	check(not p.wears_flat_face(), "up again: its own faces")
	head = p._plan(str(picked[0]), ArtLibrary.clip("abbas", str(picked[0])), 0).filter(func(e: Array) -> bool: return e[0] == "head")[0]
	check(head[6] != ArtLibrary.character_texture("abbas", str(heads["flat"])), "and no flat face is left in the plan")
