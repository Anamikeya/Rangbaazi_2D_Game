class_name Powers
## The special powers (Powers.cs; docs/design/special-powers-v1.md): which fighter has one, and the
## numbers of the first, the strongmen's grab, lift, carry and throw. The rules are in
## Simulation (_update_grab, _update_held, _grabs). Fix values are in Fx units.

## A fighter's power (MatchRules.powers).
const NONE := 0
const PRESS := 1  # Veer: throws flat and fast
const HAMMER := 2 # Dewashish: throws on a high arc
const COUNT := 3

## Fighter.grab_phase, while the action is GRAB.
const PHASE_NONE := 0
const PHASE_REACH := 1
const PHASE_LIFT := 2
const PHASE_CARRY := 3
const PHASE_THROW := 4

const REACH_FRAMES := 36       # the reach, a miss included
const GRAB_FROM := 10          # the grab box is out on frames 10 and 11
const GRAB_UNTIL := 12
const LIFT_FRAMES := 20
const THROW_FRAMES := 34
const RELEASE_FRAME := 12      # the held fighter leaves the hands on this frame of the throw
const COOLDOWN_FRAMES := 180   # 3 s, from the end of every grab, hit or miss
const CONNECT_HIT_STOP := 4
const GRIP_FRAMES := 90        # the grip lasts this plus the held fighter's Josh
const MASH_FRAMES := 12        # each fresh press in the carry takes this off it
const BREAK_STUN_FRAMES := 24  # the thrower's stun when the held fighter breaks free
const GRAB_IMMUNE_FRAMES := 90 # nobody grabs a fighter this soon after they left someone's hands
const CARRY_PERCENT := 60      # the carry's walk, in percent of the run speed

## The grab box, from the thrower's feet, x forward.
static var BOX_NEAR := Fx.ratio(1, 5)
static var BOX_FAR := Fx.ratio(13, 10)
static var BOX_BOTTOM := Fx.ratio(1, 5)
static var BOX_TOP := Fx.ratio(8, 5)
## Where the held fighter's feet are: ahead of the thrower's feet at the connect, then overhead.
static var HOLD_AHEAD := Fx.ratio(3, 2)
static var HOLD_UP := Fx.ratio(13, 5)
static var BREAK_HOP := Fx.ratio(3, 20)
## A held or released fighter is never placed closer than this to the blast zone's sides or top.
static var EDGE_ROOM := Fx.HALF

# Each throw's numbers, by power (index 0 is no power).
const THROW_DAMAGE: Array[int] = [0, 8, 12]
static var THROW_BASE: Array[int] = [0, Fx.ratio(7, 100), Fx.ratio(3, 25)]
static var THROW_GROWTH: Array[int] = [0, Fx.ratio(52, 10000), Fx.ratio(55, 10000)]
static var THROW_X: Array[int] = [0, Fx.ratio(9659, 10000), Fx.ratio(4226, 10000)] # 15 and 65 degrees
static var THROW_Y: Array[int] = [0, Fx.ratio(2588, 10000), Fx.ratio(9063, 10000)]
## Hitstun is THROW_STUN + Josh / THROW_STUN_DIV, the Josh after the throw's damage.
const THROW_STUN: Array[int] = [0, 8, 16]
const THROW_STUN_DIV: Array[int] = [1, 3, 2]
## Where the held fighter is let go, from the thrower's feet, before the clamps.
static var RELEASE_AHEAD: Array[int] = [0, Fx.ratio(11, 4), Fx.from_int(2)]
static var RELEASE_UP: Array[int] = [0, Fx.ratio(4, 5), Fx.ratio(7, 2)]

static var _hits: Array[MoveData] = []


## The power of a fighter by its id. A mixed fighter ("mix.<head>.<hands>.<feet>.<moves>.<name>")
## has the power of its moves piece: the special_* clips are part of a fighter's moves.
static func for_fighter(id: String) -> int:
	var moves := id
	if id.begins_with("mix."):
		var bits := id.split(".")
		moves = bits[4] if bits.size() == 6 else ""
	match moves:
		"veer":
			return PRESS
		"dewashish":
			return HAMMER
	return NONE


## A throw's damage as a hit: Simulation._grabs lands it soft, then launches by the numbers above.
static func throw_hit(power: int) -> MoveData:
	if _hits.is_empty():
		for p in COUNT:
			_hits.append(MoveData.make({damage = THROW_DAMAGE[p]}))
	return _hits[power]
