class_name ImpactFx
extends RefCounted
## The burst drawn where a hit lands, one look per kind of hit (HitReact.TYPES): a cracked floor and
## dust for a hammer, a crescent for a blade, puffs for a blast. Cartoon shapes in the fighters'
## style: a dark outline, flat colour, a white core. They start at full size and break up, and
## change shape every other frame (drawn "on twos"), so they read as drawings and not as a picture
## fading out. Drawing only; every shape is worked out from the hit's own seed and age.

const INK := Color("1d1526")
const FIRE := Color("ffb020")
const EMBER := Color("ff6a1f")
const SMOKE := Color("5a5364")
const BOLT := Color("7de8ff")
const FROST := Color("bfeeff")
const TRAP := Color("c79bff")
const CHALK := Color("efe6d6")

## Frames each kind lasts.
const LIVES := {"pop": 7, "slash": 14, "pierce": 14, "crush": 24, "blast": 20, "burn": 22, "freeze": 20, "splat": 22, "shock": 16, "snare": 16}
const LIFE := 18

static var _fan_index: Array = [] # corners -> the triangles of a fan of that many


static func life(type: String) -> int:
	return int(LIVES.get(type, LIFE))


## Draws one burst. `at` is the point of contact and `m` the burst's size, in pixels; `dir` the way
## the blow went (1 right, -1 left); `age` in frames; `floor_y` the floor under it on screen (INF for
## none near); `c` the attacker's colour, `splash` the colour of whatever was thrown or sprayed.
## Drawn twice a frame: behind the fighters (`front` false: stars, fire, cracks, so the body being
## crushed is never hidden) and in front of them (the cut, the lines, the dust).
static func draw(canvas: CanvasItem, front: bool, type: String, at: Vector2, m: float, dir: float, age: int, seed: int, floor_y: float, c: Color, splash: Color) -> void:
	var t := float(age) / life(type)
	if m < 2.0 or t >= 1.0:
		return
	var step := age / 2 # on twos
	var roll := seed + step * 17
	if front:
		_draw_front(canvas, type, at, m, dir, age, t, seed, roll, floor_y, c, splash)
		return
	match type:
		"crush": _crush(canvas, at, m, age, t, seed, roll, floor_y, c)
		"uppercut": _uppercut(canvas, at, m, age, t, seed, roll, c)
		"pop": _pop(canvas, at, m, age, roll, c)
		"slash", "pierce", "shock", "burn", "freeze", "snare": pass # all in front
		"blast": _blast(canvas, at, m, age, t, seed)
		"splat": _splat(canvas, at, m, age, t, seed, splash)
		_: _slam(canvas, at, m, age, t, seed, roll, c)


static func _draw_front(canvas: CanvasItem, type: String, at: Vector2, m: float, dir: float, age: int, t: float, seed: int, roll: int, floor_y: float, c: Color, splash: Color) -> void:
	match type:
		"crush": _crush_dust(canvas, at if floor_y == INF else Vector2(at.x, floor_y), m, t, seed, floor_y != INF)
		"slam": _lines(canvas, at, m, t, seed, dir)
		"uppercut": _uppercut_lines(canvas, at, m, dir, t, seed)
		"slash": _slash(canvas, at, m, dir, t, seed, c)
		"pierce": _pierce(canvas, at, m, dir, age, t, seed, c)
		"shock": _shock(canvas, at, m, age, t, roll)
		"burn": _burn(canvas, at, m, age, t, seed)
		"freeze": _freeze(canvas, at, m, age, t, seed)
		"splat": _splat_drops(canvas, at, m, dir, t, seed, splash)
		"snare": _snare(canvas, at, m, t)


# ---- The kinds ----

## A bat's: a big spiky star that bursts into flying spikes, and speed lines the way it sends them.
static func _slam(canvas: CanvasItem, at: Vector2, m: float, age: int, t: float, seed: int, roll: int, c: Color) -> void:
	if age < 6:
		var big := m * (1.15 - 0.07 * age)
		star(canvas, at, big, big * 0.5, 9, roll, c.lerp(Color.WHITE, 0.25), m * 0.1)
		star(canvas, at, big * 0.6, big * 0.3, 7, roll + 5, Color.WHITE, 0.0)
	else:
		_spikes(canvas, at, m * (0.6 + 0.9 * t), m * 0.5 * (1.0 - t), 9, seed, c.lerp(Color.WHITE, 0.25))


static func _lines(canvas: CanvasItem, at: Vector2, m: float, t: float, seed: int, dir: float) -> void:
	var left := _line_left(t)
	for k in 5:
		var y := (k - 2) * 0.3 * m
		var from := m * (0.6 + 1.7 * _out(t) + 0.3 * _rand(seed, k))
		_dash(canvas, at + Vector2(dir * from, y), at + Vector2(dir * (from + m * (1.1 - 0.2 * absf(k - 2)) * left), y * 1.15), m * 0.075 * left, Color.WHITE)


## Speed lines are gone two thirds of the way through a burst.
static func _line_left(t: float) -> float:
	return 1.0 - clampf(t * 1.6, 0.0, 1.0)


## A hammer's: a squat star, then the floor: cracks, and dust rolling out both ways along it.
static func _crush(canvas: CanvasItem, at: Vector2, m: float, age: int, t: float, seed: int, roll: int, floor_y: float, c: Color) -> void:
	var low := at
	if floor_y != INF:
		low.y = floor_y
		# Cracks in the floor, a star of them seen flat.
		var left := 1.0 - clampf((t - 0.6) / 0.4, 0.0, 1.0)
		for k in 7:
			var a := PI * (k + 0.5 + 0.5 * (_rand(seed, k) - 0.5)) / 7.0
			var reach := m * (0.8 + 0.7 * _rand(seed + 3, k)) * minf(1.0, 0.6 + age * 0.2)
			var bend := low + Vector2(cos(a) * reach * 0.55, sin(a) * reach * 0.13 + m * 0.02)
			var tip := low + Vector2(cos(a + 0.12) * reach * 1.25, sin(a) * reach * 0.3 + m * 0.03)
			canvas.draw_line(low, bend, Color(INK, 0.85 * left), maxf(2.0, m * 0.075 * left))
			canvas.draw_line(bend, tip, Color(INK, 0.85 * left), maxf(1.5, m * 0.04 * left))
	if age < 6:
		var big := m * (1.2 - 0.06 * age)
		star(canvas, low + Vector2(0.0, -m * 0.15), big, big * 0.5, 11, roll, c.lerp(Color.WHITE, 0.25), m * 0.1, Vector2(1.45, 0.62))
		star(canvas, low + Vector2(0.0, -m * 0.15), big * 0.6, big * 0.3, 9, roll + 5, Color.WHITE, 0.0, Vector2(1.45, 0.62))


## Its dust, rolling out both ways along the floor and shrinking as it goes, and lines thrown up.
static func _crush_dust(canvas: CanvasItem, low: Vector2, m: float, t: float, seed: int, dusty: bool) -> void:
	if dusty:
		for side: float in [-1.0, 1.0]:
			var mids := PackedVector2Array()
			var sizes := PackedFloat32Array()
			for k in 5:
				var r := m * (0.3 - 0.045 * k) * (0.8 + 0.4 * _rand(seed + 7, k)) * (1.0 - pow(t, 3.0))
				var far := m * (1.4 + 0.75 * _out(t) - 0.2 * k)
				mids.append(low + Vector2(far * side, -r * 0.8 - m * 0.22 * t * _rand(seed + 9, k)))
				sizes.append(r)
			_cloud(canvas, mids, sizes, CHALK, m * 0.045 * (1.0 - t * t), 0.5)
	var left := _line_left(t)
	for k in 6:
		var a := -PI / 2.0 + (k - 2.5) * 0.5
		var v := Vector2(cos(a), sin(a))
		var from := m * (0.9 + 1.3 * _out(t) + 0.3 * _rand(seed, k))
		_dash(canvas, low + v * from, low + v * (from + m * 0.55 * left), m * 0.075 * left, Color.WHITE)


## An uppercut's: a star pulled upwards, over the sweep of the fist that made it.
static func _uppercut(canvas: CanvasItem, at: Vector2, m: float, age: int, t: float, seed: int, roll: int, c: Color) -> void:
	if age < 6:
		var big := m * (1.1 - 0.07 * age)
		star(canvas, at, big, big * 0.48, 9, roll, c.lerp(Color.WHITE, 0.25), m * 0.1, Vector2(0.8, 1.4))
		star(canvas, at, big * 0.58, big * 0.3, 7, roll + 5, Color.WHITE, 0.0, Vector2(0.8, 1.4))
	else:
		_spikes(canvas, at + Vector2(0.0, -m * 0.4), m * (0.6 + 0.9 * t), m * 0.45 * (1.0 - t), 8, seed, c.lerp(Color.WHITE, 0.25))


static func _uppercut_lines(canvas: CanvasItem, at: Vector2, m: float, dir: float, t: float, seed: int) -> void:
	crescent(canvas, at + Vector2(-dir * m * 0.5, m * 0.2), m * 1.15, PI * 0.5, -PI * 0.5, m * 0.22 * (1.0 - t) * (1.0 - t), dir, Color.WHITE, m * 0.05 * (1.0 - t))
	var left := _line_left(t)
	for k in 5:
		var x := (k - 2) * 0.28 * m
		var from := m * (0.8 + 1.7 * _out(t) + 0.3 * _rand(seed, k))
		_dash(canvas, at + Vector2(x, -from), at + Vector2(x * 1.15, -from - m * 0.8 * left), m * 0.075 * left, Color.WHITE)


## A bullet's: a small four-point spark, gone in a few frames.
static func _pop(canvas: CanvasItem, at: Vector2, m: float, age: int, roll: int, c: Color) -> void:
	var left := 1.0 - age / 7.0
	star(canvas, at, m * 0.8 * left, m * 0.2 * left, 4, roll, Color.WHITE.lerp(c, 0.25), m * 0.07)


## A blade's: one long tapered cut that thins to nothing, and slivers off its far end.
static func _slash(canvas: CanvasItem, at: Vector2, m: float, dir: float, t: float, seed: int, c: Color) -> void:
	var open := _out(minf(1.0, 0.55 + t * 1.6))
	var fat := m * 0.42 * (1.0 - t) * (1.0 - t)
	var mid := at + Vector2(-dir * m * 0.75, m * 0.1)
	crescent(canvas, mid, m * 1.45, -1.5, lerpf(-1.5, 1.15, open), fat, dir, c.lerp(Color.WHITE, 0.35), m * 0.07 * (1.0 - t))
	crescent(canvas, mid, m * 1.45, -1.3, lerpf(-1.3, 0.95, open), fat * 0.5, dir, Color.WHITE, 0.0)
	for k in 5:
		var a := 0.5 + (_rand(seed, k) - 0.3) * 1.1
		var v := Vector2(cos(a) * dir, sin(a))
		var from := m * (0.7 + 1.3 * _out(t) * (0.6 + 0.6 * _rand(seed + 5, k)))
		_dash(canvas, at + v * from, at + v * (from + m * 0.45 * (1.0 - t)), m * 0.09 * (1.0 - t), Color.WHITE)


## A point's: a bright needle right through, and a ring standing across it where it went in.
static func _pierce(canvas: CanvasItem, at: Vector2, m: float, dir: float, age: int, t: float, seed: int, c: Color) -> void:
	var long := m * (1.9 - 0.3 * t) * (1.0 - t * t)
	var fat := m * 0.24 * (1.0 - t)
	var shift := Vector2(dir * m * 0.9 * _out(t), 0.0)
	var needle := PackedVector2Array([Vector2(-long * 0.8, 0.0), Vector2(0.0, -fat), Vector2(long * 1.2, 0.0), Vector2(0.0, fat)])
	_shape(canvas, needle, at + shift, dir, c.lerp(Color.WHITE, 0.3), m * 0.07)
	for k in needle.size():
		needle[k] = needle[k] * 0.62
	_shape(canvas, needle, at + shift, dir, Color.WHITE, 0.0)
	var ring := m * (0.35 + 0.75 * _out(t))
	if t < 0.6:
		canvas.draw_set_transform(at, 0.0, Vector2(0.36, 1.0))
		canvas.draw_circle(Vector2.ZERO, ring, INK, false, m * 0.2 * (1.0 - t), true)
		canvas.draw_circle(Vector2.ZERO, ring, Color.WHITE, false, m * 0.1 * (1.0 - t), true)
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	if age < 10:
		for k in 4:
			var a := PI + (k - 1.5) * 0.45
			var v := Vector2(cos(a) * dir, sin(a))
			var from := m * (0.5 + 0.9 * _out(t) + 0.2 * _rand(seed, k))
			_dash(canvas, at + v * from, at + v * (from + m * 0.35 * (1.0 - t)), m * 0.08 * (1.0 - t), Color.WHITE)


## A blast's: a flash, then round puffs of fire that darken to smoke as they spread.
static func _blast(canvas: CanvasItem, at: Vector2, m: float, age: int, t: float, seed: int) -> void:
	var cool := clampf((t - 0.2) / 0.4, 0.0, 1.0)
	for ring in 2:
		var mids := PackedVector2Array()
		var sizes := PackedFloat32Array()
		var count := 9 - ring * 2
		for k in count:
			var a := TAU * (k + 0.5 * ring + 0.4 * _rand(seed + ring, k)) / count
			var far := m * (0.75 - 0.3 * ring + (0.4 - 0.1 * ring) * _out(t)) * (1.0 - 0.35 * t * t)
			mids.append(at + Vector2(cos(a) * far, sin(a) * far * 0.9 - m * 0.4 * t * t))
			sizes.append(m * (0.42 - 0.04 * ring) * (0.75 + 0.5 * _rand(seed + 4, k)) * (1.0 - pow(t, 4.0)))
		_cloud(canvas, mids, sizes, (EMBER if ring == 0 else FIRE).lerp(SMOKE if ring == 0 else SMOKE.lightened(0.15), cool), m * 0.06 * (1.0 - t * t), 0.3 - 0.2 * cool)
	if age < 6:
		star(canvas, at, m * (1.3 - 0.1 * age), m * 0.6, 10, seed + age / 2, Color("fff0b8"), m * 0.08)
		DiscArt.fill(canvas, at, m * (0.5 - 0.07 * age), Color.WHITE)


## Electricity's: jagged bolts all round, in a new place every other frame.
static func _shock(canvas: CanvasItem, at: Vector2, m: float, age: int, t: float, roll: int) -> void:
	for k in (6 if t < 0.3 else (4 if t < 0.5 else (2 if t < 0.75 else 0))):
		var a := TAU * (k * 5 + 0.6 * _rand(roll, k)) / 6.0
		var pts := PackedVector2Array()
		for j in 5:
			var far := m * (0.45 + 0.24 * j) * (1.0 - 0.3 * t)
			var off := (0.2 if j % 2 == 0 else -0.2) * (0.5 + _rand(roll + j, k))
			pts.append(at + Vector2(cos(a + off), sin(a + off)) * far)
		var w := maxf(2.0, m * 0.09 * (1.0 - t))
		canvas.draw_polyline(pts, INK, w * 2.2)
		canvas.draw_polyline(pts, BOLT if k % 2 == 0 else Color.WHITE, w)
	if age < 6:
		star(canvas, at, m * 0.75, m * 0.3, 8, roll, BOLT.lightened(0.4), m * 0.07)


## Fire's: tongues of flame licking up, going out one by one.
static func _burn(canvas: CanvasItem, at: Vector2, m: float, age: int, t: float, seed: int) -> void:
	for k in 7:
		var left := 1.0 - clampf(t * (1.0 + 0.5 * _rand(seed, k)), 0.0, 1.0)
		if left <= 0.05:
			continue
		var x := (k - 3) * 0.27 * m
		var high := m * (0.9 + 0.5 * _rand(seed + age / 2, k)) * left
		var wide := m * 0.21 * left
		var sway := m * 0.14 * (_rand(seed + 3 + age / 2, k) - 0.5)
		var base := at + Vector2(x, m * 0.55 - m * 0.7 * t - absf(k - 3.0) * m * 0.06)
		_flame(canvas, base, wide, high, sway, EMBER, m * 0.06)
		_flame(canvas, base, wide * 0.55, high * 0.6, sway * 0.6, Color("ffe27a"), 0.0)


## Cold's: shards of ice that close in, then shatter outwards.
static func _freeze(canvas: CanvasItem, at: Vector2, m: float, age: int, t: float, seed: int) -> void:
	var far := m * (1.25 - 0.12 * age) if age < 5 else m * (0.65 + 1.0 * _out((t - 0.2) / 0.8))
	for k in 9:
		var a := TAU * (k + 0.5 * _rand(seed, k)) / 9.0
		var v := Vector2(cos(a), sin(a))
		var long := m * (0.42 + 0.22 * _rand(seed + 2, k)) * (1.0 - t)
		var fat := long * 0.32
		var side := Vector2(-v.y, v.x)
		var mid := at + v * far
		var shard := PackedVector2Array([v * long, side * fat, -v * long * 0.7, -side * fat])
		_shape(canvas, shard, mid, 1.0, FROST if k % 2 == 0 else Color.WHITE, m * 0.05)


## Paint's, goo's or water's: a blob that flattens out and drips, and round drops flying off it.
static func _splat(canvas: CanvasItem, at: Vector2, m: float, age: int, t: float, seed: int, c: Color) -> void:
	var left := 1.0 - clampf((t - 0.45) / 0.55, 0.0, 1.0)
	var pts := PackedVector2Array()
	for k in 16:
		var a := TAU * k / 16.0
		var r := m * (0.95 if k % 2 == 0 else 0.58) * (0.75 + 0.45 * _rand(seed, k)) * (0.8 + 0.2 * minf(1.0, age / 3.0)) * left
		var sag := m * 0.5 * t * maxf(0.0, sin(a)) * _rand(seed + 1, k)
		pts.append(Vector2(cos(a) * r, sin(a) * r + sag))
	_shape(canvas, pts, at, 1.0, c, m * 0.07 * left)
	if left > 0.1:
		DiscArt.fill(canvas, at + Vector2(-m * 0.2, -m * 0.25) * left, m * 0.13 * left, c.lerp(Color.WHITE, 0.7))


static func _splat_drops(canvas: CanvasItem, at: Vector2, m: float, dir: float, t: float, seed: int, c: Color) -> void:
	for k in 7:
		var a := (_rand(seed + 5, k) - 0.5) * 2.4
		var far := m * (0.8 + 1.4 * _out(t) * (0.5 + 0.6 * _rand(seed + 6, k)))
		var drop := at + Vector2(cos(a) * dir * far, sin(a) * far + m * 1.3 * t * t)
		_puff(canvas, drop, m * 0.16 * (1.0 - t) * (0.6 + 0.7 * _rand(seed + 8, k)), c, m * 0.045)


## A trap's or a pull's: rings closing in on them.
static func _snare(canvas: CanvasItem, at: Vector2, m: float, t: float) -> void:
	for k in 3:
		var u := clampf(t * 1.5 - k * 0.2, 0.0, 1.0)
		if u >= 1.0:
			continue
		var r := m * lerpf(1.6, 0.35, _out(u))
		var w := m * 0.12 * (1.0 - u * 0.6)
		canvas.draw_circle(at, r, Color(INK, 1.0 - u), false, w * 2.0, true)
		canvas.draw_circle(at, r, Color(TRAP if k % 2 == 0 else Color.WHITE, 1.0 - u), false, w, true)


# ---- The shapes ----

## A spiky star, its points a little uneven. `ink` is the width of its outline (0 for none).
static func star(canvas: CanvasItem, at: Vector2, outer: float, inner: float, points: int, seed: int, c: Color, ink: float, squash := Vector2.ONE) -> void:
	if outer < 1.5:
		return
	var pts := PackedVector2Array()
	var turn := _rand(seed, 99) * TAU
	for k in points * 2:
		var a := turn + PI * k / points
		var r := outer * (0.72 + 0.4 * _rand(seed, k)) if k % 2 == 0 else inner
		pts.append(Vector2(cos(a) * r * squash.x, sin(a) * r * squash.y))
	_shape(canvas, pts, at, 1.0, c, ink)


## A crescent about `mid`, from angle `from` to `to`, `fat` at its middle and pointed at both ends,
## mirrored for dir -1.
static func crescent(canvas: CanvasItem, mid: Vector2, radius: float, from: float, to: float, fat: float, dir: float, c: Color, ink: float) -> void:
	if fat < maxf(1.5, radius * 0.02) or absf(to - from) < 0.05:
		return
	const STEPS := 14
	for coat in (2 if ink > 0.0 else 1):
		var grow := ink if ink > 0.0 and coat == 0 else 0.0
		var pts := PackedVector2Array()
		var index := PackedInt32Array()
		var extra := grow / radius * signf(to - from)
		for j in STEPS + 1:
			var u := float(j) / STEPS
			var a := lerpf(from - extra, to + extra, u)
			var half := fat * sin(PI * u) * 0.5 + grow
			var v := Vector2(cos(a) * dir, sin(a))
			pts.append(mid + v * (radius - half))
			pts.append(mid + v * (radius + half))
			if j < STEPS:
				var q := j * 2
				index.append_array(PackedInt32Array([q, q + 1, q + 3, q, q + 3, q + 2]))
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), index, pts, PackedColorArray([INK if grow > 0.0 else c]))


## Spikes flying out from the middle: what is left of a star once it has burst.
static func _spikes(canvas: CanvasItem, at: Vector2, far: float, long: float, count: int, seed: int, c: Color) -> void:
	if long < 1.5:
		return
	for k in count:
		var a := TAU * (k + 0.5 * _rand(seed, k)) / count
		var v := Vector2(cos(a), sin(a))
		var side := Vector2(-v.y, v.x) * long * 0.28
		var reach := long * (0.7 + 0.6 * _rand(seed + 2, k))
		_shape(canvas, PackedVector2Array([v * reach, side, -v * reach * 0.3, -side]), at + v * far, 1.0, c, long * 0.13)


static func _puff(canvas: CanvasItem, at: Vector2, r: float, c: Color, ink: float) -> void:
	if r < 1.0:
		return
	DiscArt.fill(canvas, at, r + ink, INK)
	DiscArt.fill(canvas, at, r, c)
	DiscArt.fill(canvas, at + Vector2(-0.28, -0.32) * r, r * 0.42, c.lightened(0.35))


## Puffs run together into one cloud: the outlines first, so none shows between them.
static func _cloud(canvas: CanvasItem, mids: PackedVector2Array, sizes: PackedFloat32Array, c: Color, ink: float, shine := 0.3) -> void:
	for k in mids.size():
		if sizes[k] >= 1.0:
			DiscArt.fill(canvas, mids[k], sizes[k] + ink, INK)
	for k in mids.size():
		if sizes[k] >= 1.0:
			DiscArt.fill(canvas, mids[k], sizes[k], c)
	for k in mids.size():
		if sizes[k] >= 1.0:
			DiscArt.fill(canvas, mids[k] + Vector2(-0.22, -0.3) * sizes[k], sizes[k] * 0.45, c.lightened(shine))


static func _flame(canvas: CanvasItem, base: Vector2, wide: float, high: float, sway: float, c: Color, ink: float) -> void:
	var mid := Vector2(0.0, -high * 0.35)
	_shape(canvas, PackedVector2Array([
		Vector2(sway, -high) - mid, Vector2(wide * 0.55, -high * 0.5) - mid, Vector2(wide, -high * 0.16) - mid,
		Vector2(wide * 0.5, high * 0.08) - mid, Vector2(-wide * 0.5, high * 0.08) - mid,
		Vector2(-wide, -high * 0.16) - mid, Vector2(-wide * 0.55, -high * 0.5) - mid]), base + mid, 1.0, c, ink)


## A line with a dark edge.
static func _dash(canvas: CanvasItem, from: Vector2, to: Vector2, w: float, c: Color) -> void:
	if w < 0.8:
		return
	var v := (to - from).normalized() * w * 0.5
	canvas.draw_line(from - v, to + v, INK, w * 2.0)
	canvas.draw_line(from, to, c, w)


## A filled shape about its middle (every corner visible from there), with a dark outline drawn as a
## bigger copy behind it. A fan of triangles: the engine's own polygon call has to work out its
## triangles and refuses a shape that has shrunk to nothing.
static func _shape(canvas: CanvasItem, pts: PackedVector2Array, at: Vector2, dir: float, c: Color, ink: float) -> void:
	var n := pts.size()
	while _fan_index.size() <= n:
		var tri := PackedInt32Array()
		var corners := _fan_index.size()
		for k in corners:
			tri.append_array(PackedInt32Array([0, k + 1, (k + 1) % corners + 1]))
		_fan_index.append(tri)
	for coat in (2 if ink > 0.0 else 1):
		var dark := ink > 0.0 and coat == 0
		var out := PackedVector2Array([at])
		for p in pts:
			var q := p + p.normalized() * ink if dark else p
			out.append(at + Vector2(q.x * dir, q.y))
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _fan_index[n], out, PackedColorArray([INK if dark else c]))


static func _out(t: float) -> float:
	var left := 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - left * left * left


static func _rand(seed: int, k: int) -> float:
	var h := (seed * 73856093) ^ ((k + 1) * 19349663)
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float((h >> 8) & 0xffff) / 65536.0
