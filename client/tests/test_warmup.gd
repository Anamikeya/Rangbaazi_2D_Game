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
