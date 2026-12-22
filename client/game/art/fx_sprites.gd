class_name FxSprites
extends RefCounted
## The status and weapon effect strips (art pack v9, fx/): read from client/assets/fx/manifest.json
## (tools/import_art.py writes it), each strip a row of square frames, decoded once by ArtLibrary.
## One effect instance is one draw_texture_rect_region. Frames play on twos (30 a second at 60).
## Sizes are in metres (the manifest's sizeMetres, not frameSize / pxPerMetre): the caller turns them
## into pixels with its own pixels per metre. Drawing only: nothing here touches the sim.
## Every caller keeps its shape drawing for when a strip is missing (draw() returns false).

const MANIFEST := ArtLibrary.ROOT + "/fx/manifest.json"

## Off: every effect falls back to its shapes (tests, and an A/B of the drawing cost).
static var enabled := true

static var _specs: Dictionary = {} # key -> {path, frames, size, anchor, loop, metres}
static var _loaded := false


static func _load() -> void:
	_loaded = true
	var text := FileAccess.get_file_as_string(MANIFEST)
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	if not parsed is Dictionary:
		return
	var effects: Dictionary = (parsed as Dictionary).get("effects", {})
	for key: String in effects.keys():
		var e: Dictionary = effects[key]
		var size := int(e.get("frameSize", 0))
		var frames := int(e.get("frames", 0))
		if size <= 0 or frames <= 0:
			continue
		var anchor: Array = e.get("anchor", [0.5, 0.5])
		_specs[key] = {
			"path": "%s/fx/%s" % [ArtLibrary.ROOT, str(e.get("file", key + ".wbin"))],
			"frames": frames,
			"size": float(size),
			"anchor": Vector2(float(anchor[0]), float(anchor[1])) * float(size),
			"loop": bool(e.get("loop", false)),
			"metres": float(e.get("sizeMetres", float(size) / 72.0)),
		}


## The effect's spec, or {} if it isn't in the manifest (or sprites are off).
static func spec(key: String) -> Dictionary:
	if not enabled:
		return {}
	if not _loaded:
		_load()
	return _specs.get(key, {})


## Whether the effect can be drawn: listed, and its strip decodes.
static func has(key: String) -> bool:
	var s := spec(key)
	return not s.is_empty() and ArtLibrary.fx_texture(s["path"]) != null


static func frames(key: String) -> int:
	return int(spec(key).get("frames", 0))


## The effect's own size in metres (its frame's width), or 0.
static func metres(key: String) -> float:
	return float(spec(key).get("metres", 0.0))


## The frame to show `age` frames (at 60 a second) after it started: on twos, looping or holding
## the last.
static func frame_at(key: String, age: int) -> int:
	var s := spec(key)
	if s.is_empty():
		return 0
	var n := int(s["frames"])
	var f := maxi(0, age) / 2
	return f % n if bool(s["loop"]) else mini(n - 1, f)


## Draws frame `frame` of the effect with its anchor at `at`, the frame `width` pixels wide, turned
## by `angle`, mirrored when `flip` is negative, stretched by `stretch` (x along the frame, y down it)
## and faded by `alpha`. False (nothing drawn) when the effect or its strip is missing.
static func draw(ci: CanvasItem, key: String, frame: int, at: Vector2, width: float, flip := 1.0, angle := 0.0,
		alpha := 1.0, stretch := Vector2.ONE, tint := Color.WHITE) -> bool:
	var s := spec(key)
	if s.is_empty() or width <= 0.0 or alpha <= 0.0:
		return not s.is_empty()
	var tex := ArtLibrary.fx_texture(s["path"])
	if tex == null:
		return false
	var size: float = s["size"]
	var k := width / size
	var f := clampi(frame, 0, int(s["frames"]) - 1)
	var anchor: Vector2 = s["anchor"]
	ci.draw_set_transform(at, angle, Vector2(k * stretch.x * (-1.0 if flip < 0.0 else 1.0), k * stretch.y))
	ci.draw_texture_rect_region(tex, Rect2(-anchor, Vector2(size, size)), Rect2(f * size, 0.0, size, size), Color(tint, tint.a * alpha))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	return true


## The comic stamp for a shout, by its exact words, or "".
static func word_key(text: String) -> String:
	match text:
		"HOME RUN!": return "word-home-run"
		"STRIKE!": return "word-strike"
		"SPAGHETTIFIED!": return "word-spaghettified"
		"CLANG!": return "word-clang"
		"CRACK!": return "word-crack"
		"POOF!": return "word-poof"
		"CANCELLED!": return "word-cancelled"
		"WHEE!": return "word-whee"
		"KO!": return "word-ko"
	return ""


## Every strip's path, for the warm-up (decoded before a match, not in the middle of one).
static func paths() -> Array:
	if not _loaded:
		_load()
	var out: Array = []
	for key: String in _specs.keys():
		out.append(_specs[key]["path"])
	return out
