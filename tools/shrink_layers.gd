extends SceneTree
## Scales an arena's painted layers down to a largest width, keeping their shape. The v11 pack's
## layers are 2560x1440 where the older packs' are 1280x720: four times the pixels to decode and to
## keep in memory for the same place on screen (arena.json's w and h, which do not change).
## tools/import_art.py runs it after copying the arenas, when its LAYER_MAX_WIDTH is set:
##   godot --headless --path client -s ../tools/shrink_layers.gd -- <client/assets/arenas folder> <max width> <arena>/<file> ...
## A picture already that narrow is left alone. Pictures are written back as lossy WebP (quality
## 0.9, as the packs' layers are). Prints one line per picture:
## "SHRINK <arena>/<file> <old w>x<old h> -> <w>x<h>", "SHRINK_SKIP <arena>/<file> <why>".

const QUALITY := 0.9


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or int(args[1]) <= 0:
		print("SHRINK_SKIP - usage: <arenas folder> <max width> <arena>/<file> ...")
		quit(1)
		return
	for n in range(2, args.size()):
		print(_shrink(args[0].path_join(args[n]), args[n], int(args[1])))
	quit(0)


func _shrink(path: String, rel: String, max_width: int) -> String:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return "SHRINK_SKIP %s missing" % rel
	var image := Image.new()
	if image.load_webp_from_buffer(bytes) != OK and image.load_png_from_buffer(bytes) != OK:
		return "SHRINK_SKIP %s not an image" % rel
	var w := image.get_width()
	var h := image.get_height()
	if w <= max_width:
		return "SHRINK_SKIP %s already %d wide" % [rel, w]
	var new_h := maxi(1, (h * max_width + w / 2) / w)
	image.resize(max_width, new_h, Image.INTERPOLATE_LANCZOS)
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		return "SHRINK_SKIP %s cannot write" % rel
	out.store_buffer(image.save_webp_to_buffer(true, QUALITY))
	out.close()
	return "SHRINK %s %dx%d -> %dx%d" % [rel, w, h, max_width, new_h]
