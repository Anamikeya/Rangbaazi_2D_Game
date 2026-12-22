class_name StageMesh
extends RefCounted
## Flat shapes and textured quads gathered into triangle arrays, so that a level's platforms and
## posts (over a thousand separate draw commands, sent to the GPU again every frame although they
## stand still) are one command per texture. Drawing only (ArenaView._draw_stage).
##
## Usage: add shapes, then flush(canvas, texture): what was added since the last flush is drawn, in
## the order it was added. The shapes match CanvasItem's own draw_rect, draw_line (antialiased) and
## draw_circle to within a hair of their soft edges.

const DISC_SIDES := 64 # as draw_circle
const LINE_FEATHER := 1.25 # the engine's antialiased line fades out over this many pixels...
const LINE_INSET := 0.3125 # ...and its solid part is set in by this (measured)

var _points := PackedVector2Array()
var _colours := PackedColorArray()
var _uvs := PackedVector2Array()
var _index := PackedInt32Array()


func is_empty() -> bool:
	return _index.is_empty()


## Triangles waiting for a flush.
func triangles() -> int:
	return _index.size() / 3


func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	var n := _points.size()
	_points.append(a)
	_points.append(b)
	_points.append(c)
	_points.append(d)
	_colours.append(ca)
	_colours.append(cb)
	_colours.append(cc)
	_colours.append(cd)
	_index.append(n)
	_index.append(n + 1)
	_index.append(n + 2)
	_index.append(n)
	_index.append(n + 2)
	_index.append(n + 3)


func rect(r: Rect2, c: Color) -> void:
	quad(r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), c, c, c, c)


## A picture over r, its left `part` (0 to 1) of it. Between two flushes add only pictures, or only
## plain shapes.
func picture(r: Rect2, part := 1.0) -> void:
	rect(r, Color.WHITE)
	_uvs.append(Vector2(0.0, 0.0))
	_uvs.append(Vector2(part, 0.0))
	_uvs.append(Vector2(part, 1.0))
	_uvs.append(Vector2(0.0, 1.0))


## An antialiased line: the body, and a border fading out all round it.
func line(from: Vector2, to: Vector2, c: Color, width: float) -> void:
	var along := (from - to).normalized()
	var across := Vector2(along.y, -along.x)
	var t := across * (width * 0.5 - LINE_INSET)
	var o := Color(c, 0.0)
	var b := across * LINE_FEATHER
	var b2 := along * LINE_FEATHER
	var bl := from + t
	var br := from - t
	var el := to + t
	var er := to - t
	quad(bl, br, er, el, c, c, c, c)
	quad(bl, bl + b, el + b, el, c, o, o, c)
	quad(br, br - b, er - b, er, c, o, o, c)
	quad(bl, bl + b2, br + b2, br, c, o, o, c)
	quad(el, el - b2, er - b2, er, c, o, o, c)
	quad(bl, bl + b, bl + b + b2, bl + b2, c, o, o, o)
	quad(br, br - b, br - b + b2, br + b2, c, o, o, o)
	quad(el, el + b, el + b - b2, el - b2, c, o, o, o)
	quad(er, er - b, er - b - b2, er - b2, c, o, o, o)


## A filled ellipse about `at`.
func disc(at: Vector2, rx: float, ry: float, c: Color) -> void:
	var n := _points.size()
	for k in DISC_SIDES:
		var a := TAU * k / DISC_SIDES
		_points.append(at + Vector2(cos(a) * rx, sin(a) * ry))
		_colours.append(c)
	for k in range(1, DISC_SIDES - 1):
		_index.append(n)
		_index.append(n + k)
		_index.append(n + k + 1)


## Draws what was added since the last flush on `canvas`, and forgets it.
func flush(canvas: CanvasItem, texture: Texture2D = null) -> void:
	if _index.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _index, _points, _colours, _uvs,
		PackedInt32Array(), PackedFloat32Array(), texture.get_rid() if texture != null else RID())
	_points = PackedVector2Array()
	_colours = PackedColorArray()
	_uvs = PackedVector2Array()
	_index = PackedInt32Array()
