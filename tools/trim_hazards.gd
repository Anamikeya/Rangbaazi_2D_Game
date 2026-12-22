extends SceneTree
## Cuts blank rows off the top of hazard pictures whose canvas is taller than the hazard's other
## states, so every state fills the hazard's box at the same scale (the view stretches each state's
## whole picture into one box: a taller canvas squashes its art and the hazard jumps when its state
## changes). tools/import_art.py runs it after copying the arenas, from its HAZARD_TRIM table:
##   godot --headless --path client -s ../tools/trim_hazards.gd -- <client/assets/arenas folder> <arena>/<file>:<height> ...
## Each picture is cut down to <height> rows by dropping rows from the top, and only if every row
## dropped is fully transparent; a picture already that short is left alone (a fixed pack needs no
## trim). Pictures are written back as lossless WebP. Prints one line per picture:
## "TRIM <arena>/<file> <old height> -> <new height>", "TRIM_SKIP <arena>/<file> <why>".

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("TRIM_SKIP - no arenas folder given")
		quit(1)
		return
	var root: String = args[0]
	for n in range(1, args.size()):
		var spec: String = args[n]
		var colon := spec.rfind(":")
		if colon < 0:
			print("TRIM_SKIP %s bad spec" % spec)
			continue
		var rel := spec.substr(0, colon)
		var height := int(spec.substr(colon + 1))
		print(_trim(root.path_join(rel), rel, height))
	quit(0)


func _trim(path: String, rel: String, height: int) -> String:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return "TRIM_SKIP %s missing" % rel
	var image := Image.new()
	if image.load_webp_from_buffer(bytes) != OK and image.load_png_from_buffer(bytes) != OK:
		return "TRIM_SKIP %s not an image" % rel
	var old := image.get_height()
	if height <= 0 or old <= height:
		return "TRIM_SKIP %s already %d rows" % [rel, old]
	image.convert(Image.FORMAT_RGBA8)
	var cut := old - height
	for y in cut:
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.0:
				return "TRIM_SKIP %s row %d has paint (only %d blank rows on top)" % [rel, y, y]
	var trimmed := image.get_region(Rect2i(0, cut, image.get_width(), height))
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		return "TRIM_SKIP %s cannot write" % rel
	out.store_buffer(trimmed.save_webp_to_buffer(false))
	out.close()
	return "TRIM %s %d -> %d" % [rel, old, height]
