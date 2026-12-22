extends SceneTree
## Takes the white backdrop out of hazard pictures that were exported without transparency, and
## checks every arena's hazard pictures for one. tools/import_art.py runs it after copying the arenas,
## with the pictures of its HAZARD_CLEAR list:
##   godot --headless --path client -s ../tools/clear_white.gd -- <client/assets/arenas folder> [<arena>/<file> ...]
## A picture named is cleared: every large near-white area goes (the backdrop, and what shows of it
## through an opening), edge pixels lose the white mixed into them, and the thin frame lines left at
## the sides go too. The picture keeps its size, so the hazard keeps its place. One already clear is
## left alone. Then each hazard picture of every arena is measured. Prints one line per finding:
## "CLEAR <arena>/<file> <pixels cleared>", "CLEAR_SKIP <arena>/<file> <why>",
## "WHITE_BACK <arena>/<file> <percent>" (more than WHITE_MOST of it is solid white: exit code 1).

const NEAR_WHITE := 232   # every channel at least this: backdrop
const AREA_LEAST := 300   # connected near-white pixels that make an area a backdrop, not a highlight
const WHITE_MOST := 0.2   # the whitest honest picture has under 0.1
const SLIVER := 4         # a leftover this narrow is a frame line of the picture, not art


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("CLEAR_SKIP - no arenas folder given")
		quit(1)
		return
	var root: String = args[0]
	for n in range(1, args.size()):
		print(_clear(root.path_join(args[n]), args[n]))
	var bad := false
	for arena in DirAccess.get_directories_at(root):
		var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(root.path_join(arena).path_join("arena.json")))
		if not info is Dictionary:
			continue
		for hazard: Dictionary in (info as Dictionary).get("hazards", []):
			for file: String in (hazard.get("states", {}) as Dictionary).values():
				var image := read(root.path_join(arena).path_join(file))
				if image != null and white_part(image) > WHITE_MOST:
					bad = true
					print("WHITE_BACK %s/%s %d%%" % [arena, file, roundi(100.0 * white_part(image))])
	quit(1 if bad else 0)


static func read(path: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(path)
	var image := Image.new()
	if bytes.is_empty() or (image.load_webp_from_buffer(bytes) != OK and image.load_png_from_buffer(bytes) != OK):
		return null
	image.convert(Image.FORMAT_RGBA8)
	return image


## How much of the picture is solid near-white.
static func white_part(image: Image) -> float:
	var d := image.get_data()
	var n := 0
	for i in range(0, d.size(), 4):
		if d[i + 3] > 250 and d[i] >= NEAR_WHITE and d[i + 1] >= NEAR_WHITE and d[i + 2] >= NEAR_WHITE:
			n += 1
	return n * 4.0 / maxf(1.0, d.size())


func _clear(path: String, rel: String) -> String:
	var image := read(path)
	if image == null:
		return "CLEAR_SKIP %s missing or not an image" % rel
	if white_part(image) <= WHITE_MOST:
		return "CLEAR_SKIP %s has no white backdrop" % rel
	var cleared := clear(image)
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		return "CLEAR_SKIP %s cannot write" % rel
	out.store_buffer(image.save_webp_to_buffer(false))
	out.close()
	return "CLEAR %s %d" % [rel, cleared]


## Clears the picture in place; returns how many pixels it emptied.
static func clear(image: Image) -> int:
	var w := image.get_width()
	var h := image.get_height()
	var d := image.get_data()
	var white := PackedByteArray()
	white.resize(w * h)
	for i in w * h:
		white[i] = 1 if d[i * 4 + 3] > 0 and mini(d[i * 4], mini(d[i * 4 + 1], d[i * 4 + 2])) >= NEAR_WHITE else 0
	var gone := PackedByteArray()
	gone.resize(w * h)
	var count := 0
	for area: PackedInt32Array in _areas(white, w, h):
		if area.size() >= AREA_LEAST:
			for i in area:
				gone[i] = 1
			count += area.size()
	# Pixels within two of the backdrop have some of it mixed in: how much, against the darkest
	# solid pixel near them, becomes their transparency, and that pixel their colour.
	var from := d.duplicate()
	for y in h:
		for x in w:
			var i := y * w + x
			if gone[i] != 0 or from[i * 4 + 3] == 0:
				continue
			var near := false
			var dark := i
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var nx := x + dx
					var ny := y + dy
					if nx < 0 or ny < 0 or nx >= w or ny >= h:
						continue
					var j := ny * w + nx
					if gone[j] != 0:
						near = true
					elif from[j * 4 + 3] > 0 and _light(from, j) < _light(from, dark):
						dark = j
			if not near:
				continue
			var room := 765.0 - _light(from, dark)
			var part := clampf((765.0 - _light(from, i)) / maxf(1.0, room), 0.0, 1.0)
			if part >= 0.95:
				continue
			for c in 3:
				d[i * 4 + c] = from[dark * 4 + c]
			d[i * 4 + 3] = int(from[i * 4 + 3] * part)
	for i in w * h:
		if gone[i] != 0:
			d[i * 4 + 3] = 0
	# What is left in slivers: the lines along the exported picture's own edges.
	var solid := PackedByteArray()
	solid.resize(w * h)
	for i in w * h:
		solid[i] = 1 if d[i * 4 + 3] > 0 else 0
	for area: PackedInt32Array in _areas(solid, w, h):
		var lo := w
		var hi := 0
		for i in area:
			lo = mini(lo, i % w)
			hi = maxi(hi, i % w)
		if hi - lo < SLIVER:
			for i in area:
				d[i * 4 + 3] = 0
			count += area.size()
	image.set_data(w, h, false, Image.FORMAT_RGBA8, d)
	return count


static func _light(d: PackedByteArray, i: int) -> int:
	return d[i * 4] + d[i * 4 + 1] + d[i * 4 + 2]


## The connected areas of the set pixels, as lists of indexes.
static func _areas(set_: PackedByteArray, w: int, h: int) -> Array:
	var left := set_.duplicate()
	var out: Array = []
	for start in w * h:
		if left[start] == 0:
			continue
		var area := PackedInt32Array([start])
		left[start] = 0
		var at := 0
		while at < area.size():
			var i := area[at]
			at += 1
			var x := i % w
			if x > 0 and left[i - 1] != 0:
				left[i - 1] = 0
				area.append(i - 1)
			if x < w - 1 and left[i + 1] != 0:
				left[i + 1] = 0
				area.append(i + 1)
			if i >= w and left[i - w] != 0:
				left[i - w] = 0
				area.append(i - w)
			if i < w * (h - 1) and left[i + w] != 0:
				left[i + w] = 0
				area.append(i + w)
		out.append(area)
	return out
