extends TestCase
## The effect strips of art pack v9 (FxSprites): the manifest and its strips load, frames play on
## twos, and the arena's one-shot effects use them while keeping the effects cap; with the strips off
## the old shapes come back. Drawing only: nothing here touches the sim.


func _view(n: int) -> ArenaView:
	var rules := MatchRules.new()
	rules.stage = StageDefinition.by_id("rooftops")
	var view := ArenaView.new()
	view.rules = rules
	view.state = Simulation.create_initial_state(rules, n, 3)
	view._watch_fx()
	return view


func _kinds(view: ArenaView, kind: String) -> Array:
	return view._fx.filter(func(fx: Dictionary) -> bool: return fx["kind"] == kind)


func test_every_strip_in_the_manifest_loads_and_is_a_row_of_square_frames() -> void:
	var keys := ["black-hole", "black-hole-implode", "bucket-on-head", "cannon-smoke", "cannonball", "chakram-clamp",
		"chappal-spin", "chicken-poof", "chicken-walk", "dizzy-stars", "flame-loop", "floor-crack", "glue-splat",
		"ice-block", "ice-drip", "javelin-trail", "lightning-bolt", "mine-planted", "mouse-trap-feet", "plank-broken",
		"poison-bubbles", "raygun-beam-cap", "raygun-charge", "road-roller", "shiner", "shuttle-on-head", "snowflakes",
		"stuck-arrow", "tiffin-food", "word-cancelled", "word-clang", "word-crack", "word-home-run", "word-ko",
		"word-poof", "word-spaghettified", "word-strike", "word-whee"]
	check_eq(FxSprites.paths().size(), keys.size(), "the manifest lists the 38 strips")
	for key: String in keys:
		check(FxSprites.has(key), "%s is listed and decodes" % key)
		var s := FxSprites.spec(key)
		var tex := ArtLibrary.fx_texture(s["path"])
		if tex == null:
			continue
		check_eq(tex.get_width(), int(s["frames"]) * int(s["size"]), "%s: as wide as its frames" % key)
		check_eq(tex.get_height(), int(s["size"]), "%s: one frame tall" % key)
		check(FxSprites.metres(key) > 0.3 and FxSprites.metres(key) < 5.0, "%s: a size in metres" % key)


func test_frames_play_on_twos_looping_or_holding_the_last() -> void:
	check_eq(FxSprites.frame_at("black-hole", 0), 0, "a loop starts at its first frame")
	check_eq(FxSprites.frame_at("black-hole", 3), 1, "on twos")
	check_eq(FxSprites.frame_at("black-hole", 12), 0, "and comes round (6 frames)")
	check_eq(FxSprites.frame_at("chicken-poof", 11), 5, "a one-shot reaches its last frame")
	check_eq(FxSprites.frame_at("chicken-poof", 40), 5, "and holds it")
	check_eq(FxSprites.frame_at("no-such-effect", 9), 0, "an unknown effect is frame 0")
	check(not FxSprites.has("no-such-effect"), "and can't be drawn")


func test_shouts_find_their_comic_stamps_by_their_exact_words() -> void:
	for text: String in ["HOME RUN!", "STRIKE!", "SPAGHETTIFIED!", "CLANG!", "CRACK!", "POOF!", "CANCELLED!", "WHEE!", "KO!"]:
		check(FxSprites.has(FxSprites.word_key(text)), "%s has a stamp" % text)
	check_eq(FxSprites.word_key("BONK!"), "", "any other shout stays in the font")
	check_eq(FxSprites.word_key("home run!"), "", "by the exact words only")


func test_the_chicken_pop_and_a_cancelled_hole_play_their_strips_under_the_cap() -> void:
	var view := _view(2)
	view._fx.clear()
	view._feathers(0.0, 1.0, 2.6)
	check_eq(_kinds(view, "sprite").size(), 1, "the chicken pops with its strip")
	check_eq(_kinds(view, "ring").size(), 0, "not the plain ring")
	check_eq(str(_kinds(view, "sprite")[0]["key"]), "chicken-poof", "the pop")
	check_eq(int(_kinds(view, "sprite")[0]["life"]), 12, "6 frames on twos")
	view._fx.clear()
	view._cancelled_hole(0.0, 1.0, 6.0)
	check_eq(_kinds(view, "sprite").size(), 1, "a cancelled hole collapses with its strip")
	check_eq(_kinds(view, "implode").size(), 0, "not the two rings")
	check_eq(_kinds(view, "word").size(), 1, "and still says CANCELLED!")
	view._fx.clear()
	for k in ArenaView.FX_CAP * 2:
		view._feathers(float(k), 1.0, 2.6)
	check(view._fx.size() <= ArenaView.FX_CAP, "the strips go through the one effects cap")
	view.free()


func test_with_the_strips_off_the_shapes_come_back() -> void:
	FxSprites.enabled = false
	check(not FxSprites.has("chicken-poof"), "no strip")
	var view := _view(2)
	view._fx.clear()
	view._feathers(0.0, 1.0, 2.6)
	check_eq(_kinds(view, "sprite").size(), 0, "no strip is started")
	check_eq(_kinds(view, "ring").size(), 1, "the ring is back")
	view._fx.clear()
	view._cancelled_hole(0.0, 1.0, 6.0)
	check_eq(_kinds(view, "implode").size(), 2, "and the two rings of a cancelled hole")
	FxSprites.enabled = true
	view.free()
