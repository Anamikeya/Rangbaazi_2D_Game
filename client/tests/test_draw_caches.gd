extends TestCase
## The shortcuts that keep a crowd of 15 fast on a phone must give what the plain way gives: plans
## made on a worker or packed for drawing, HUD chips drawn again only when their key changes, boxes
## from the atlas, platforms as one mesh, and the sim's and the CPUs' cheaper tests.


# ---- fighters' plans ----

func _same_as_plan(p: FighterPainter, clip_name: String, f: int, fast: Array) -> bool:
	var drawn: Array = []
	var hand := Vector2.INF
	var head := Vector2.INF
	for e: Array in p._build_plan(clip_name, p._clip(clip_name), f):
		if e[5]:
			continue
		if e[0] == "frontHand":
			hand = (e[9] as Transform2D).origin
		elif e[0] == "head":
			head = (e[9] as Transform2D).origin
		if e[6] != null:
			drawn.append(e)
	var xf: Array = fast[2]
	if (fast[3] as Array).size() != drawn.size():
		return false
	for n in drawn.size():
		if xf[n] != drawn[n][9] or fast[3][n] != (drawn[n][6] as Texture2D).get_rid() or fast[4][n] != drawn[n][7] \
				or not is_equal_approx(fast[5][n], drawn[n][8]):
			return false
	return (hand == Vector2.INF) == (int(fast[0]) < 0) and (hand == Vector2.INF or xf[fast[0]].origin == hand) \
		and (head == Vector2.INF) == (int(fast[1]) < 0) and (head == Vector2.INF or xf[fast[1]].origin == head)


func test_packed_plan_matches_the_plan() -> void:
	for id: String in ["shahn", "ankit", ArtLibrary.make_mix("abbas", "faiz", "maaz", "simran", "mix")]:
		var p := FighterPainter.new(id, 0)
		for clip_name: String in ["idle", "run_loop", "side_heavy", "launch_tumble", "react_pop"]:
			var meta: Array = p._meta(clip_name)
			for f in range(0, meta[1], 5):
				if not _same_as_plan(p, clip_name, f, p._fast_plan(clip_name, meta[0], f)):
					check(false, "%s %s frame %d: the packed plan differs" % [id, clip_name, f])
					return


func test_plans_made_ahead_match_and_are_handed_over() -> void:
	if not ArtLibrary.threaded():
		return
	# Veer is a strongman: the special power's four clips are made ahead for them alone.
	var painters := [FighterPainter.new("shahn", 0), FighterPainter.new("ankit", 1), FighterPainter.new("shahn", 2), FighterPainter.new("veer", 3)]
	# One frame made by the painter itself first: it must be kept, not replaced.
	var own: Array = painters[0]._fast_plan("idle", painters[0]._meta("idle")[0], 3)
	var warmer := PlanWarmer.new()
	warmer.start(painters)
	var until := Time.get_ticks_msec() + 20000
	while warmer.busy() and Time.get_ticks_msec() < until:
		warmer.step()
		OS.delay_usec(200)
	check(not warmer.busy(), "the warmer finished")
	check(is_same(painters[0]._fasts["idle"][3], own), "a plan already made is kept")
	for p: FighterPainter in painters:
		var frames := 0
		for clips: Array in PlanWarmer.ROUNDS:
			for clip_name: String in clips:
				var meta: Variant = p._meta(clip_name)
				if meta == null:
					# Only a strongman's moves have the special_* clips; everyone has the rest.
					check(clip_name.begins_with("special_") and Powers.for_fighter(p.character_id) == Powers.NONE, "%s has no clip %s" % [p.character_id, clip_name])
					continue
				if clip_name.begins_with("special_"):
					check_eq(p.character_id, "veer", "only the strongman has %s" % clip_name)
				var made: Array = p._fasts.get(clip_name, [])
				check(made.size() == int(meta[1]) and not made.has(null), "%s %s: every frame made (%d of %d)" % [p.character_id, clip_name, made.size(), int(meta[1])])
				frames += made.size()
				for f in range(0, made.size(), 7):
					if made[f] != null and not _same_as_plan(p, clip_name, f, made[f]):
						check(false, "%s %s frame %d: the plan made ahead differs" % [p.character_id, clip_name, f])
						return
		check(frames < FighterPainter.PLAN_LIMIT / 2, "well under the plans a painter keeps")


func test_the_warmer_stops_at_once() -> void:
	var warmer := PlanWarmer.new()
	warmer.start([FighterPainter.new("faiz", 0)])
	for n in 5:
		warmer.step()
	warmer.stop()
	check(not warmer.busy(), "stopped")
	warmer.start([FighterPainter.new("maaz", 0)])
	warmer.step()
	warmer = null # freed with a task running: it waits for it
	check(true, "freed")


# ---- the arena's caches ----

func _arena(n := 15) -> ArenaView:
	var view := ArenaView.new()
	view.rules = MatchRules.new().with_health()
	view.rules.stage = StageDefinition.by_id("rooftops", StageDefinition.SIZE_BIG)
	view.state = Simulation.create_initial_state(view.rules, n, 7)
	view.fighter_characters = PackedStringArray()
	for i in n:
		view.fighter_characters.append("shahn")
	view.room_mode = true
	view.you_index = 0
	view._draws = 1000
	return view


func test_chip_key_changes_with_everything_a_chip_shows() -> void:
	var view := _arena()
	var r := Rect2(10, 10, 60, 58)
	for i in [0, 3]:
		var f: Fighter = view.state.fighters[i]
		check(view.chip_key(r, i) == view.chip_key(r, i), "the same twice")
		var base := view.chip_key(r, i)
		check(view.chip_key(Rect2(11, 10, 60, 58), i) != base, "where it is")
		for change: Array in [["josh", 40], ["kos", 2], ["stocks", 9], ["action", Fighter.Action.ELIMINATED]]:
			var was: int = f.get(change[0])
			f.set(change[0], change[1])
			check(view.chip_key(r, i) != base, "fighter %d's %s" % [i, change[0]])
			f.set(change[0], was)
		check(view.chip_key(r, i) == base, "back as it was")
		for flash: Dictionary in [view._hud_hit, view._stock_lost, view._ko_scored]:
			flash[i] = view._draws - 2
			var early := view.chip_key(r, i)
			check(early != base, "a flash")
			view._draws += 1
			check(view.chip_key(r, i) != early, "a flash moves on every draw")
			view._draws += 100
			check(view.chip_key(r, i) == base, "a flash that is over")
			view._draws -= 101
			flash.clear()
		view._hp_lag[i] = 12.5
		check(view.chip_key(r, i) != base, "the bar's pale part")
		view._hp_lag.erase(i)
		f.josh = view.rules.health - 5 # nearly out: it pulses
		var pulse := view.chip_key(r, i)
		view._draws += 1
		check(view.chip_key(r, i) != pulse, "the low-health pulse moves on every draw")
		view._draws -= 1
		f.josh = 0
	var mine := view.chip_key(r, 0)
	view.state.fighters[0].weapon = WeaponTable.BALTI
	check(view.chip_key(r, 0) != mine, "your weapon")
	view.state.fighters[0].weapon = Weapons.NONE
	view.auto_on = not view.auto_on
	check(view.chip_key(r, 0) != mine, "your AUTO badge")
	view.free()


func test_missing_art_is_asked_for_again() -> void:
	var view := _arena(2)
	view._stage_key = [1]
	view._heads_for = PackedStringArray(["shahn"])
	view.forget_missing_art()
	check(view._stage_key.is_empty() and view._heads_for.is_empty(), "the platforms and the heads are made again")
	view.free()


# ---- shapes ----

func test_box_art_supports_only_what_it_can_draw() -> void:
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(12)
	box.set_border_width_all(3)
	check(BoxArt.supports(box, 40.0), "a plain rounded box")
	check(not BoxArt.supports(box, 40.5), "not a height between pixels")
	check(not BoxArt.supports(box, 400.0), "not one taller than the atlas")
	box.corner_radius_top_left = 4
	check(not BoxArt.supports(box, 40.0), "not uneven corners")
	box.set_corner_radius_all(12)
	box.border_width_left = 1
	check(not BoxArt.supports(box, 40.0), "not an uneven border")
	box.set_border_width_all(3)
	box.shadow_size = 4
	check(not BoxArt.supports(box, 40.0), "not a shadow")


func test_box_art_coverage() -> void:
	var half := Vector2(30, 20)
	check(BoxArt.coverage(Vector2(0, 0), half, 12, 3, 0) == 1.0 and BoxArt.coverage(Vector2(0, 0), half, 12, 3, 1) == 0.0, "the middle is fill")
	check(BoxArt.coverage(Vector2(28.5, 0), half, 12, 3, 1) == 1.0 and BoxArt.coverage(Vector2(28.5, 0), half, 12, 3, 0) == 0.0, "the edge is border")
	check(BoxArt.coverage(Vector2(31, 0), half, 12, 3, 1) == 0.0, "outside is clear")
	check(BoxArt.coverage(Vector2(29.5, 19.5), half, 12, 3, 1) == 0.0, "the corner is cut")
	check(BoxArt.coverage(Vector2(27.0, 0), half, 12, 3, 2) == 1.0, "under a solid border the fill reaches its middle line")
	# Corners bigger than half the height make a pill.
	check(BoxArt.coverage(Vector2(29.5, 0), half, 99, 0, 0) == 1.0 and BoxArt.coverage(Vector2(25, 15), half, 99, 0, 0) == 0.0, "a pill")


func test_stage_mesh_counts() -> void:
	var mesh := StageMesh.new()
	check(mesh.is_empty(), "starts empty")
	mesh.rect(Rect2(0, 0, 4, 4), Color.RED)
	check(mesh.triangles() == 2, "a rectangle")
	mesh.line(Vector2.ZERO, Vector2(10, 0), Color.RED, 3.0)
	check(mesh.triangles() == 20, "a soft-edged line: its body and eight pieces of edge")
	mesh.disc(Vector2.ZERO, 5.0, 2.0, Color.RED)
	check(mesh.triangles() == 20 + StageMesh.DISC_SIDES - 2, "a disc")
	check(mesh._points.size() == mesh._colours.size(), "a colour a point")
	for k in mesh._index:
		if k < 0 or k >= mesh._points.size():
			check(false, "an index outside the points")
			return


# ---- the sim and the CPUs ----

func test_body_overlaps_is_the_hurtbox() -> void:
	var t := FighterTuning.new()
	var f := Fighter.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var hits := 0
	for n in 4000:
		f.pos_x = rng.randi_range(-4, 4) * t.half_width / 2
		f.pos_y = rng.randi_range(-4, 4) * t.height / 4
		var x := rng.randi_range(-4, 4) * t.half_width / 2
		var y := rng.randi_range(-4, 4) * t.height / 4
		var box := FxRect.new(x, y, x + rng.randi_range(0, 3) * t.half_width, y + rng.randi_range(0, 3) * t.height / 2)
		var want := box.overlaps(Simulation.hurtbox(f, t))
		hits += 1 if want else 0
		if Simulation.body_overlaps(box, f, t) != want:
			check(false, "differs at %d" % n)
			return
	check(hits > 100 and hits < 3900, "both answers were tried (%d)" % hits)


func test_think_many_is_think() -> void:
	var stage := StageDefinition.by_id("rooftops", StageDefinition.SIZE_BIG)
	var sigs := PackedInt32Array()
	for i in 15:
		sigs.append(0)
	var rules := MatchRules.battle_royale(stage, 1, sigs)
	var state := Simulation.create_initial_state(rules, 15, 3)
	var who := PackedInt32Array(range(15))
	var differed := 0
	for tick in 900:
		var inputs := PackedInt32Array()
		inputs.resize(15)
		SparringBot.think_many(state, rules, who, SparringBot.Level.HARD, inputs)
		for i in 15:
			if inputs[i] != SparringBot.think(state, rules, i, SparringBot.Level.HARD):
				differed += 1
		if differed > 0:
			check(false, "tick %d" % tick)
			return
		Simulation.advance(state, rules, inputs)


func test_royale_names() -> void:
	var names: PackedStringArray = load("res://game/main.gd").royale_names(PackedStringArray(["shahn", "ankit"]), 3)
	check(names == PackedStringArray([ArtLibrary.fighter_name("shahn"), ArtLibrary.fighter_name("ankit"), "P3"]), str(names))


func test_disc_art_never_shrinks_past_half() -> void:
	check(DiscArt.pick(400.0) == 0, "a huge circle uses the largest")
	for r in range(1, 126):
		var n: int = DiscArt.SIZES[DiscArt.pick(r)]
		check(r * 2.0 <= n - 2.0 * DiscArt.EDGE, "radius %d fits its picture" % r)
		check(n == 16 or n / 2 - 2.0 * DiscArt.EDGE < r * 2.0, "radius %d takes the smallest that fits" % r)
	check(DiscArt.cell(1) == Rect2(0, 256, 128, 128) and DiscArt.cell(4) == Rect2(0, 480, 16, 16), "one column, the largest first")


# ---- shapes made once (FlatShapes) ----

func test_flat_shapes_are_made_once_and_the_right_size() -> void:
	FlatShapes._rings.clear()
	FlatShapes._meshes.clear()
	var tex := FlatShapes._make_ring(100.0, 4.0)
	check(tex.width >= 2 * (100 + 2 + 1), "the ring's picture holds all of it")
	var half := tex.width * 0.5
	check(absf((tex.gradient.offsets[1] + tex.gradient.offsets[2]) * 0.5 * half - 100.0) < 0.01, "the line is centred on the radius")
	# The visible width (half way up each fade) is the width asked for.
	var seen := (tex.gradient.offsets[2] + tex.gradient.offsets[3] - tex.gradient.offsets[0] - tex.gradient.offsets[1]) * 0.5 * half
	check(absf(seen - 4.0) < 0.05, "and as wide as asked, got %.2f" % seen)
	var made := [0]
	var points := func() -> PackedVector2Array:
		made[0] += 1
		return TouchControls._arrow(40.0)
	for n in 3:
		if FlatShapes._meshes.get(["arrow", 0.0]) == null:
			FlatShapes._keep(["arrow", 0.0], FlatShapes.fill_mesh(points.call()))
	check_eq(made[0], 1, "a shape's points are asked for once")
	var box := FlatShapes.outline_mesh(TouchControls._arrow(40.0), 2.5).get_aabb()
	check(box.size.x > 64.0 and box.size.x < 72.0 and box.size.y > 72.0 and box.size.y < 82.0, "the outline hugs the arrow: %s" % box.size)


func test_touch_controls_make_no_polygons() -> void:
	# Every draw_circle, draw_arc, draw_polyline and draw_colored_polygon makes GPU buffers afresh, and
	# these controls are drawn again on every frame a button moves.
	var code := FileAccess.get_file_as_string("res://game/touch_controls.gd")
	for call_name in ["draw_circle(", "draw_arc(", "draw_polyline(", "draw_colored_polygon(", "draw_style_box("]:
		check(not code.contains("\t" + call_name), "touch_controls.gd calls %s" % call_name)


# ---- the overlays' quick ways ----

func test_the_quick_look_never_misses_a_fighter_off_screen() -> void:
	var view := ArenaView.new()
	view.rules = MatchRules.new()
	view.state = Simulation.create_initial_state(view.rules, 4, 1)
	view._ppm = 54.0
	view._origin = Vector2(1200.0, 900.0)
	var screen := Rect2(0.0, 90.0, 2400.0, 990.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var out := 0
	for n in 4000:
		for f in view.state.fighters:
			f.pos_x = rng.randi_range(-Fx.from_int(24), Fx.from_int(24))
			f.pos_y = rng.randi_range(-Fx.from_int(4), Fx.from_int(17))
		var any := false
		for f in view.state.fighters:
			any = any or (f.is_active() and not screen.intersects(view._screen_rect(Simulation.hurtbox(f, view.rules.tuning))))
		if any:
			out += 1
			if not view._anyone_near_edge(screen):
				check(false, "missed one off screen")
				break
	check(out > 100, "the test put some off screen")
	view.free()


func test_text_widths_are_the_fonts_own() -> void:
	var font := ThemeDB.fallback_font
	for text in ["100", "GUTS! 7", "YOU 45%", ""]:
		for size in [22, 26, 30]:
			for again in 2:
				check_eq(ArenaView.text_width(font, text, size), font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x, "%s at %d" % [text, size])


# ---- hazard pictures ----

func test_no_hazard_picture_has_a_white_backdrop() -> void:
	# Nikhil's shutters stood on a solid white box (tools/clear_white.gd takes it out at import).
	for arena in DirAccess.get_directories_at("res://assets/arenas"):
		for hazard: Dictionary in ArtLibrary.arena(arena).get("hazards", []):
			for file: String in (hazard.get("states", {}) as Dictionary).values():
				var image := ArtLibrary._decode("res://assets/arenas/%s/%s" % [arena, file])
				if image == null:
					continue
				image.convert(Image.FORMAT_RGBA8)
				var white := 0
				var seen := 0
				for y in range(0, image.get_height(), 8):
					for x in range(0, image.get_width(), 8):
						var c := image.get_pixel(x, y)
						seen += 1
						if c.a > 0.98 and minf(c.r, minf(c.g, c.b)) > 0.91:
							white += 1
				check(white * 5 < seen, "%s/%s is %d%% solid white" % [arena, file, 100 * white / maxi(1, seen)])
