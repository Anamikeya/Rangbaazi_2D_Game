extends TestCase
## Royale loot (fun pass v1, docs/design/battle-royale-v1.md section 5b): the crate deck, faster
## crates, a bigger cap, crates inside the ring, a shorter item life and the loot waves. The twins of
## tests/Rangbaazi.Sim.Tests/RoyaleLootTests.cs.


func _big() -> StageDefinition:
	return StageDefinition.by_id("rooftops", StageDefinition.SIZE_BIG)


func _deck() -> MatchRules:
	var rules := MatchRules.new()
	rules.weapons = true
	rules.crate_deck = true
	return rules


## Picks as a box drop does: the pick, then it is the last box's weapon.
func _pick(s: GameState, rules: MatchRules) -> int:
	var w := Simulation._pick_crate(s, rules)
	s.last_box_weapon = w
	return w


func _seen_count(s: GameState) -> int:
	var n := 0
	for k in Weapons.crate_list().size():
		if Simulation.crate_seen(s, k):
			n += 1
	return n


func _none(n: int) -> PackedInt32Array:
	var a := PackedInt32Array()
	a.resize(n)
	return a


func _count_boxes(s: GameState) -> int:
	var n := 0
	for p in s.props:
		if p.kind == Weapons.PROP_BOX:
			n += 1
	return n


func test_battle_royale_rules_have_the_loot_settings_and_other_matches_keep_the_old_ones() -> void:
	var royale := MatchRules.battle_royale(_big(), 2)
	check(royale.crate_deck and royale.crate_in_ring, "deck and ring")
	check_eq([royale.first_box_frames, royale.box_interval_min, royale.box_interval_max, royale.crate_cap_bonus,
			royale.item_life_frames, royale.loot_wave], [45, 75, 135, 4, 480, 3], "royale loot")
	for other in [MatchRules.room(_big(), 5), MatchRules.new()]:
		check(not other.crate_deck and not other.crate_in_ring, "no deck elsewhere")
		check_eq([other.first_box_frames, other.box_interval_min, other.box_interval_max, other.crate_cap_bonus,
				other.item_life_frames, other.loot_wave],
				[Weapons.FIRST_BOX_FRAMES, Weapons.BOX_INTERVAL_MIN, Weapons.BOX_INTERVAL_MAX, 0, Weapons.ITEM_LIFE_FRAMES, 0], "old crates")
	check_eq(Simulation.create_initial_state(royale, 2, 1).prop_timer, 45, "the first box comes sooner")
	# Each loot setting is part of the fingerprint.
	var base := MatchRules.new().fingerprint()
	for field in ["crate_deck", "first_box_frames", "box_interval_min", "box_interval_max", "crate_cap_bonus",
			"crate_in_ring", "item_life_frames", "loot_wave"]:
		var r := MatchRules.new()
		var v = r.get(field)
		r.set(field, not v if v is bool else v + 1)
		check(r.fingerprint() != base, "%s changes the fingerprint" % field)


func test_the_cap_bonus_adds_to_the_cap() -> void:
	check_eq([Weapons.cap(15), Weapons.cap(15, 4), Weapons.cap(2, 4), Weapons.cap(6, 0)], [8, 12, 8, Weapons.cap(6)], "caps")


func test_the_deck_gives_every_crate_weapon_once_then_starts_again_without_repeating_the_last() -> void:
	var n := Weapons.crate_list().size()
	check(n > 0 and n <= 128, "the deck's four words hold 128 weapons")
	for seed in [1, 2, 99]:
		var rules := _deck()
		var s := Simulation.create_initial_state(rules, 2, seed)
		var seen := {}
		var last := Weapons.NONE
		var ok := true
		for i in n:
			last = _pick(s, rules)
			if seen.has(last) or _seen_count(s) != i + 1:
				ok = false
			seen[last] = true
		check(ok, "seed %d: no weapon twice in one round" % seed)
		check_eq(seen.size(), n, "seed %d: every crate weapon" % seed)
		var next := _pick(s, rules)
		check(next != last, "seed %d: the new round doesn't start with the last" % seed)
		check_eq(_seen_count(s), 1, "seed %d: a new round, with only the one just picked" % seed)


## The same draws as the C# deck (RoyaleLootTests.TheDeckPicksTheSameWeaponsAsTheGdscriptPort).
func test_the_deck_picks_the_same_weapons_as_the_reference() -> void:
	var rules := _deck()
	var s := Simulation.create_initial_state(rules, 2, 1)
	var picks := []
	for i in 6:
		picks.append(_pick(s, rules))
	check_eq(picks, PINNED_PICKS, "seed 1's first six")
	check_eq([s.crate_seen0 & 0xFFFFFFFF, s.crate_seen1 & 0xFFFFFFFF, s.crate_seen2 & 0xFFFFFFFF, s.crate_seen3 & 0xFFFFFFFF],
			PINNED_WORDS, "and the deck's words")

const PINNED_PICKS := [55, 73, 97, 42, 41, 74]
const PINNED_WORDS := [0, 4195072, 768, 1]


func test_with_the_deck_off_the_pick_is_the_plain_one() -> void:
	var rules := MatchRules.new()
	rules.weapons = true
	var s := Simulation.create_initial_state(rules, 2, 7)
	var twin := Simulation.create_initial_state(rules, 2, 7)
	var ok := true
	for i in 300:
		var expected := Simulation._pick_from(twin, Weapons.crate_list())
		twin.last_box_weapon = expected
		if _pick(s, rules) != expected:
			ok = false
	check(ok, "the same picks")
	check_eq([s.crate_seen0, s.crate_seen1, s.crate_seen2, s.crate_seen3], [0, 0, 0, 0], "no deck kept")


func test_royale_boxes_land_inside_the_ring() -> void:
	var rules := MatchRules.battle_royale(_big(), 3)
	var dropped := 0
	var outside := 0
	for start in [rules.ring_hold_frames + 1500, rules.ring_hold_frames + rules.ring_close_frames - 200,
			rules.ring_hold_frames + rules.ring_close_frames + rules.ring_end_hold_frames + 600]:
		var s := Simulation.create_initial_state(rules, 4, 11)
		s.frame = start
		var none := _none(4)
		for f in 700:
			if s.match_over:
				break
			var before := []
			for p in s.props:
				before.append(p.kind)
			var frame := s.frame
			Simulation.advance(s, rules, none)
			for i in before.size():
				if before[i] == Weapons.PROP_BOX or s.props[i].kind != Weapons.PROP_BOX:
					continue
				dropped += 1
				var half := Simulation.ring_half(rules, frame)
				if half < Fx.ratio(1, 8):
					continue # no room left in the ring: anywhere, as before
				if absi(s.props[i].pos_x) > half:
					outside += 1
	check_eq(outside, 0, "no box outside the ring")
	check(dropped >= 10, "%d boxes dropped" % dropped)


func test_without_crates_in_the_ring_a_box_can_land_outside_it() -> void:
	var royale := MatchRules.battle_royale(_big(), 3)
	var rules := MatchRules.new()
	rules.stage = _big()
	rules.weapons = true
	rules.ring_hold_frames = royale.ring_hold_frames
	rules.ring_close_frames = royale.ring_close_frames
	var outside := false
	var seed := 1
	while seed < 40 and not outside:
		var s := Simulation.create_initial_state(rules, 2, seed)
		s.frame = rules.ring_hold_frames + rules.ring_close_frames
		for p in s.props:
			p.clear()
		s.prop_timer = 1
		Simulation.advance(s, rules, _none(2))
		for p in s.props:
			if p.kind == Weapons.PROP_BOX and absi(p.pos_x) > Simulation.ring_half(rules, s.frame - 1):
				outside = true
		seed += 1
	check(outside, "the plain placement leaves the ring")


func test_a_loot_wave_drops_boxes_when_the_ring_starts_to_close_and_at_its_smallest() -> void:
	var rules := MatchRules.battle_royale(_big(), 3)
	var waves := [rules.ring_hold_frames, rules.ring_hold_frames + rules.ring_close_frames]
	for frame in [waves[0], waves[1], waves[0] + 1, waves[0] - 1]:
		var s := Simulation.create_initial_state(rules, 2, 3)
		s.frame = frame
		s.prop_timer = 1000
		Simulation.advance(s, rules, _none(2))
		check_eq(_count_boxes(s), rules.loot_wave if waves.has(frame) else 0, "boxes at frame %d" % frame)
		check_eq(s.prop_timer, 999, "the wave leaves the timer alone")

	var full := Simulation.create_initial_state(rules, 2, 3)
	var cap := Weapons.cap(2, rules.crate_cap_bonus)
	for i in cap - 1:
		var p := full.props[i]
		p.clear()
		p.kind = Weapons.PROP_BOX
		p.weapon = Weapons.BELAN
		p.supply = 3
		p.owner = -1
		p.pos_x = Fx.from_int(-10 + i)
		p.pos_y = Fx.from_int(10) # up out of reach
	full.frame = waves[0]
	full.prop_timer = 1000
	Simulation.advance(full, rules, _none(2))
	check_eq(_count_boxes(full), cap, "up to the cap only")


func test_an_untouched_box_vanishes_after_the_rules_item_life() -> void:
	var plain := MatchRules.new()
	plain.weapons = true
	for rules in [MatchRules.battle_royale(StageDefinition.graybox(), 3), plain]:
		var s := Simulation.create_initial_state(rules, 2, 3)
		s.prop_timer = 10000
		var p := s.props[0]
		p.clear()
		p.kind = Weapons.PROP_BOX
		p.weapon = Weapons.BELAN
		p.supply = 3
		p.owner = -1
		p.pos_x = Fx.from_int(8)
		p.pos_y = Fx.from_int(10)
		p.timer = 478
		Simulation.advance(s, rules, _none(2))
		check_eq(s.props[0].kind, Weapons.PROP_BOX, "still there at 479")
		Simulation.advance(s, rules, _none(2))
		check_eq(s.props[0].kind, Weapons.PROP_NONE if rules.item_life_frames == 480 else Weapons.PROP_BOX, "life %d" % rules.item_life_frames)


func test_rollback_with_a_half_used_deck_matches_the_original_timeline() -> void:
	var rules := MatchRules.battle_royale(_big(), 2, PackedInt32Array(), PackedInt32Array([1, 1, 2, 2, 3, 3]))
	var s := Simulation.create_initial_state(rules, 6, 21)
	s.crate_seen0 = 0xFFFFFFFF # half the deck already dropped, the top bit of the first word included
	s.crate_seen1 = 0x0F0F0F0F
	s.frame = rules.ring_hold_frames - 300 # the first loot wave comes in the replay
	var inputs := _none(6)
	var saved: GameState = null
	var sums := []
	for f in 400:
		if s.match_over:
			break
		if f == 100:
			saved = s.clone()
		for p in 6:
			inputs[p] = SparringBot.think(s, rules, p)
		Simulation.advance(s, rules, inputs)
		if f >= 100:
			sums.append(s.checksum())
	check(_seen_count(s) > 48, "the deck went on from where it was")
	check(_seen_count(s) < Weapons.crate_list().size(), "and isn't through yet")

	var again := saved.clone()
	check_eq(again.checksum(), saved.checksum(), "the clone")
	var first_bad := -1
	for i in sums.size():
		for p in 6:
			inputs[p] = SparringBot.think(again, rules, p)
		Simulation.advance(again, rules, inputs)
		if first_bad < 0 and sums[i] != again.checksum():
			first_bad = i
	check_eq(first_bad, -1, "the replay matches")

	var other := saved.clone()
	other.crate_seen2 ^= 1
	check(other.checksum() != saved.checksum(), "the deck is part of the checksum")
