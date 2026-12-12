class_name Particles
extends RefCounted
## A small pool of specks for ArenaView's effects (dust, sparks, debris, confetti, smoke, embers):
## presentation only, never read by the sim and never using its random numbers. Everything lives in
## arrays made once at CAP long, so emitting, stepping and drawing allocate nothing. Positions and
## speeds are in metres (y up) and frames; the view passes its camera when it draws.
##
## The live specks are the first `count` slots. One that dies is replaced by the last live one
## (order is not kept). When the pool is full an ordinary speck is dropped, and an `important` one
## (a KO's confetti, a blast) takes the place of an old one; ordinary specks also stop at SOFT_CAP,
## so the important ones always find room without stealing.

const CAP := 400
const SOFT_CAP := 320

## How a speck is drawn: a square, a soft round puff, a line along its flight, a spinning chip.
enum { DOT, ROUND, STREAK, SHARD }

var count := 0
var x := PackedFloat32Array()
var y := PackedFloat32Array()
var vx := PackedFloat32Array()
var vy := PackedFloat32Array()
var age := PackedFloat32Array()
var life := PackedFloat32Array()
var size := PackedFloat32Array()    # metres across (a streak: its width)
var grow := PackedFloat32Array()    # metres a frame the size changes by
var gravity := PackedFloat32Array() # metres a frame, each frame, downwards
var drag := PackedFloat32Array()    # the speed kept each frame (1: all of it)
var colour := PackedColorArray()
var kind := PackedByteArray()

var _steal := 0
var _rng := 0x2545F491


func _init() -> void:
	for a: PackedFloat32Array in [x, y, vx, vy, age, life, size, grow, gravity, drag]:
		a.resize(CAP)
	colour.resize(CAP)
	kind.resize(CAP)


func clear() -> void:
	count = 0
	_steal = 0


## A steady stream of numbers in [0, 1), the pool's own (never the sim's).
func rand() -> float:
	_rng = (_rng * 1103515245 + 12345) & 0x7fffffff
	return float(_rng >> 8) / 8388608.0


func rand_range(from: float, to: float) -> float:
	return from + (to - from) * rand()


## One speck. Returns false when it was dropped (the pool is full and it isn't important).
func emit(px: float, py: float, pvx: float, pvy: float, plife: float, psize: float, pcolour: Color,
		pkind := DOT, pgravity := 0.0, pdrag := 1.0, pgrow := 0.0, important := false) -> bool:
	var k := count
	if important:
		if count >= CAP:
			k = _steal
			_steal = (_steal + 1) % CAP
		else:
			count += 1
	else:
		if count >= SOFT_CAP:
			return false
		count += 1
	x[k] = px
	y[k] = py
	vx[k] = pvx
	vy[k] = pvy
	age[k] = 0.0
	life[k] = maxf(1.0, plife)
	size[k] = psize
	grow[k] = pgrow
	gravity[k] = pgravity
	drag[k] = pdrag
	colour[k] = pcolour
	kind[k] = pkind
	return true


## n specks thrown from a point: speeds between speed_min and speed_max (metres a frame), directions
## within `spread` radians either side of `angle` (0 right, PI/2 up), lives and sizes varied a little.
func burst(px: float, py: float, n: int, speed_min: float, speed_max: float, angle: float, spread: float,
		plife: float, psize: float, pcolour: Color, pkind := DOT, pgravity := 0.0, pdrag := 1.0,
		pgrow := 0.0, important := false) -> void:
	for i in n:
		var a := angle + (rand() * 2.0 - 1.0) * spread
		var s := rand_range(speed_min, speed_max)
		if not emit(px, py, cos(a) * s, sin(a) * s, plife * rand_range(0.7, 1.15), psize * rand_range(0.7, 1.3),
				pcolour, pkind, pgravity, pdrag, pgrow, important):
			return


## One frame: every speck moves, slows, falls and ages; the dead make room.
func step() -> void:
	var k := 0
	while k < count:
		var a := age[k] + 1.0
		if a >= life[k]:
			count -= 1
			if k != count:
				x[k] = x[count]
				y[k] = y[count]
				vx[k] = vx[count]
				vy[k] = vy[count]
				age[k] = age[count]
				life[k] = life[count]
				size[k] = size[count]
				grow[k] = grow[count]
				gravity[k] = gravity[count]
				drag[k] = drag[count]
				colour[k] = colour[count]
				kind[k] = kind[count]
			continue
		age[k] = a
		var d := drag[k]
		var nvx := vx[k] * d
		var nvy := vy[k] * d - gravity[k]
		vx[k] = nvx
		vy[k] = nvy
		x[k] += nvx
		y[k] += nvy
		size[k] = maxf(0.0, size[k] + grow[k])
		k += 1
	if _steal >= count:
		_steal = 0


## Draws every speck: `origin` is the screen point of the world's origin, ppm pixels per metre. A
## speck fades out over the second half of its life. `soft`: a round soft-edged texture for the
## puffs (one quad each, and they batch); without it they are plain discs.
func draw(canvas: CanvasItem, origin: Vector2, ppm: float, soft: Texture2D = null) -> void:
	for k in count:
		var t := age[k] / life[k]
		var c := colour[k]
		c.a *= 1.0 - t * t
		var at := Vector2(origin.x + x[k] * ppm, origin.y - y[k] * ppm)
		var s := maxf(1.5, size[k] * ppm)
		match kind[k]:
			ROUND:
				if soft != null:
					canvas.draw_texture_rect(soft, Rect2(at.x - s, at.y - s, s * 2.0, s * 2.0), false, c)
				else:
					canvas.draw_circle(at, s * 0.5, c)
			STREAK:
				var v := Vector2(vx[k], -vy[k]) * ppm * 2.2
				if v.length_squared() < 9.0:
					v = Vector2(0.0, 3.0)
				canvas.draw_line(at - v, at, c, s)
			SHARD:
				canvas.draw_set_transform(at, age[k] * 0.35 + float(k), Vector2(1.0, 0.45 + 0.55 * absf(sin(age[k] * 0.3 + float(k)))))
				canvas.draw_rect(Rect2(-s * 0.5, -s * 0.5, s, s), c)
				canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
			_:
				canvas.draw_rect(Rect2(at.x - s * 0.5, at.y - s * 0.5, s, s), c)
