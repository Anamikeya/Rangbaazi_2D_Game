extends TestCase
## Art pack v11 in the game (docs/design/new-fighters-prompt-v11-for-chatgpt.md): eight fighters
## and their arenas, the new Harsh in the monkey's place, the blaster hands and the shown extras.

const NEW := ["veer", "dewashish", "harsh", "sanjana", "shalini", "shruti", "raj", "jisoo"]
const NAMES := ["Veer", "Dewashish", "Harsh", "Sanjana", "Shalini", "Shruti", "Raj", "Jisoo"]
const OWN_CLIPS := ["air_jump", "defeat", "dodge_air", "dodge_dash", "dodge_spot", "down_heavy", "entrance",
	"entrance_home", "ground_slam_hang", "ground_slam_impact", "ground_slam_plunge", "idle", "idle_fidget_a",
	"idle_fidget_b", "jab", "ko_blastoff", "neutral_heavy", "run_loop", "select_pose", "side_heavy", "taunt",
	"up_heavy", "victory_a", "victory_b"]


func test_the_cast_is_38_with_the_new_eight_by_name() -> void:
	check_eq(ArtLibrary.fighters().size(), 38, "fighters")
	check_eq(ArtLibrary.arenas().size(), 38, "arenas")
	check_eq(ArenaStages.IDS.size(), 38, "arena stages")
	var seen := {}
	for f: Dictionary in ArtLibrary.fighters():
		check(not seen.has(f["id"]), "%s is in the cast once" % f["id"])
		seen[f["id"]] = true
	for i in NEW.size():
		var id: String = NEW[i]
		check(ArtLibrary.is_fighter(id), "%s is a fighter" % id)
		check_eq(ArtLibrary.fighter_name(id), NAMES[i], "%s's name" % id)
		check(ArtLibrary.fighter_role(id) != "", "%s has a role" % id)
		check_eq(ArtLibrary.arena_owner(id), id, "%s's arena is their own" % id)
		check_eq(ArenaStages.art_folder(id), id, "%s's stage" % id)
		check_eq(ArtLibrary.arena_title(id), ArenaStages.title(id), "%s: the art and the sim name the arena alike" % id)
	# The 31 before them keep their places (a saved pick, CPU casts and the warm-up tests count on it).
	check_eq(str(ArtLibrary.fighters()[0]["id"]), "shahn", "Shan is first")
	check_eq(str(ArtLibrary.fighters()[30]["id"]), "maaz", "Maaz is 31st")
	check_eq(str(ArtLibrary.fighters()[31]["id"]), "veer", "the new ones follow")


func test_harsh_is_the_sprinter_and_nothing_of_the_monkey_is_left() -> void:
	check_eq(ArtLibrary.fighter_role("harsh"), "Sprinter", "Harsh's role")
	check_eq(ArtLibrary.arena_title("harsh"), "Rush-Hour Flyover", "Harsh's arena")
	var arena := ArtLibrary.arena("harsh")
	var kinds: Array = []
	for h: Dictionary in arena.get("hazards", []):
		kinds.append(h["type"])
	check_eq(kinds, ["conveyor", "spring", "gust"], "the flyover's hazards")
	# Every file in his folders is one the new rig or the new arena names: no old picture survives.
	var named := {"clips.json": true}
	for path: String in ArtLibrary.fighter_paths("harsh"):
		named[path.get_file()] = true
	for file in DirAccess.get_files_at("res://assets/characters/harsh"):
		check(named.has(file), "characters/harsh/%s belongs to the new Harsh" % file)
	named = {"arena.json": true}
	for path: String in ArtLibrary.arena_paths("harsh"):
		named[path.get_file()] = true
	for file in DirAccess.get_files_at("res://assets/arenas/harsh"):
		check(named.has(file), "arenas/harsh/%s belongs to the Rush-Hour Flyover" % file)
	for file in DirAccess.get_files_at("res://assets/arenas/harsh"):
		check(not file.begins_with("banana") and not file.begins_with("swing"), "no %s of the Laughing Ring" % file)
	# The monkey's sounds are gone; the new Harsh borrows (a footstep exists for whoever he borrows from).
	for path: String in ["res://audio/foley/harsh.step.wav", "res://audio/foley/harsh.swish.wav", "res://audio/cheer/harsh.wav",
			"res://audio/music/harsh.wav", "res://audio/ambience/harsh.wav"]:
		check(not ResourceLoader.exists(path), "%s is gone" % path)
	check(SoundDirector.fighter_sounds("harsh") != "harsh", "Harsh borrows his sounds")


func test_every_new_fighter_and_arena_has_sounds_to_borrow() -> void:
	for id: String in NEW:
		var from := SoundDirector.fighter_sounds(id)
		for path: String in ["res://audio/foley/%s.step.wav" % from, "res://audio/foley/%s.swish.wav" % from, "res://audio/cheer/%s.wav" % from]:
			check(ResourceLoader.exists(path), "%s uses %s" % [id, path])
		var place := SoundDirector.arena_sounds(id)
		check(ResourceLoader.exists("res://audio/music/%s.wav" % place), "%s's arena has music (%s)" % [id, place])
		check(ResourceLoader.exists("res://audio/ambience/%s.wav" % place), "%s's arena has ambience (%s)" % [id, place])
	check_eq(SoundDirector.fighter_sounds("shahn"), "shahn", "the others keep their own")
	check_eq(SoundDirector.fighter_sounds(ArtLibrary.make_mix("veer", "shahn", "shahn", "shahn", "X")), SoundDirector.fighter_sounds("veer"), "a mix sounds like its head")
	check_eq(SoundDirector.arena_sounds("shahn"), "shahn", "the others keep their own music")


func test_every_new_fighter_has_the_24_moves_and_every_picture() -> void:
	for id: String in NEW:
		var rig := ArtLibrary.character(id)
		var clips: Dictionary = rig.get("clips", {})
		for clip_name: String in OWN_CLIPS:
			check(clips.has(clip_name), "%s has %s" % [id, clip_name])
		for path: String in ArtLibrary.fighter_paths(id):
			if id == "jisoo" and path.contains("/effects/jisoo-"):
				continue # all three rejected in review (tools/import_art_skip.txt): the game's own burst is drawn
			check(FileAccess.file_exists(path), "%s exists" % path)
		for slot: String in ["neutral", "effort", "hurt", "dizzy", "happy", "smug", FighterPainter.FLAT_FACE]:
			check(rig["parts"]["head"]["textures"].has(slot), "%s has the %s face" % [id, slot])
		for path: String in ArtLibrary.arena_paths(id):
			check(FileAccess.file_exists(path), "%s exists" % path)
		check_eq((ArtLibrary.arena(id).get("platforms", []) as Array).size(), ArenaStages.by_id(id).platforms.size(), "%s: a piece for every platform of the stage" % id)
		check_eq((ArtLibrary.arena(id).get("hazards", []) as Array).size(), ArenaStages.by_id(id).hazard_kinds.size(), "%s: a picture for every hazard of the stage" % id)
	for kind: String in ["hit", "dodge", "landing"]:
		check(ArtLibrary.effect_texture("jisoo", kind) == null, "Jisoo's rejected %s picture (a six-pointed star) is left out" % kind)
		check(not FileAccess.file_exists(ArtLibrary.effect_path("jisoo", kind)), "and its file is not shipped")
	check(ArtLibrary.effect_texture("raj", "dodge") != null, "Raj's dodge picture is there")
	check(ArtLibrary.effect_texture("veer", "hit") != null, "Veer's hit picture is there")


## The new heads are 384 px pictures drawn into the rig's box, so they are as big on screen as the
## others' (Shan's is 144 art px across).
func test_the_new_heads_are_drawn_as_big_as_the_others() -> void:
	var shan := _head_rect("shahn")
	for id: String in NEW:
		var r := _head_rect(id)
		check(r.size.x >= shan.size.x * 0.9 and r.size.x <= shan.size.x * 1.15, "%s's head is %s wide, Shan's %s" % [id, r.size.x, shan.size.x])
		check(r.size.y >= shan.size.y * 0.9 and r.size.y <= shan.size.y * 1.15, "%s's head is %s tall, Shan's %s" % [id, r.size.y, shan.size.y])
		var tex := ArtLibrary.character_texture(id, str(ArtLibrary.character(id)["parts"]["head"]["textures"]["neutral"]))
		check(tex != null and tex.get_width() == 384, "%s's head picture is 384 px (scaled into the box)" % id)


func _head_rect(id: String) -> Rect2:
	var p := FighterPainter.new(id)
	for e: Array in p._build_plan("idle", p._clip("idle"), 0):
		if e[0] == "head":
			return e[7]
	return Rect2()


func _slots(p: FighterPainter, clip_name: String, f: int) -> Dictionary:
	var out := {}
	var parts: Dictionary = p._rig["parts"]
	for part: String in ["frontHand", "backHand"]:
		out[part] = p._slot(p._clip(clip_name), part, f, parts[part])
	return out


func _file_of(p: FighterPainter, clip_name: String, f: int, part: String) -> String:
	var spec: Dictionary = p._rig["parts"][part]
	return str(p._look(part, p._slot(p._clip(clip_name), part, f, spec), spec)[2])


## Raj's and Jisoo's own clips put a toy blaster in the hand; with a weapon in hand the hand is
## the plain one, and the plans of the two are kept apart.
func test_blaster_hands_show_until_a_weapon_is_held() -> void:
	for id: String in ["raj", "jisoo"]:
		var p := FighterPainter.new(id)
		check(p._has_blaster, "%s has a blaster hand" % id)
		check_eq(_file_of(p, "idle", 0, "frontHand"), "frontHand-blaster.wbin", "%s idles with the blaster" % id)
		check_eq(_file_of(p, "jab", 4, "frontHand"), "frontHand-blaster.wbin", "%s jabs with the blaster" % id)
		var unarmed: Array = p._fast_plan("idle", p._clip("idle"), 0)
		var f := Fighter.new()
		f.weapon = 3
		p.observe(f, 1)
		check(p._armed, "%s is armed" % id)
		check_eq(_file_of(p, "idle", 0, "frontHand"), "frontHand.wbin", "%s holds a weapon in a plain hand" % id)
		check_eq(_file_of(p, "jab", 4, "backHand"), "backHand.wbin", "%s's other hand is plain too" % id)
		var armed: Array = p._fast_plan("idle", p._clip("idle"), 0)
		check(not is_same(armed, unarmed) and armed[3] != unarmed[3], "%s: the armed plan is its own" % id)
		check(p._fasts.has("idle|armed") and p._fasts.has("idle"), "%s: both plans are kept" % id)
		f.weapon = Weapons.NONE
		p.observe(f, 2)
		check(not p._armed, "%s put it down" % id)
		check(is_same(p._fast_plan("idle", p._clip("idle"), 0), unarmed), "%s: the blaster plan is back" % id)
		check_eq(_file_of(p, "idle", 0, "frontHand"), "frontHand-blaster.wbin", "%s has the blaster again" % id)
	# A fighter without the slot is never "armed": one set of plans.
	var shan := FighterPainter.new("shahn")
	var held := Fighter.new()
	held.weapon = 3
	shan.observe(held, 1)
	check(not shan._has_blaster and not shan._armed, "Shan has no blaster")
	shan._fast_plan("idle", shan._clip("idle"), 0)
	check(shan._fasts.has("idle") and not shan._fasts.has("idle|armed"), "Shan's plans are keyed as before")
	# Raj's moves on Shan's hands: no blaster picture to show, so the plain hand.
	var mixed := FighterPainter.new(ArtLibrary.make_mix("shahn", "shahn", "shahn", "raj", "M"))
	check(str(mixed._look("frontHand", mixed._slot(mixed._clip("idle"), "frontHand", 0, mixed._rig["parts"]["frontHand"]), mixed._rig["parts"]["frontHand"])[2]).ends_with("frontHand.wbin"), "a mix without the picture keeps its plain hand")


## The v11 fighters' "secondary" piece is drawn (behind the head); their "detail" and every older
## fighter's spring pieces are not.
func test_the_new_fighters_secondary_piece_is_drawn() -> void:
	for id: String in NEW:
		var p := FighterPainter.new(id)
		var drawn := {}
		var order: Array = []
		for e: Array in p._build_plan("idle", p._clip("idle"), 0):
			order.append(e[0])
			if not e[5] and e[6] != null:
				drawn[e[0]] = true
		check(drawn.has("secondary"), "%s's secondary piece is drawn" % id)
		check(not drawn.has("detail"), "%s's detail is not" % id)
		check(order.find("secondary") < order.find("head"), "%s: it is behind the head" % id)
		check(p._springs.is_empty(), "%s: no live spring, so the packed plan still draws them" % id)
		var fast: Array = p._fast_plan("idle", p._clip("idle"), 0)
		check_eq((fast[3] as Array).size(), drawn.size(), "%s: the packed plan draws the same parts" % id)
	var old := FighterPainter.new("aman")
	for e: Array in old._build_plan("idle", old._clip("idle"), 0):
		check(e[0] != "secondary" or e[5], "Aman's spring pieces stay off")
	# A mix with a new head brings the piece along.
	var mixed := FighterPainter.new(ArtLibrary.make_mix("veer", "shahn", "shahn", "shahn", "M"))
	var has := false
	for e: Array in mixed._build_plan("idle", mixed._clip("idle"), 0):
		has = has or (e[0] == "secondary" and not e[5] and e[6] != null)
	check(has, "a mix with Veer's head has his shoulder caps")


## Veer and Dewashish carry four clips for the pick-up-and-throw power, with a "hold" track that
## is no part of the rig, and the shared clips have "held" and "thrown". No rule plays them yet;
## they must plan and draw like any clip.
func test_the_special_clips_and_their_hold_track_plan_without_trouble() -> void:
	for id: String in ["veer", "dewashish"]:
		var p := FighterPainter.new(id)
		for clip_name: String in ["special_grab", "special_lift", "special_carry", "special_throw"]:
			var meta: Variant = p._meta(clip_name)
			if not check(meta != null, "%s has %s" % [id, clip_name]):
				continue
			check((meta[0]["tracks"] as Dictionary).has("hold"), "%s %s has the hold track" % [id, clip_name])
			for f in int(meta[1]):
				var fast: Array = p._fast_plan(clip_name, meta[0], f)
				if (fast[3] as Array).size() < 5:
					check(false, "%s %s frame %d draws %d parts" % [id, clip_name, f, (fast[3] as Array).size()])
					break
			for e: Array in p._build_plan(clip_name, meta[0], 0):
				check(e[0] != "hold", "%s %s: the hold track is not a part" % [id, clip_name])
	var shan := FighterPainter.new("shahn")
	for clip_name: String in ["held", "thrown"]:
		var meta: Variant = shan._meta(clip_name)
		if check(meta != null, "the shared %s is there" % clip_name):
			check((shan._fast_plan(clip_name, meta[0], 0)[3] as Array).size() >= 5, "Shan draws whole in %s" % clip_name)
	check(ArtLibrary.clip("shahn", "special_grab").is_empty(), "nobody else has the special clips")


func test_shalinis_dodge_stays_visible() -> void:
	for clip_name: String in ["dodge_spot", "dodge_dash", "dodge_air"]:
		var least := 1.0
		for keys: Array in (ArtLibrary.clip("shalini", clip_name)["tracks"] as Dictionary).values():
			for k: Array in keys:
				least = minf(least, float(k[6]))
		check(least >= 0.35, "Shalini's %s fades to %s at the least" % [clip_name, least])


## The new stages in the GDScript sim: 15 platforms, 3 hazards, and every platform reached from the
## floor by steps of at most 5.5 m up across at most 4 m, at both sizes (the C# twin:
## ArtPackV11StageTests; the two sims' numbers are compared by the stage hashes).
func test_the_new_stages_load_and_are_reachable() -> void:
	var rise := Fx.ratio(11, 2)
	var reach := Fx.from_int(4)
	for id: String in NEW:
		for size: int in [StageDefinition.SIZE_NORMAL, StageDefinition.SIZE_BIG]:
			var stage := StageDefinition.by_id(id, size)
			if not check(stage != null, "%s loads" % id):
				continue
			var p: Array[FxRect] = stage.platforms
			check_eq(p.size(), 15, "%s platforms" % id)
			check_eq(stage.hazard_kinds.size(), 3, "%s hazards" % id)
			var reached := {0: true}
			var grew := true
			while grew:
				grew = false
				for i in p.size():
					if reached.has(i):
						continue
					for j: int in reached.keys():
						var gap: int = maxi(0, maxi(p[i].min_x, p[j].min_x) - mini(p[i].max_x, p[j].max_x))
						if p[i].max_y - p[j].max_y <= rise and gap <= reach:
							reached[i] = true
							grew = true
							break
			check_eq(reached.size(), p.size(), "%s (size %d): every platform is reachable" % [id, size])
	var harsh := ArenaStages.by_id("harsh")
	check_eq(Array(harsh.hazard_kinds), [Hazards.PUSH, Hazards.LAUNCH, Hazards.PUSH], "harsh is the flyover: conveyor, spring, gust")


## A short CPU brawl of 15 on each new arena, the new fighters among them: the sim runs and the
## view's cast is drawn from their art.
func test_a_match_of_the_new_fighters_runs_on_each_new_arena() -> void:
	for id: String in NEW:
		var rules := MatchRules.room(StageDefinition.by_id(id, StageDefinition.SIZE_BIG), 10)
		var state := Simulation.create_initial_state(rules, 15, 11)
		var inputs := PackedInt32Array()
		inputs.resize(15)
		for f in 240:
			for i in 15:
				inputs[i] = (Buttons.RIGHT | Buttons.JUMP) if (f + i * 7) % 90 < 45 else (Buttons.LEFT | Buttons.HEAVY)
			Simulation.advance(state, rules, inputs)
		check_eq(state.frame, 240, "%s: the match ran" % id)


## The longest name of the cast is set smaller on a narrow chip instead of being cut.
func test_a_long_name_is_set_smaller_to_fit_its_chip() -> void:
	var font := ThemeDB.fallback_font
	var fitted := UiTheme.fit_size(font, "Dewashish", 142.0, UiTheme.SMALL)
	check(fitted <= UiTheme.SMALL and fitted >= 16, "a size in range")
	check(font.get_string_size("Dewashish", HORIZONTAL_ALIGNMENT_LEFT, -1, fitted).x <= 142.0 or fitted == 16, "Dewashish fits a face chip")
	check_eq(UiTheme.fit_size(font, "Raj", 142.0, UiTheme.SMALL), UiTheme.SMALL, "a short name keeps its size")
	check_eq(UiTheme.fit_size(font, "A very long name indeed", 20.0, 30, 16), 16, "never under the least size")
