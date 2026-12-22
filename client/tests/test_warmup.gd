extends TestCase
## The warm-up (ArtLibrary, SoundDirector): pictures and sounds a match needs are decoded in the
## background ahead of time, so the match never stops to decode one. Presentation only.


func _pump_until_warm(sound: SoundDirector) -> bool:
	for n in 3000:
		ArtLibrary.pump(true)
		if sound != null:
			sound.pump(true)
		if ArtLibrary.warming() == 0 and (sound == null or sound.warming() == 0):
			return true
		OS.delay_msec(2)
	return false


func test_a_fighters_pictures_are_all_decoded_ahead_of_time() -> void:
	var id := str(ArtLibrary.fighters()[3]["id"])
	ArtLibrary.warm_fighter(id)
	check(ArtLibrary.warming() > 0, "the fighter's pictures are named")
	var named := ArtLibrary.warming()
	ArtLibrary.warm_fighter(id)
	check_eq(ArtLibrary.warming(), named, "naming them twice adds nothing")
	check(_pump_until_warm(null), "they all become textures")
	var parts: Dictionary = ArtLibrary.character(id)["parts"]
	var count := 0
	for part: String in parts.keys():
		var textures: Dictionary = parts[part].get("textures", {})
		for slot: String in textures.keys():
			count += 1
			var path := "%s/characters/%s/%s" % [ArtLibrary.ROOT, id, textures[slot]]
			check(ArtLibrary._textures.get(path, null) != null, "%s.%s is ready before it is drawn" % [part, slot])
	check(count >= 10, "a fighter has many faces and smears (%d)" % count)
	ArtLibrary.warm_fighter(id)
	check_eq(ArtLibrary.warming(), 0, "a warm fighter needs nothing more")


func test_a_mixed_fighters_parts_are_warmed_from_their_owners() -> void:
	var ids := ArtLibrary.fighters()
	var mix := ArtLibrary.make_mix(str(ids[5]["id"]), str(ids[6]["id"]), str(ids[7]["id"]), str(ids[8]["id"]), "Mixy")
	ArtLibrary.warm_fighter(mix)
	check(ArtLibrary.warming() > 0, "its parts are named")
	check(_pump_until_warm(null), "and decoded")
	var head: Dictionary = ArtLibrary.character(mix)["parts"]["head"]["textures"]
	var file := str(head.values()[0])
	check(ArtLibrary._textures.get("%s/characters/%s" % [ArtLibrary.ROOT, file], null) != null, "the head's face comes from its owner's folder")


func test_a_picture_asked_for_while_it_is_warming_is_still_drawn() -> void:
	var id := str(ArtLibrary.fighters()[9]["id"])
	ArtLibrary.warm_fighter(id)
	# Drawn at once, before any pump: the texture is there, and nothing is left dangling.
	var parts: Dictionary = ArtLibrary.character(id)["parts"]
	var file := str((parts["head"]["textures"] as Dictionary).values()[0])
	check(ArtLibrary.character_texture(id, file) != null, "asked for straight away, it is decoded on the spot")
	check(_pump_until_warm(null), "the rest still finish")
	check(ArtLibrary.character_texture(id, file) != null, "and the one drawn early is kept")


func test_every_weapon_and_sound_is_ready_before_a_match_needs_it() -> void:
	var sound := SoundDirector.new()
	Engine.get_main_loop().root.add_child(sound)
	sound.warm_all()
	ArtLibrary.warm_weapons()
	check(sound.warming() > 100, "the sounds are named (%d)" % sound.warming())
	check(_pump_until_warm(sound), "everything finishes loading")
	for weapon in Weapons.crate_list():
		check(ArtLibrary._textures.get("%s/weapons/%d.wbin" % [ArtLibrary.ROOT, weapon], null) != null, "weapon %d's picture is ready" % weapon)
	check(sound._streams.get("res://audio/sfx/hit.wav", null) != null, "the hit sound is loaded")
	check(sound._streams.get("res://audio/sfx/weapon_%d.wav" % Weapons.crate_list()[0], null) != null, "a weapon's sound is loaded")
	sound.warm_all()
	check_eq(sound.warming(), 0, "naming them again adds nothing")
	sound.queue_free()


func test_an_image_made_early_on_the_main_thread_is_not_kept_twice() -> void:
	var id := str(ArtLibrary.fighters()[11]["id"])
	ArtLibrary.warm_fighter(id)
	var parts: Dictionary = ArtLibrary.character(id)["parts"]
	var file := str((parts["head"]["textures"] as Dictionary).values()[0])
	check(ArtLibrary.character_texture(id, file) != null, "drawn at once, it is decoded on the spot")
	check(_pump_until_warm(null), "the rest still finish")
	OS.delay_msec(200) # the worker that was decoding the early one is done by now
	ArtLibrary.pump(false)
	ArtLibrary._mutex.lock()
	var left := ArtLibrary._decoded.size()
	ArtLibrary._mutex.unlock()
	check_eq(left, 0, "no decoded image is left waiting for a texture that already exists")


func test_while_a_match_waits_for_its_art_nothing_is_decoded_inside_a_draw() -> void:
	if not ArtLibrary.threaded():
		return
	var id := str(ArtLibrary.fighters()[13]["id"])
	var paths := ArtLibrary.warm_match(PackedStringArray([id]), "rooftops")
	var parts: Dictionary = ArtLibrary.character(id)["parts"]
	var file := str((parts["head"]["textures"] as Dictionary).values()[0])
	ArtLibrary.defer = true
	var before := ArtLibrary.sync_decodes
	var was_ready := ArtLibrary._textures.has("%s/characters/%s/%s" % [ArtLibrary.ROOT, id, file])
	var early := ArtLibrary.character_texture(id, file)
	check(was_ready or early == null, "still warming: drawn without it for now")
	check_eq(ArtLibrary.sync_decodes, before, "and not decoded on the main thread")
	check(_pump_until_warm(null), "the warm-up hands everything over")
	check_eq(ArtLibrary.pending(paths), 0, "nothing the match needs is left")
	check(ArtLibrary.character_texture(id, file) != null, "then it is drawn")
	ArtLibrary.defer = false


func test_an_arenas_hazard_states_are_warmed_with_it() -> void:
	var paths := ArtLibrary.arena_paths("rooftops")
	for state in ["idle", "warning", "active", "cooldown"]:
		check(paths.has("%s/arenas/rooftops/spring-%s.wbin" % [ArtLibrary.ROOT, state]), "the spring's %s picture is named" % state)
	check(paths.has("%s/arenas/rooftops/far.wbin" % ArtLibrary.ROOT), "and the layers")
	for path: String in paths:
		check(FileAccess.file_exists(path), "%s exists" % path)


func test_a_weapons_painted_area_is_measured_off_the_main_thread() -> void:
	var crates := Weapons.crate_list()
	var weapon: int = crates[crates.size() - 1]
	var path := "%s/weapons/%d.wbin" % [ArtLibrary.ROOT, weapon]
	# Afresh, whatever earlier tests loaded.
	ArtLibrary._textures.erase(path)
	ArtLibrary._used_rects.erase(weapon)
	ArtLibrary._mutex.lock()
	ArtLibrary._measured.erase(path)
	ArtLibrary._mutex.unlock()
	ArtLibrary.warm([path])
	check(_pump_until_warm(null), "the weapon finishes")
	ArtLibrary._mutex.lock()
	var measured: Variant = ArtLibrary._measured.get(path, null)
	ArtLibrary._mutex.unlock()
	check(measured is Rect2 and (measured as Rect2).size.x > 0.0, "the worker measured weapon %d" % weapon)
	check_eq(ArtLibrary.weapon_used_rect(weapon), measured, "and the drawing uses it")
