class_name DiscArt
extends RefCounted
## Filled circles from one small picture. The engine draws a filled circle as a polygon of its own,
## with its own GPU buffers made and thrown away again on every draw and a draw call to itself; a
## knock-out or a blast put up dozens a frame, which a phone felt. A tinted quad looks the same (its
## edge is a little smoother) and goes out with its neighbours. Drawing only.

const SIZES := [256, 128, 64, 32, 16] # px across; the smallest that covers the circle is used, so none shrinks past half
const EDGE := 1.5 # clear pixels round each disc in its cell

static var _texture: ImageTexture


## A filled circle about `at`, under whatever transform `canvas` is drawing with.
static func fill(canvas: CanvasItem, at: Vector2, radius: float, colour: Color) -> void:
	if radius <= 0.0:
		return
	if _texture == null:
		_make()
	var k := pick(radius)
	var n: int = SIZES[k]
	var half := radius * (n * 0.5) / (n * 0.5 - EDGE)
	RenderingServer.canvas_item_add_texture_rect_region(canvas.get_canvas_item(), Rect2(at.x - half, at.y - half, half * 2.0, half * 2.0),
		_texture.get_rid(), cell(k), colour)


## Which of SIZES a circle of this radius uses.
static func pick(radius: float) -> int:
	var k := SIZES.size() - 1
	while k > 0 and SIZES[k] - 2.0 * EDGE < radius * 2.0:
		k -= 1
	return k


## Where size k is in the picture: one column, the largest at the top.
static func cell(k: int) -> Rect2:
	var y := 0
	for j in k:
		y += SIZES[j]
	return Rect2(0, y, SIZES[k], SIZES[k])


static func _make() -> void:
	var tall := 0
	for n: int in SIZES:
		tall += n
	var data := PackedByteArray()
	data.resize(SIZES[0] * tall * 2)
	var top := 0
	for n: int in SIZES:
		for y in n:
			for x in SIZES[0]:
				var i: int = ((top + y) * SIZES[0] + x) * 2
				data[i] = 255 # white, clear outside, so no dark fringe
				if x < n:
					var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length()
					data[i + 1] = int(clampf(n * 0.5 - EDGE + 0.5 - d, 0.0, 1.0) * 255.0)
		top += n
	_texture = ImageTexture.create_from_image(Image.create_from_data(SIZES[0], tall, false, Image.FORMAT_LA8, data))
