extends TestCase
## Special powers v1 outside the sim (docs/design/special-powers-v1.md, sections 3 and 4): what is
## drawn for a grab, where the held fighter sits, the Throw button, the sounds. The rules are in
## test_special_powers.gd, the room's bytes in test_protocol.gd.

const THROW := Buttons.DROP_WEAPON


func check_near(actual: float, expected: float, within: float, message: String) -> bool:
	return check(absf(actual - expected) <= within, "%s: expected %s (within %s), got %s" % [message, expected, within, actual])


## Veer (or `thrower`) at 0 facing right, a fighter of `victim` 1 m ahead, on Rookie Rooftops.
func _match(thrower := "veer", victim := "shahn") -> Array:
	var cast := PackedStringArray([thrower, victim])
	var rules := MatchRules.new().with_health()
	rules.stage = StageDefinition.by_id("rooftops", StageDefinition.SIZE_NORMAL)
	rules.powers = RoomSession.powers_of(cast)
	var state := Simulation.create_initial_state(rules, 2, 11)
	for n in 60: # down from the spawn points, past the start
		Simulation.advance(state, rules, PackedInt32Array([0, 0]))
	var a := state.fighters[0]
	var b := state.fighters[1]
	a.pos_x = 0
	b.pos_x = Fx.ONE
	a.facing = 1
	b.facing = -1
	return [rules, state, cast]


## Runs a whole grab: Throw at once, a walk in the carry, Throw again after `carry` frames of it
## (never, if 0). `each` is called after every step with (tick).
func _run(m: Array, carry: int, ticks: int, each: Callable, victim_mashes := false) -> void:
	var rules: MatchRules = m[0]
	var state: GameState = m[1]
	var a := state.fighters[0]
	var carried := 0
	for tick in ticks:
		var press := THROW if tick == 0 else 0
		var other := 0
		if a.action == Fighter.Action.GRAB and a.grab_phase == Powers.PHASE_CARRY:
			carried += 1
			press = Buttons.RIGHT if a.facing > 0 else Buttons.LEFT
			if carry > 0 and carried == carry:
				press |= THROW
			if victim_mashes and tick % 4 < 2:
				other = Buttons.JUMP if tick % 8 < 4 else Buttons.LIGHT
		Simulation.advance(state, rules, PackedInt32Array([press, other]))
		each.call(tick)


func test_the_hold_point_is_read_from_the_strongmans_clips() -> void:
	var veer := FighterPainter.new("veer", 0)
	var grab := veer.hold_point("special_grab", Powers.REACH_FRAMES - 1)
	if not check_eq(grab.size(), 3, "x, y and the turn"):
		return
	check_near(grab[0], 181.0, 0.5, "at arm's length")
	check_near(grab[1], -102.0, 0.5, "at chest height")
	var caught := veer.hold_point("special_grab", Powers.GRAB_FROM)
	check(caught[0] > 150.0 and caught[1] < -60.0, "from the grab's first frame the hands are out (%s)" % [caught])
	var top := veer.hold_point("special_lift", 19)
	check_near(top[0], 0.0, 0.5, "the lift ends overhead")
	check_near(top[1], -286.0, 0.5, "286 px up")
	var start := veer.hold_point("special_lift", 0)
	check_near(start[0], grab[0], 0.5, "the lift starts where the grab caught them")
	check_near(start[1], grab[1], 0.5, "at the same height")
	var carry := veer.hold_point("special_carry", 0)
	check_near(carry[0], top[0], 4.0, "the carry starts where the lift ended: no pop")
	check_near(carry[1], top[1], 4.0, "at the same height")
	check_near(veer.hold_point("special_carry", 40)[1], carry[1], 0.01, "the carry loops")
	var throw_start := veer.hold_point("special_throw", 0)
	check_near(throw_start[1], top[1], 12.0, "the throw starts from overhead")
	# The release point is where the sim lets go: RELEASE_AHEAD, and RELEASE_UP plus the body's middle.
	for id: String in ["veer", "dewashish"]:
		var p := FighterPainter.new(id, 0)
		var power := Powers.for_fighter(id)
		var let_go := p.hold_point("special_throw", Powers.RELEASE_FRAME)
		check_near(let_go[0] / FighterPainter.ART_PX_PER_M, Fx.to_float(Powers.RELEASE_AHEAD[power]), 0.12, "%s lets go as far ahead as the sim does" % id)
		check_near(-let_go[1] / FighterPainter.ART_PX_PER_M, Fx.to_float(Powers.RELEASE_UP[power]) + FighterPainter.BODY_ORIGIN / FighterPainter.ART_PX_PER_M, 0.12,
			"%s lets go as high as the sim does" % id)
	check_near(-carry[1] / FighterPainter.ART_PX_PER_M, Fx.to_float(Powers.HOLD_UP) + FighterPainter.BODY_ORIGIN / FighterPainter.ART_PX_PER_M, 0.05,
		"the carry holds them where the sim does (BODY_ORIGIN)")
	# A fighter without the moves has no hold point: the held fighter is drawn where the sim has them.
	var shahn := FighterPainter.new("shahn", 0)
	check_eq(shahn.hold_point("special_carry", 0), [], "no clip, no hold point")
	check_eq(shahn.hold_point("idle", 0), [], "a clip without the track neither")


func test_the_held_body_follows_the_throwers_place_facing_and_squash() -> void:
	var feet := Vector2(500, 400)
	var hold := [180.0, -100.0, 0.5]
	var right := FighterPainter.held_place(feet, 0.5, 1, Vector2.ONE, hold)
	check_eq(right[0], Vector2(590, 350), "ahead and up, in screen pixels")
	check_near(right[1], 0.5, 0.0001, "turned as the clip says")
	var left := FighterPainter.held_place(feet, 0.5, -1, Vector2.ONE, hold)
	check_eq(left[0], Vector2(410, 350), "mirrored with the facing")
	check_near(left[1], -0.5, 0.0001, "the turn too")
	var squashed := FighterPainter.held_place(feet, 0.5, 1, Vector2(1.2, 0.5), hold)
	check_eq(squashed[0], Vector2(500 + 108, 400 - 25), "and with the thrower's squash")


func test_a_strongman_plays_the_four_clips_at_the_sims_frame() -> void:
	var m := _match()
	var state: GameState = m[1]
	var rules: MatchRules = m[0]
	var a := state.fighters[0]
	var b := state.fighters[1]
	var veer := FighterPainter.new("veer", 0)
	var held := FighterPainter.new("shahn", 1)
	var seen := {}
	var after := PackedStringArray()
	var carry_frames := PackedInt32Array()
	_run(m, 30, 200, func(_tick: int) -> void:
		veer.observe(a, state.frame)
		held.observe(b, state.frame)
		var mine := veer.pick(a, state.frame, FighterPainter.Result.NONE, rules)
		var theirs := held.pick(b, state.frame, FighterPainter.Result.NONE, rules)
		if a.action == Fighter.Action.GRAB:
			seen[a.grab_phase] = mine[0]
			if a.grab_phase == Powers.PHASE_CARRY:
				carry_frames.append(int(mine[1]))
			else:
				check_eq(mine[1], a.action_frame, "%s is on the sim's frame" % mine[0])
		if b.action == Fighter.Action.HELD:
			check_eq(theirs[0], "held", "in the hands")
		elif b.thrown_by != 0:
			check_eq(theirs[0], "thrown", "let go")
			check(held.thrown(), "the painter knows")
		elif not after.has(theirs[0]):
			after.append(theirs[0]))
	check_eq(seen, {Powers.PHASE_REACH: "special_grab", Powers.PHASE_LIFT: "special_lift", Powers.PHASE_CARRY: "special_carry", Powers.PHASE_THROW: "special_throw"},
		"each stage has its clip")
	check_eq(carry_frames[0], 0, "the carry starts on its first frame, the pose the lift ends in")
	check(carry_frames[-1] > 0, "and moves on as they walk (%s)" % [carry_frames])
	for k in range(1, carry_frames.size()):
		if carry_frames[k] < carry_frames[k - 1]:
			check(carry_frames[k - 1] >= 30, "it only goes back by looping")
	check(not held.thrown() and b.grounded, "on the ground again, the tumble is over")
	check(after.has("thrown"), "the tumble goes on past the throw's hitstun until they land (%s)" % [after])
	# A whiffed grab plays the rest of the reach.
	var miss := _match()
	(miss[1] as GameState).fighters[1].pos_x = Fx.from_int(5)
	var missed := PackedInt32Array()
	var painter := FighterPainter.new("veer", 0)
	_run(miss, 0, Powers.REACH_FRAMES - 1, func(_tick: int) -> void:
		var s: GameState = miss[1]
		painter.observe(s.fighters[0], s.frame)
		var p := painter.pick(s.fighters[0], s.frame, FighterPainter.Result.NONE, miss[0])
		check_eq(p[0], "special_grab", "the reach")
		missed.append(int(p[1])))
	check_eq(missed[-1], Powers.REACH_FRAMES - 2, "frame by frame to its end")
	check_eq((miss[1] as GameState).fighters[0].action, Fighter.Action.GRAB, "still reaching on the last of them")


func test_a_mixed_fighter_with_a_strongmans_moves_has_the_clips_and_the_burst() -> void:
	var mixed := "mix.shahn.simran.raj.veer.Tiny"
	var p := FighterPainter.new(mixed, 0)
	for phase in range(Powers.PHASE_REACH, Powers.PHASE_THROW + 1):
		check_eq(p.grab_clip(phase), FighterPainter.GRAB_CLIPS[phase], "stage %d plays Veer's clip" % phase)
		check(not p.hold_point(p.grab_clip(phase), 12).is_empty(), "and holds at its point")
	check(ArtLibrary.fighter_paths(mixed).has(ArtLibrary.effect_path("veer", "throw")), "Veer's throw burst is among its pictures")
	check(ArtLibrary.effect_path(mixed, "hit").ends_with("shahn-hit.wbin"), "its hit burst still goes with its look")
	# A fighter without the moves (a guard: the power comes with the moves) shows stand-ins.
	var plain := FighterPainter.new("shahn", 0)
	check_eq([plain.grab_clip(Powers.PHASE_REACH), plain.grab_clip(Powers.PHASE_LIFT), plain.grab_clip(Powers.PHASE_CARRY), plain.grab_clip(Powers.PHASE_THROW)],
		["side_heavy", "idle", "run_loop", "side_heavy"], "the stand-ins")
	check(not ArtLibrary.fighter_paths("shahn").has(ArtLibrary.effect_path("shahn", "throw")), "and has no throw burst to load")
	for id: String in ["veer", "dewashish"]:
		check(ArtLibrary.fighter_paths(id).has(ArtLibrary.effect_path(id, "throw")), "%s's throw burst is warmed with the rest" % id)
		check(FileAccess.file_exists(ArtLibrary.effect_path(id, "throw")), "%s's throw burst is in the game" % id)
	# Everyone can be held and thrown.
	for id: String in ["shahn", "veer", "harsh", mixed]:
		for clip: String in ["held", "thrown"]:
			check(not ArtLibrary.clip(id, clip).is_empty(), "%s has %s" % [id, clip])


func test_the_carry_walks_on_to_its_first_frame_when_the_carrier_stops() -> void:
	check_eq(FighterPainter.carry_settle(0.0, 40.0, 1), 0.0, "standing: frame 0")
	check_eq(FighterPainter.carry_settle(40.0, 40.0, 1), 0.0, "a whole loop is frame 0")
	check_eq(FighterPainter.carry_settle(10.0, 40.0, 1), 10.0 + FighterPainter.CARRY_SETTLE, "mid-stride: on it goes")
	check_eq(FighterPainter.carry_settle(39.0, 40.0, 1), 0.0, "and stops at the loop's end")
	var at := 17.0
	for n in 40:
		at = FighterPainter.carry_settle(at, 40.0, 1)
	check_eq(at, 0.0, "within a loop it stands")


func _view(m: Array) -> ArenaView:
	var view := ArenaView.new()
	view.rules = m[0]
	view.state = m[1]
	view.fighter_characters = m[2]
	view._ppm = 72.0
	view._origin = Vector2(800, 700)
	return view


func test_a_held_fighter_is_drawn_with_whoever_holds_them() -> void:
	var m := _match()
	var state: GameState = m[1]
	var view := _view(m)
	check_eq([view.held_with(0), view.held_with(1)], [-1, -1], "nobody held yet")
	_run(m, 0, 40, func(_tick: int) -> void: pass)
	var a := state.fighters[0]
	var b := state.fighters[1]
	if not check(b.action == Fighter.Action.HELD and a.grab_phase == Powers.PHASE_CARRY, "carried"):
		view.free()
		return
	check_eq([view.held_with(0), view.held_with(1)], [-1, 0], "fighter 2 is drawn in fighter 1's hands")
	# At the hold point of the clip the thrower was drawn in.
	var painter := view._painter(0)
	if check(painter != null, "Veer has art"):
		var feet := view._screen_point(a.pos_x, a.pos_y)
		view._poses[0] = ["special_carry", 0, 1, Vector2.ONE, 0.0, 0.0, feet]
		view._held_since[1] = state.frame - 100
		var placed := view._held_place(b, 1, 0, 1.0)
		var hold := painter.hold_point("special_carry", 0)
		check_eq(placed[0], feet + Vector2(hold[0], hold[1]), "the body's middle at the hold point")
		# Where the sim has them, to within a few centimetres: what is aimed at them still lands.
		var sim_mid := view._screen_point(b.pos_x, b.pos_y) + Vector2(0, -FighterPainter.BODY_ORIGIN)
		check((placed[0] - sim_mid).length() < 8.0, "which is where the sim holds them (%s against %s)" % [placed[0], sim_mid])
		# Just caught: they slide in from where they stood.
		view._held_since[1] = state.frame
		view._held_from[1] = Vector2i(b.pos_x + Fx.from_int(2), a.pos_y)
		var sliding := view._held_place(b, 1, 0, 1.0)
		check(sliding[0].x > placed[0].x + 20.0 and sliding[0].y > placed[0].y + 20.0, "a caught fighter slides into the hands")
		# A thrower without a hold point: where the sim has them.
		view._poses[0] = ["idle", 0, 1, Vector2.ONE, 0.0, 0.0, feet]
		view._held_since[1] = state.frame - 100
		check_eq(view._held_place(b, 1, 0, 1.0)[0], sim_mid, "no hold point: the sim's place")
	# The grip ring: full when caught, emptying.
	check_near(ArenaView.mash_left(b), float(b.grip_frames) / (Powers.GRIP_FRAMES + b.josh), 0.001, "the grip left")
	b.grip_frames = 0
	check_eq(ArenaView.mash_left(b), 0.0, "none")
	b.grip_frames = 9999
	check_eq(ArenaView.mash_left(b), 1.0, "never more than all")
	# A holder who is gone or holds someone else: drawn on their own.
	a.holding = 0
	check_eq(view.held_with(1), -1, "not held by someone who doesn't hold them")
	b.held_by = 9
	check_eq(view.held_with(1), -1, "nor by nobody")
	view.free()


func test_the_throws_burst_and_shake_go_the_way_of_the_throw() -> void:
	for id: String in ["veer", "dewashish"]:
		for facing: int in [1, -1]:
			var m := _match(id)
			var state: GameState = m[1]
			state.fighters[0].facing = facing
			state.fighters[1].pos_x = Fx.ONE * facing
			var view := _view(m)
			var ways: Array[Vector2] = [] # (a lambda can't set a local of the test)
			_run(m, 5, 200, func(_tick: int) -> void:
				var b := state.fighters[1]
				if b.thrown_by != 0 and ways.is_empty():
					var got := view.throw_way(1, b)
					ways.append(got[0])
					check_eq([got[1], got[2]], [Powers.for_fighter(id), 0], "%s threw them" % id)
					# A room's flag doesn't say who: the fighter on the release frame of a throw is found.
					b.thrown_by = 1
					check_eq(view.throw_way(1, b)[2], 0, "found without being told"))
			if not check(not ways.is_empty(), "%s threw" % id):
				view.free()
				continue
			var way := ways[0]
			check_eq(signf(way.x), float(facing), "%s facing %d throws that way" % [id, facing])
			check(way.y < 0.0, "and up")
			if id == "dewashish":
				check(absf(way.y) > absf(way.x), "the hammer goes up more than along")
			else:
				check(absf(way.x) > absf(way.y), "the press goes along more than up")
			view.free()


func test_in_a_room_the_thrower_is_never_read_from_the_thrown_flag() -> void:
	# A room's thrown flag is 1 for anyone thrown. Fighter 0 is another strongman, winding up their
	# own throw with fighter 3 in the hands; fighter 1 has just let fighter 2 go.
	var cast := PackedStringArray(["veer", "dewashish", "shahn", "shahn"])
	var rules := MatchRules.new().with_health()
	rules.stage = StageDefinition.by_id("rooftops", StageDefinition.SIZE_NORMAL)
	rules.powers = RoomSession.powers_of(cast)
	var state := Simulation.create_initial_state(rules, 4, 11)
	var view := _view([rules, state, cast])
	for h in 2:
		var t := state.fighters[h]
		t.action = Fighter.Action.GRAB
		t.grab_phase = Powers.PHASE_THROW
		t.facing = -1 if h == 1 else 1
	state.fighters[0].action_frame = 5
	state.fighters[0].holding = 4
	state.fighters[1].action_frame = Powers.RELEASE_FRAME
	var thrown := state.fighters[2]
	thrown.thrown_by = 1
	for f in state.fighters:
		f.pos_y = 0
	state.fighters[0].pos_x = 0
	state.fighters[1].pos_x = Fx.from_int(3)
	thrown.pos_x = Fx.HALF # nearer to fighter 0, even
	view.room_mode = true
	var got := view.throw_way(2, thrown)
	check_eq([got[1], got[2]], [Powers.HAMMER, 1], "the fighter who has let go, not fighter 0")
	check(got[0].x < 0.0, "and the way they face")
	view.free()


func test_a_carriers_tag_stays_over_the_held_fighters() -> void:
	# The held fighter's tag (fighter 1) and their carrier's (fighter 0) both over one spot.
	var tags := [{"i": 0, "y": 400.0, "over": 1}, {"i": 1, "y": 380.0, "over": -1}, {"i": 2, "y": 380.0, "over": -1}]
	var wanted: Array[Rect2] = [Rect2(100, 366, 120, 34), Rect2(110, 346, 100, 34), Rect2(600, 346, 100, 34)]
	ArenaView.stack_carry_tags(tags, wanted, 10.0)
	check_eq(wanted[0], Rect2(100, 302, 120, 34), "the carrier's tag is 10 px above the held one's")
	check_eq(float(tags[0]["y"]), 336.0, "and anchored there (no leader line)")
	check_eq([wanted[1], wanted[2]], [Rect2(110, 346, 100, 34), Rect2(600, 346, 100, 34)], "nobody else moves")
	# The same whichever is queued first, and as the held tag bobs: the order never swaps.
	for bob: float in [-12.0, 0.0, 9.0]:
		var other := [{"i": 1, "y": 380.0 + bob, "over": -1}, {"i": 0, "y": 400.0, "over": 1}]
		var rects: Array[Rect2] = [Rect2(110, 346 + bob, 100, 34), Rect2(100, 366, 120, 34)]
		ArenaView.stack_carry_tags(other, rects, 10.0)
		check(rects[1].end.y <= rects[0].position.y - 10.0, "bob %s: the carrier's is above" % bob)
	# In the lift the held fighter is still low: the carrier's tag stays where it is.
	var low := [{"i": 0, "y": 300.0, "over": 1}, {"i": 1, "y": 420.0, "over": -1}]
	var low_rects: Array[Rect2] = [Rect2(100, 266, 120, 34), Rect2(160, 386, 100, 34)]
	ArenaView.stack_carry_tags(low, low_rects, 10.0)
	check_eq(low_rects[0], Rect2(100, 266, 120, 34), "already higher: not moved")
	check(ArenaView.HELD_TAG_PX > FighterPainter.BODY_ORIGIN + ArenaView.MASH_RING_PX, "a held fighter's tag is above the grip ring")


func test_mash_is_never_under_the_hud_or_off_the_screen() -> void:
	var bounds := Rect2(0, 180, 2400, 900) # the phone's layout: the HUD band ends at 172
	# Room over the tags: there, 12 px clear.
	check_eq(ArenaView.mash_spot(Vector2(1200, 700), 140.0, 500.0, 90.0, 80.0, bounds), Vector2(1200, 488), "over the tags")
	# The tags are right under the HUD: beside the ring, on the side with more room.
	var beside := ArenaView.mash_spot(Vector2(1180, 380), 140.0, 190.0, 90.0, 80.0, bounds)
	check_eq(beside, Vector2(1180 + 168 + 14 + 80, 425), "beside the ring, level with it")
	check(ArenaView.mash_spot(Vector2(1900, 380), 140.0, 190.0, 90.0, 80.0, bounds).x < 1900.0 - 140.0, "to the left in the right half")
	# A carry on a high platform or at the screen's edge: still wholly inside.
	for at: Vector2 in [Vector2(40, 120), Vector2(2390, 60), Vector2(1200, -200), Vector2(1200, 1300)]:
		var spot := ArenaView.mash_spot(at, 140.0, at.y - 200.0, 90.0, 80.0, bounds)
		check(spot.x - 80.0 >= bounds.position.x and spot.x + 80.0 <= bounds.end.x and spot.y - 90.0 >= bounds.position.y and spot.y <= bounds.end.y,
			"at %s: %s is inside" % [at, spot])


func test_the_throw_button_is_grab_then_throw() -> void:
	var m := _match()
	var rules: MatchRules = m[0]
	var state: GameState = m[1]
	var a := state.fighters[0]
	var t := TouchControls.new()
	t.size = Vector2(2400, 1080)
	var drop := -1
	for i in TouchControls.PAD_BUTTONS.size():
		if TouchControls.PAD_BUTTONS[i][0] == THROW:
			drop = i
	# Nobody special: Throw shows only while armed.
	t.show_fighter(state.fighters[1], rules, false, rules.power_of(1))
	check(not t.throw_shown() and not t._shown(drop), "no Throw button for a fighter with empty hands and no power")
	# A strongman with empty hands: Grab.
	t.show_fighter(a, rules, false, rules.power_of(0))
	check_eq([t.power_mode, t.power_wait], [TouchControls.POWER_GRAB, 0.0], "Grab, ready")
	check(t.throw_shown() and t._shown(drop), "the button is there")
	check_eq(TouchControls.POWER_LABELS[t.power_mode], "Grab", "and says Grab")
	var modes := {}
	var waits := PackedFloat32Array()
	_run(m, 20, 320, func(_tick: int) -> void:
		t.show_fighter(a, rules, false, rules.power_of(0))
		if a.action == Fighter.Action.GRAB:
			modes[a.grab_phase] = t.power_mode
			if a.grab_phase == Powers.PHASE_REACH:
				check_eq(t.power_wait, 1.0, "greyed while the reach plays")
		elif a.power_cooldown > 0:
			waits.append(t.power_wait))
	check_eq(modes[Powers.PHASE_REACH], TouchControls.POWER_GRAB, "reaching: still Grab")
	check_eq([modes[Powers.PHASE_LIFT], modes[Powers.PHASE_CARRY]], [TouchControls.POWER_THROW, TouchControls.POWER_THROW], "someone in the hands: Throw")
	check_eq(TouchControls.POWER_LABELS[TouchControls.POWER_THROW], "Throw", "and says so")
	check_eq(modes[Powers.PHASE_THROW], TouchControls.POWER_GRAB, "thrown: Grab again, cooling")
	if check(waits.size() > 100, "the cooldown was shown (%d frames)" % waits.size()):
		check(waits[0] > 0.9 and waits[-1] < 0.1, "from full to nothing (%.2f to %.2f)" % [waits[0], waits[-1]])
		for k in range(1, waits.size()):
			check(waits[k] <= waits[k - 1], "only ever down")
	check_eq([t.power_mode, t.power_wait], [TouchControls.POWER_GRAB, 0.0], "ready again")
	# A press on a cooling Grab is a dead press (it shakes), like Dodge's.
	a.power_cooldown = 60
	t.show_fighter(a, rules, false, rules.power_of(0))
	t._mark_press(drop)
	check_eq(t._dead_press[drop], 1, "a press while it cools does nothing, and says so")
	a.power_cooldown = 0
	t.show_fighter(a, rules, false, rules.power_of(0))
	t._mark_press(drop)
	check_eq(t._dead_press[drop], 0, "a press when ready is a press")
	check((t._tapped & THROW) != 0, "and is sent as Throw, which the sim reads as the grab")
	# With a weapon the button is the weapon's Throw, as for anyone.
	a.weapon = WeaponTable.BALTI
	t.show_fighter(a, rules, false, rules.power_of(0))
	check_eq(t.power_mode, TouchControls.POWER_OFF, "armed: the weapon's Throw")
	check(t.throw_shown(), "still shown")
	# The static rules.
	var f := Fighter.new()
	check_eq(TouchControls.power_mode_of(f, Powers.NONE), TouchControls.POWER_OFF, "no power, no mode")
	f.power_cooldown = Powers.COOLDOWN_FRAMES / 2
	check_near(TouchControls.power_wait_of(f), 0.5, 0.001, "half the cooldown left")
	# Knocked out: cleared.
	t.show_fighter(null, rules)
	check_eq(t.power_mode, TouchControls.POWER_OFF, "nobody to show")
	t.free()


func test_the_how_to_play_callouts_name_the_grab() -> void:
	var t := TouchControls.new()
	t.size = Vector2(2400, 1080)
	var help := HelpCallouts.new()
	help.size = t.size
	help.touch = t
	var plain := help.shown_circles().size()
	t.power_mode = TouchControls.POWER_GRAB
	check_eq(help.shown_circles().size(), plain + 1, "the Grab button is one of the controls the callouts keep clear of")
	help.free()
	t.free()


func test_the_keys_and_the_pad_send_the_same_button_as_touch() -> void:
	# One button for all three: Throw (U or V, the pad's LB, the touch button), which the sim reads
	# as the grab for an unarmed strongman.
	var m := _match()
	var state: GameState = m[1]
	var filter := InputFilter.new()
	var out := filter.step(0, THROW, state.fighters[0])
	check_eq(out & THROW, THROW, "a tap of Throw reaches the sim")
	Simulation.advance(state, m[0], PackedInt32Array([out, 0]))
	check_eq([state.fighters[0].action, state.fighters[0].grab_phase], [Fighter.Action.GRAB, Powers.PHASE_REACH], "and starts the grab")
	# Held: every fresh press is passed on (it is the mash), none is swallowed by the early-press rule.
	_run(m, 0, 40, func(_tick: int) -> void: pass)
	var b := state.fighters[1]
	if not check_eq(b.action, Fighter.Action.HELD, "held"):
		return
	var mash := InputFilter.new()
	var sent := 0
	for n in 12:
		var tapped := Buttons.LIGHT if n % 2 == 0 else 0
		var o := mash.step(tapped, tapped, b)
		if (o & Buttons.LIGHT) != 0:
			sent += 1
		var grip := b.grip_frames
		Simulation.advance(state, m[0], PackedInt32Array([Buttons.RIGHT, o]))
		if (o & Buttons.LIGHT) != 0 and b.action == Fighter.Action.HELD:
			check(grip - b.grip_frames > Powers.MASH_FRAMES, "a press takes its bite off the grip")
	check_eq(sent, 6, "all six presses went out")


func _sounds(m: Array, carry: int, ticks: int, you: int, mash := false) -> PackedStringArray:
	var state: GameState = m[1]
	var sound := SoundDirector.new() # not in the tree: it notes its cues and plays nothing
	sound.trace_on = true
	sound.observe(state, m[2], you, 3600, m[0])
	_run(m, carry, ticks, func(_tick: int) -> void: sound.observe(state, m[2], you, 3600, m[0]), mash)
	var heard := PackedStringArray(sound.trace)
	sound.free()
	return heard


func test_a_grab_and_a_throw_are_heard() -> void:
	var heard := _sounds(_match(), 30, 150, 0)
	check(heard.count("swish") >= 2, "the reach and the throw swing (%s)" % [heard])
	check_eq(heard.count("pickup"), 1, "the catch")
	check(heard.has("whoosh"), "the lift")
	check(heard.has("land"), "the carried steps")
	check(heard.has("hit"), "the throw lands as a hit")
	check(heard.has("launch"), "and sends them off with a whoosh")
	check(not heard.has("pop"), "nobody broke free")
	# A miss: the reach alone.
	var miss := _match()
	(miss[1] as GameState).fighters[1].pos_x = Fx.from_int(6)
	var missed := _sounds(miss, 0, 60, 0)
	check_eq(missed.count("swish"), 1, "a miss is one swing (%s)" % [missed])
	check(not missed.has("pickup"), "and no catch")


func test_breaking_free_pops_and_does_not_ring_like_a_parry() -> void:
	var m := _match()
	var heard := _sounds(m, 0, 140, 1, true)
	var state: GameState = m[1]
	check_eq(state.fighters[0].holding, 0, "they got out")
	check(heard.has("pop") and heard.has("boing"), "the escape (%s)" % [heard])
	check(not heard.has("parry"), "the thrower's stun is not a parry's ring")
	check(heard.count("tick") >= 3, "each mash that counted ticks for the one held")
	# Someone else's mashing isn't heard.
	check(not _sounds(_match(), 0, 140, 0, true).has("tick"), "only your own")
