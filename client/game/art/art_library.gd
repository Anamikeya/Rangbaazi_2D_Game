class_name ArtLibrary
extends RefCounted
## Loads the art imported by tools/import_art.py (client/assets): fighters' rigs and moves, the
## shared moves, arenas' layers and platform pieces, and the index of names. Images are stored as
## .wbin (WebP or PNG bytes) and decoded here, so the build keeps them at their small original size.
## Everything is cached after first use. Presentation only: nothing here touches the sim.

const ROOT := "res://assets"

static var _index: Dictionary = {}
static var _characters: Dictionary = {}
static var _arenas: Dictionary = {}
static var _shared: Dictionary = {}
static var _textures: Dictionary = {}
static var _weapons: Dictionary = {}
static var _used_rects: Dictionary = {} # weapon id -> Rect2 (weapon_used_rect)


static func index() -> Dictionary:
	if _index.is_empty():
		var text := FileAccess.get_file_as_string(ROOT + "/index.json")
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		_index = parsed if parsed is Dictionary else {"fighters": [], "arenas": [], "easings": []}
	return _index


## [{id, name, role, type}] for the 38 fighters, in the cast's order.
static func fighters() -> Array:
	return index().get("fighters", [])


## [{id, folder, title}] for the arenas; id is the sim's stage id.
static func arenas() -> Array:
	return index().get("arenas", [])


## A mixed fighter (the character creator): "mix.<head>.<hands>.<feet>.<moves>.<name>", each of the
## four one of the 38 fighters' ids. The head brings its faces and hat; the moves are how it's
## animated. The same string goes to the room server (ArenaLimits.CleanCharacter checks it too).
const MIX := "mix."


static func is_mix(id: String) -> bool:
	return id.begins_with(MIX)


static func make_mix(head: String, hands: String, feet: String, moves: String, name: String) -> String:
	return "%s%s.%s.%s.%s.%s" % [MIX, head, hands, feet, moves, GameSettings.clean_name(name)]


## [head, hands, feet, moves, name] of a mixed fighter, or empty if the id isn't a valid one.
static func mix_parts(id: String) -> PackedStringArray:
	var bits := id.split(".")
	if not is_mix(id) or bits.size() != 6:
		return PackedStringArray()
	for i in range(1, 5):
		if not is_fighter(bits[i]):
			return PackedStringArray()
	return PackedStringArray([bits[1], bits[2], bits[3], bits[4], GameSettings.clean_name(bits[5])])


static func is_fighter(id: String) -> bool:
	for f: Dictionary in fighters():
		if f["id"] == id:
			return true
	return false


## The one of the 38 a fighter looks and sounds like: itself, or a mixed fighter's head.
static func look(id: String) -> String:
	var m := mix_parts(id)
	return m[0] if not m.is_empty() else id


## The one of the 38 a fighter moves like: itself, or a mixed fighter's moves piece. The special
## power follows it (Powers.for_fighter): the special_* clips are part of a fighter's moves.
static func moves_of(id: String) -> String:
	var m := mix_parts(id)
	return m[3] if not m.is_empty() else id


static func fighter_name(id: String) -> String:
	if is_mix(id):
		var m := mix_parts(id)
		if m.is_empty():
			return "Custom"
		# No name typed: called after its head's fighter (CharacterCreator.NAME_SUFFIX).
		return m[4] if m[4] != "" else GameSettings.clean_name(fighter_name(m[0]) + " Jr")
	for f: Dictionary in fighters():
		if f["id"] == id:
			return str(f["name"])
	return id.capitalize()


static func fighter_role(id: String) -> String:
	if is_mix(id):
		return "Your own fighter"
	for f: Dictionary in fighters():
		if f["id"] == id:
			return str(f.get("role", ""))
	return ""


## The character id of the fighter an arena belongs to, or "".
static func arena_owner(id: String) -> String:
	for a: Dictionary in arenas():
		if a["id"] == id:
			return str(a.get("owner", a.get("folder", "")))
	return ""


static func arena_title(id: String) -> String:
	for a: Dictionary in arenas():
		if a["id"] == id:
			return str(a["title"])
	return id.capitalize()


## A fighter's rig and moves ({parts, clips}), or {} if it isn't in the assets.
static func character(id: String) -> Dictionary:
	if not _characters.has(id) and is_mix(id):
		_characters[id] = _compose(id)
	if not _characters.has(id):
		var text := FileAccess.get_file_as_string("%s/characters/%s/clips.json" % [ROOT, id])
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		_characters[id] = parsed if parsed is Dictionary else {}
	return _characters[id]


## A mixed fighter's rig: the head (with its hat and extras), hands and feet of three fighters,
## animated with a fourth's moves. Texture files are written "<fighter>/<file>".
static func _compose(id: String) -> Dictionary:
	var m := mix_parts(id)
	if m.is_empty():
		return {}
	var parts := {}
	_take(parts, m[0], ["head"], "")
	_take(parts, m[1], ["backHand", "frontHand"], "hand_")
	_take(parts, m[2], ["backFoot", "frontFoot"], "foot_")
	return {"id": id, "parts": parts, "clips": character(m[3]).get("clips", {})}


## Copies the named parts of a fighter's rig, and the extras that ride on them, into `out`.
static func _take(out: Dictionary, from: String, names: Array, prefix: String) -> void:
	var source: Dictionary = character(from).get("parts", {})
	for part: String in source.keys():
		var spec: Dictionary = source[part]
		var named := names.has(part)
		if not named and not names.has(str(spec.get("parent", ""))):
			continue
		var copy := spec.duplicate(true)
		var textures: Dictionary = copy.get("textures", {})
		for slot: String in textures.keys():
			textures[slot] = "%s/%s" % [from, textures[slot]]
		out[part if named or prefix == "" else prefix + part] = copy


## The 18 moves every fighter shares (a fighter's own version, if any, wins), and "held" and
## "thrown" (art pack v11: for a fighter Veer or Dewashish carries or has thrown; FighterPainter).
static func shared_clips() -> Dictionary:
	if _shared.is_empty():
		var text := FileAccess.get_file_as_string(ROOT + "/shared/clips.json")
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		_shared = (parsed as Dictionary).get("clips", {}) if parsed is Dictionary else {}
	return _shared


## A fighter's move: their own if they have one, otherwise the shared one, otherwise one of the hit
## reactions and weapon swings the game makes itself (HitReact), otherwise {}.
static func clip(character_id: String, clip_name: String) -> Dictionary:
	var own: Dictionary = character(character_id).get("clips", {})
	if own.has(clip_name):
		return own[clip_name]
	var shared := shared_clips()
	return shared[clip_name] if shared.has(clip_name) else HitReact.clip(clip_name)


## An arena's {title, layers, pieces, platforms}, or {}.
static func arena(stage_id: String) -> Dictionary:
	if not _arenas.has(stage_id):
		var text := FileAccess.get_file_as_string("%s/arenas/%s/arena.json" % [ROOT, stage_id])
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		_arenas[stage_id] = parsed if parsed is Dictionary else {}
	return _arenas[stage_id]


static func character_texture(character_id: String, file: String) -> Texture2D:
	if file.contains("/"): # a mixed fighter's part: "<fighter>/<file>"
		return _texture("%s/characters/%s" % [ROOT, file])
	return _texture("%s/characters/%s/%s" % [ROOT, character_id, file])


static func arena_texture(stage_id: String, file: String) -> Texture2D:
	return _texture("%s/arenas/%s/%s" % [ROOT, stage_id, file])


## A fighter's effect sprite: kind is "hit", "dodge", "landing" or "throw" (the burst as a strongman
## lets someone go: only Veer and Dewashish have one). Null if there is none. The first three go
## with the fighter's look (a mixed fighter's head); the throw's with its moves, as the power does.
static func effect_texture(character_id: String, kind: String) -> Texture2D:
	if character_id == "":
		return null
	return _texture(effect_path(character_id, kind))


## The file of effect_texture().
static func effect_path(character_id: String, kind: String) -> String:
	return "%s/effects/%s-%s.wbin" % [ROOT, moves_of(character_id) if kind == THROW_EFFECT else look(character_id), kind]


const THROW_EFFECT := "throw"


## An effect strip (FxSprites) by its path under assets/fx, or null.
static func fx_texture(path: String) -> Texture2D:
	return _texture(path)


## A weapon's sprite (tools/cut_weapons.gd), by the sim's weapon id, or null.
static func weapon_texture(weapon: int) -> Texture2D:
	return _texture("%s/weapons/%d.wbin" % [ROOT, weapon])


## The part of a weapon's sprite that has paint in it (pixels), or an empty Rect2 when there is
## no sprite. Worked out once per weapon from the texture and kept: some sprites (the v9
## trampoline) carry blank rows that would squash and lift the drawing.
static func weapon_used_rect(weapon: int) -> Rect2:
	if _used_rects.has(weapon):
		return _used_rects[weapon]
	var path := "%s/weapons/%d.wbin" % [ROOT, weapon]
	var tex := weapon_texture(weapon)
	var used := Rect2()
	if tex != null:
		# The warm-up worker measured it from the decoded image; reading the texture back from the
		# GPU is the last resort (a mid-match stall).
		_mutex.lock()
		var measured: Variant = _measured.get(path, null)
		_mutex.unlock()
		if measured is Rect2:
			used = measured
		else:
			var image := tex.get_image()
			used = Rect2(image.get_used_rect()) if image != null else Rect2(Vector2.ZERO, tex.get_size())
		if used.size.x < 1.0 or used.size.y < 1.0:
			used = Rect2(Vector2.ZERO, tex.get_size())
	_used_rects[weapon] = used
	return used


## A weapon's grip point (0..1 across the sprite), by the sim's weapon id.
static func weapon_grip(weapon: int) -> Vector2:
	if _weapons.is_empty():
		var text := FileAccess.get_file_as_string(ROOT + "/weapons/weapons.json")
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		_weapons = parsed if parsed is Dictionary else {"_": {}}
	var w: Dictionary = _weapons.get(str(weapon), {})
	var g: Array = w.get("grip", [0.5, 0.5])
	return Vector2(float(g[0]), float(g[1]))


## Decodes a .wbin (WebP, or PNG for a few parts) once and keeps it. One the warm-up has already
## decoded only needs handing to the renderer.
static func _texture(path: String) -> Texture2D:
	if _textures.has(path):
		return _textures[path]
	var image: Image = null
	var had := false
	if _warming.has(path):
		if defer and not _pumping and threaded():
			return null # still with the workers or waiting for pump(): drawn without it for now
		_mutex.lock()
		had = _decoded.has(path)
		image = _decoded.get(path, null)
		_decoded.erase(path)
		_mutex.unlock()
		_warming.erase(path)
	var from := Time.get_ticks_usec()
	if not had:
		image = _decode(path)
		sync_decodes += 1
	var tex: Texture2D = ImageTexture.create_from_image(image) if image != null else null
	_textures[path] = tex
	if not had:
		sync_usec += Time.get_ticks_usec() - from
	elif not _pumping:
		late_uploads += 1 # decoded ahead, but asked for before pump() handed it over
		late_usec += Time.get_ticks_usec() - from
	return tex


## A .wbin's image, or null. Touches no shared state, so a worker thread may call it.
static func _decode(path: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() <= 8:
		return null
	var image := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if bytes[0] == 0x89 and bytes[1] == 0x50: # PNG
		err = image.load_png_from_buffer(bytes)
	else:
		err = image.load_webp_from_buffer(bytes)
	return image if err == OK else null


# --- Warm-up: decoding ahead of time, so a match never stops to decode a face or a weapon. ---
# Decoding one image takes 20 to 400 ms on a phone. Asked for in the middle of a match, that is a
# freeze; so the scene names what a match will need (warm_*), worker threads decode it, and pump()
# hands a few finished images a frame to the renderer. On a build without threads (the web) pump()
# decodes one image a frame instead, and only while `idle` (no match is being played).

## How long pump() may spend handing images to the renderer in one frame: little during a match,
## more in the menu or while a match waits for its art (main.gd's hold before the first tick).
const PUMP_USEC_PLAYING := 1500
const PUMP_USEC_IDLE := 6000

static var _mutex := Mutex.new()
static var _warming: Dictionary = {} # path -> true: named, not yet a texture
static var _decoded: Dictionary = {} # path -> Image (or null): decoded, waiting for pump()
static var _queue: Array[String] = [] # without threads: still to decode, in order
static var _measured: Dictionary = {} # weapon path -> Rect2 of its painted pixels (from the worker)
static var _pumping := false
## While set, a texture still with the warm-up (decoding on a worker, or decoded and waiting for
## pump()) is drawn as missing (null, not kept) instead of being decoded or uploaded inside a draw:
## main.gd sets it while a new match waits for its art, and pump() hands it over within its budget.
static var defer := false

# Counters for the [perf] line (main.gd reads and clears them): images decoded on the main thread
# because they were needed before a worker had them, decoded ones asked for before pump() handed
# them over, and the time pump() spent handing images over.
static var sync_decodes := 0
static var sync_usec := 0
static var late_uploads := 0
static var late_usec := 0
static var pump_uploads := 0
static var pump_usec := 0


static func reset_counters() -> void:
	sync_decodes = 0
	sync_usec = 0
	late_uploads = 0
	late_usec = 0
	pump_uploads = 0
	pump_usec = 0


static func threaded() -> bool:
	return not OS.has_feature("web") or OS.has_feature("threads")


## Starts decoding these .wbin paths in the background. Ones already loaded or named are skipped.
static func warm(paths: Array) -> void:
	for path: String in paths:
		if _textures.has(path) or _warming.has(path) or not FileAccess.file_exists(path):
			continue
		_warming[path] = true
		if threaded():
			WorkerThreadPool.add_task(_warm_task.bind(path), false, "decode art")
		else:
			_queue.append(path)


static func _warm_task(path: String) -> void:
	var image := _decode(path)
	var used: Variant = null
	if image != null and path.contains("/weapons/"):
		used = Rect2(image.get_used_rect())
	_mutex.lock()
	if used != null:
		_measured[path] = used
	_decoded[path] = image # pump() drops it if the main thread made the texture meanwhile
	_mutex.unlock()


## Every frame, from the scene: turns finished images into textures, a few at a time.
static func pump(idle: bool) -> void:
	if _warming.is_empty():
		# A worker can still finish an image the main thread had to make itself (the last one
		# named): nobody would take it.
		_mutex.lock()
		if not _decoded.is_empty():
			_decoded.clear()
		_mutex.unlock()
		return
	if not threaded():
		if idle and not _queue.is_empty():
			_pumping = true
			_texture(_queue.pop_front())
			_pumping = false
		elif _queue.is_empty():
			_warming.clear()
		return
	var budget := PUMP_USEC_IDLE if idle else PUMP_USEC_PLAYING
	var from := Time.get_ticks_usec()
	_mutex.lock()
	var ready: Array = []
	for path: String in _decoded.keys():
		if _textures.has(path) or not _warming.has(path):
			_decoded.erase(path) # already a texture (decoded on the main thread): drop the copy
		else:
			ready.append(path)
	_mutex.unlock()
	var done := 0
	_pumping = true
	for path: String in ready:
		if done > 0 and Time.get_ticks_usec() - from >= budget:
			break
		_texture(path)
		done += 1
	_pumping = false
	pump_uploads += done
	pump_usec += Time.get_ticks_usec() - from


## Of these paths, how many aren't textures yet (named for warming and still decoding or waiting).
static func pending(paths: Array) -> int:
	var n := 0
	for path: String in paths:
		if _warming.has(path):
			n += 1
	return n


## How many named images aren't textures yet.
static func warming() -> int:
	return _warming.size()


static func warm_weapons() -> void:
	var paths: Array = []
	for weapon in range(1, WeaponTable.COUNT):
		paths.append("%s/weapons/%d.wbin" % [ROOT, weapon])
	warm(paths)


## The effect strips (FxSprites): small, but a match should not stop to decode one.
static func warm_fx() -> void:
	warm(FxSprites.paths())


## Every picture a fighter can show: each part's faces and smears, and their effects (a
## strongman's throw burst too).
static func warm_fighter(id: String) -> void:
	warm(fighter_paths(id))


## Every picture an arena can show: its layers, platform pieces, props, and each hazard's four
## states (the warning, active and cooling-down ones are first seen seconds into a match).
static func arena_paths(stage_id: String) -> Array:
	var files: Array = []
	_wbin_strings(arena(stage_id), files)
	var paths: Array = []
	for file: String in files:
		var path := "%s/arenas/%s/%s" % [ROOT, stage_id, file]
		if not paths.has(path):
			paths.append(path)
	return paths


static func _wbin_strings(value: Variant, out: Array) -> void:
	if value is Dictionary:
		for v: Variant in (value as Dictionary).values():
			_wbin_strings(v, out)
	elif value is Array:
		for v: Variant in value:
			_wbin_strings(v, out)
	elif value is String and (value as String).ends_with(".wbin"):
		out.append(value)


static func warm_arena(stage_id: String) -> void:
	warm(arena_paths(stage_id))


## The paths warm_fighter() names for a fighter.
static func fighter_paths(id: String) -> Array:
	var paths: Array = []
	if id == "":
		return paths
	var parts: Dictionary = character(id).get("parts", {})
	for part: String in parts.keys():
		var textures: Dictionary = parts[part].get("textures", {})
		for slot: String in textures.keys():
			var file := str(textures[slot])
			paths.append("%s/characters/%s" % [ROOT, file] if file.contains("/") else "%s/characters/%s/%s" % [ROOT, id, file])
	for kind: String in ["hit", "dodge", "landing"]:
		paths.append(effect_path(id, kind))
	if Powers.for_fighter(id) != Powers.NONE:
		paths.append(effect_path(id, THROW_EFFECT)) # a strongman's throw burst
	return paths


## Names everything a match of this cast on this arena will draw (fighters, the arena, effect
## strips, weapons) and returns the paths, so the scene can wait for them (pending()).
static func warm_match(cast: PackedStringArray, stage_id: String) -> Array:
	var paths: Array = []
	for id in cast:
		paths.append_array(fighter_paths(id))
	paths.append_array(arena_paths(stage_id))
	paths.append_array(FxSprites.paths())
	for weapon in range(1, WeaponTable.COUNT):
		paths.append("%s/weapons/%d.wbin" % [ROOT, weapon])
	warm(paths)
	return paths
