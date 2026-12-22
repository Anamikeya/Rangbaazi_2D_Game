class_name BoxArt
extends RefCounted
## Rounded boxes (name tags, HUD chips, badges) from one small picture. The engine builds a rounded
## StyleBoxFlat out of triangles again on every draw, which on a phone was a good part of the name
## tags' and the HUD's time. Here the shape of its fill and of its border is worked out once per
## (corner radius, border width, height), kept in one shared atlas, and drawn as a nine-patch tinted
## with the box's own colours: two cheap commands, all with the same texture.
##
## The shapes follow StyleBoxFlat's: an edge fades over one pixel, centred on it, and corners larger
## than half the height are cut to it. Only what the HUD uses is supported (supports()): the same
## radius at every corner, the same border on every side, whole-pixel heights; draw() returns false
## for anything else and the caller draws the StyleBoxFlat itself.

const ATLAS := Vector2i(512, 256)
const PAD := 2 # clear pixels round each shape: the outside half of its soft edge

static var _image: Image
static var _texture: ImageTexture
static var _pen := Vector2i.ZERO
static var _row := 0
static var _masks: Dictionary = {} # Vector4i(radius, border, height, kind as coverage()'s) -> Rect2, its place in the atlas
static var _boxes: Dictionary = {} # StyleBoxFlat -> {height -> [fill Rect2, ring Rect2, side margin]}


static func supports(box: StyleBoxFlat, height: float) -> bool:
	var r := box.corner_radius_top_left
	var w := box.border_width_left
	return height == roundf(height) and height >= 2.0 and height <= ATLAS.y - 2 * PAD and box.draw_center \
		and r == box.corner_radius_top_right and r == box.corner_radius_bottom_left and r == box.corner_radius_bottom_right \
		and w == box.border_width_top and w == box.border_width_right and w == box.border_width_bottom \
		and r > 0 and box.anti_aliasing and not box.border_blend and box.shadow_size == 0 and box.skew == Vector2.ZERO


## Draws `box` over r on `canvas`. False if it can't (nothing is drawn): use draw_style_box. The
## box's shape is read once, so a style given here must not change it later (its colours may).
static func draw(canvas: CanvasItem, box: StyleBoxFlat, r: Rect2) -> bool:
	var sizes: Variant = _boxes.get(box)
	var made: Variant = (sizes as Dictionary).get(r.size.y) if sizes != null else null
	if made == null:
		made = _make(box, r.size.y)
		if sizes == null:
			sizes = {}
			_boxes[box] = sizes
		sizes[r.size.y] = made
	var fill: Rect2 = made[0]
	if fill.size.x <= 0.0 or r.size.x < made[2] * 2.0:
		return false
	var side: float = made[2] + PAD
	var top := floorf((fill.size.y - 1.0) / 2.0)
	var lt := Vector2(side, top)
	var rb := Vector2(side, fill.size.y - 1.0 - top)
	var over := r.grow(PAD)
	var ci := canvas.get_canvas_item()
	var tex := _texture.get_rid()
	RenderingServer.canvas_item_add_nine_patch(ci, over, fill, tex, lt, rb, RenderingServer.NINE_PATCH_STRETCH, RenderingServer.NINE_PATCH_STRETCH, true, box.bg_color)
	var ring: Rect2 = made[1]
	if ring.size.x > 0.0:
		RenderingServer.canvas_item_add_nine_patch(ci, over, ring, tex, lt, rb, RenderingServer.NINE_PATCH_STRETCH, RenderingServer.NINE_PATCH_STRETCH, true, box.border_color)
	return true


static func _make(box: StyleBoxFlat, height: float) -> Array:
	var none := [Rect2(), Rect2(), 0.0]
	if not supports(box, height):
		return none
	var r := box.corner_radius_top_left
	var w := box.border_width_left
	var side := float(maxi(ceili(minf(r, height / 2.0)), w) + 1)
	var fill := _mask(r, w, int(height), 2 if w > 0 and box.border_color.a >= 1.0 else 0)
	var ring := _mask(r, w, int(height), 1) if w > 0 else Rect2()
	if fill.size.x <= 0.0 or (w > 0 and ring.size.x <= 0.0):
		return none # the atlas is full
	return [fill, ring, side]


static func _mask(r: int, w: int, h: int, kind: int) -> Rect2:
	var key := Vector4i(r, w, h, kind)
	if _masks.has(key):
		return _masks[key]
	if _image == null:
		_image = Image.create(ATLAS.x, ATLAS.y, false, Image.FORMAT_RGBA8)
		_image.fill(Color(1, 1, 1, 0))
		_texture = ImageTexture.create_from_image(_image)
	var side := maxi(ceili(minf(r, h / 2.0)), w) + 1
	var size := Vector2i(2 * (side + PAD) + 1, h + 2 * PAD)
	if _pen.x + size.x > ATLAS.x:
		_pen = Vector2i(0, _pen.y + _row)
		_row = 0
	var at := Rect2()
	if _pen.y + size.y <= ATLAS.y:
		_paint(_pen, size, r, w, h, kind)
		at = Rect2(_pen, size)
		_pen.x += size.x
		_row = maxi(_row, size.y)
		_texture.update(_image)
	_masks[key] = at
	return at


## The shape's coverage, white: the four quarters are mirror images.
static func _paint(to: Vector2i, size: Vector2i, r: int, w: int, h: int, kind: int) -> void:
	var half := Vector2((size.x - 2 * PAD) / 2.0, h / 2.0)
	for y in (size.y + 1) / 2:
		for x in (size.x + 1) / 2:
			var p := Vector2(half.x + PAD - (x + 0.5), half.y + PAD - (y + 0.5)) # from the middle, both ways positive
			var a := coverage(p, half, r, w, kind)
			if a <= 0.0:
				continue
			var c := Color(1, 1, 1, a)
			_image.set_pixel(to.x + x, to.y + y, c)
			_image.set_pixel(to.x + size.x - 1 - x, to.y + y, c)
			_image.set_pixel(to.x + x, to.y + size.y - 1 - y, c)
			_image.set_pixel(to.x + size.x - 1 - x, to.y + size.y - 1 - y, c)


## How much of the pixel at p (from the middle of a box `half` its size, in the quarter where both are
## positive) is fill (kind 0), border (1), or fill
## under a solid border (2: it reaches half a pixel further, or what is behind shows in the seam),
## for corners of radius r and a border of w.
static func coverage(p: Vector2, half: Vector2, r: float, w: float, kind: int) -> float:
	var round_by := minf(r, minf(half.x, half.y))
	var inner := clampf(0.5 - _outside(p, half - Vector2(w, w), maxf(0.0, round_by - w)), 0.0, 1.0)
	if kind == 0:
		return inner
	if kind == 2:
		return clampf(1.0 - _outside(p, half - Vector2(w, w), maxf(0.0, round_by - w)), 0.0, 1.0)
	return clampf(0.5 - _outside(p, half, round_by), 0.0, 1.0) * (1.0 - inner)


# How far p is outside a rounded box (negative inside it).
static func _outside(p: Vector2, half: Vector2, r: float) -> float:
	var q := p - half + Vector2(r, r)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r
