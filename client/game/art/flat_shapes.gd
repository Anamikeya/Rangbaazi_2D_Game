class_name FlatShapes
extends RefCounted
## Rings, arrows and other fixed shapes that are made once and drawn many times. The engine's
## draw_circle (unfilled), draw_polyline and draw_colored_polygon make GPU buffers of their own on
## every draw and throw them away again: the touch controls did that about 27 times a redraw, on
## every frame a button or Dodge's cooldown moved. A ring here is a picture; an arrow or a half-moon
## a mesh that stays on the GPU. Both have the soft one-pixel edge the engine gives antialiased
## lines. Drawing only.
##
## For shapes whose size stays the same (or a few of them): each new size is made and kept, up to
## LIMIT of each. For a ring that grows, give the size it grows from as `made_at`.

const SOFT := 1.25 # px an edge fades over, as the engine's antialiased lines
const IN := 0.5 * SOFT # how much of the fade lies inside the line's width
const LIMIT := 64
const WEDGE_STEP := TAU / 28.0

static var _rings: Dictionary = {}   # Vector2(radius, width) -> GradientTexture2D
static var _meshes: Dictionary = {}  # key -> ArrayMesh


## An unfilled circle about `at`, `width` px wide centred on `radius`. The picture is made for
## `made_at` (0: this radius) and scaled, its line with it.
static func ring(canvas: CanvasItem, at: Vector2, radius: float, width: float, colour: Color, made_at := 0.0) -> void:
	if radius <= 0.0 or colour.a <= 0.0:
		return
	var key := Vector2(made_at if made_at > 0.0 else radius, width)
	var tex: GradientTexture2D = _rings.get(key)
	if tex == null:
		if _rings.size() >= LIMIT:
			_rings.clear()
		tex = _make_ring(key.x, width)
		_rings[key] = tex
	var half := tex.width * 0.5 * radius / key.x
	canvas.draw_texture_rect(tex, Rect2(at.x - half, at.y - half, half * 2.0, half * 2.0), false, colour)


static func _make_ring(radius: float, width: float) -> GradientTexture2D:
	var half := ceilf(radius + width * 0.5 + SOFT + 1.0) # the picture's, px
	var g := Gradient.new()
	var line := maxf(0.25, width * 0.5 - IN) # the solid part, either side of the radius
	var inner := maxf(0.0, radius - line)
	g.offsets = PackedFloat32Array([maxf(0.0, inner - SOFT) / half, inner / half, (radius + line) / half, (radius + line + SOFT) / half])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.width = int(half) * 2
	tex.height = int(half) * 2
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.gradient = g
	return tex


## A filled shape: `points` go round it (convex, about the first point's fan). `key` names the shape:
## the same key must always come with the same points.
static func fill(canvas: CanvasItem, key: Variant, points: Callable, at: Transform2D, colour: Color) -> void:
	var k := [key, 0.0]
	var mesh: ArrayMesh = _meshes.get(k)
	if mesh == null:
		mesh = _keep(k, fill_mesh(points.call()))
	canvas.draw_mesh(mesh, null, at, colour)


## The same shape's outline, `width` px wide (at the scale it was made).
static func outline(canvas: CanvasItem, key: Variant, points: Callable, width: float, at: Transform2D, colour: Color) -> void:
	var k := [key, width]
	var mesh: ArrayMesh = _meshes.get(k)
	if mesh == null:
		mesh = _keep(k, outline_mesh(points.call(), width))
	canvas.draw_mesh(mesh, null, at, colour)


static func _keep(key: Array, mesh: ArrayMesh) -> ArrayMesh:
	if _meshes.size() >= LIMIT * 2:
		_meshes.clear()
	_meshes[key] = mesh
	return mesh


static func fill_mesh(points: PackedVector2Array) -> ArrayMesh:
	var colours := PackedColorArray()
	colours.resize(points.size())
	colours.fill(Color.WHITE)
	var index := PackedInt32Array()
	for n in range(1, points.size() - 1):
		index.append_array([0, n, n + 1])
	return _mesh(points, colours, index)


## A closed line through `points`, mitred, fading over SOFT px on both sides.
static func outline_mesh(points: PackedVector2Array, width: float) -> ArrayMesh:
	var n := points.size()
	var at := PackedVector2Array()
	var colours := PackedColorArray()
	var clear := Color(1, 1, 1, 0)
	var line := maxf(0.25, width * 0.5 - IN)
	var steps := [-line - SOFT, -line, line, line + SOFT]
	for i in n:
		var a := (points[i] - points[(i + n - 1) % n]).normalized().orthogonal()
		var b := (points[(i + 1) % n] - points[i]).normalized().orthogonal()
		var mid := (a + b).normalized()
		var out := mid / maxf(0.3, mid.dot(a)) # to where the two edges' offsets meet
		for s in 4:
			at.append(points[i] + out * float(steps[s]))
			colours.append(clear if s == 0 or s == 3 else Color.WHITE)
	var index := PackedInt32Array()
	for i in n:
		var p := i * 4
		var q := ((i + 1) % n) * 4
		for s in 3:
			index.append_array([p + s, p + s + 1, q + s, q + s, p + s + 1, q + s + 1])
	return _mesh(at, colours, index)


static func _mesh(at: PackedVector2Array, colours: PackedColorArray, index: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A slice of a disc, clockwise from the top: `part` (0 to 1) of the whole. A few four-cornered
## primitives, which the renderer gathers into one draw with no buffers of their own.
static func wedge(canvas: CanvasItem, at: Vector2, radius: float, part: float, colour: Color) -> void:
	var end := TAU * clampf(part, 0.0, 1.0)
	var points := PackedVector2Array([at, at, at, at])
	var colours := PackedColorArray([colour, colour, colour, colour])
	var none := PackedVector2Array()
	var a := 0.0
	while a < end - 0.0001:
		for n in 3:
			points[n + 1] = at + Vector2.from_angle(minf(end, a + WEDGE_STEP * n) - PI / 2.0) * radius
		canvas.draw_primitive(points, colours, none)
		a += WEDGE_STEP * 2.0
