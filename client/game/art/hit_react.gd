class_name HitReact
extends RefCounted
## How a fighter's body takes a hit, by what hit it: a hammer flattens it, a bat crushes it thin, a
## blast puffs it up (docs/design/impact-prompt-for-chatgpt.md, parts 1 and 5). Drawing only: the
## sim never reads this, and every amount is a pure function of the hit's type, strength and age, so
## a rollback or a skipped frame draws the same thing.
##
## A hit has two halves. Frozen (the sim's hit-stop): the body is crushed on contact and held. Let
## go: it springs out along its flight, past its own shape, and wobbles to rest. The limbs arrive
## after the body (the clips below), so nothing moves all at once.
##
## The clips here are in the art pack's compact form (tools/import_art.py) and are found by
## ArtLibrary.clip like any other, so a pack may replace one by shipping a clip of the same name.

const DEFAULT := "slam"
const FREEZE_MOST := 14  # frames: past this a body still marked frozen (a match that ended on the hit) lets go
const HOLD_LAST := 9     # the react clip's last frozen frame; the next one is the release
const TAIL := 24         # frames the wobble lasts after the release
const MOST := 2.1        # the body is never drawn wider or taller than this by a hit, nor
const LEAST := 0.2       # flatter or thinner than this
const CRUSH_POWER := 0.85 # a crushing blow (a hammer) always flattens at least this hard
const CHIP_POWER := 0.4  # a hit that doesn't freeze (a bullet of a burst)

## Per type: `crush` the body's (x, y) scale at the hardest hit; `out` how far it springs along its
## way when let go; `beat` how fast it wobbles (radians a frame); `keep` how much of the wobble is
## left each frame; `tip` how far it leans with the blow (radians); `push` how far it is shoved
## along it while held (art pixels). `up` springs straight up, whichever way it is sent.
const TYPES := {
	"crush": {"crush": Vector2(2.0, 0.28), "out": 0.8, "beat": 0.5, "keep": 0.87, "tip": 0.0, "push": 0.0, "up": true},
	"slam": {"crush": Vector2(0.55, 1.36), "out": 0.5, "beat": 0.5, "keep": 0.85, "tip": 0.12, "push": 16.0},
	"uppercut": {"crush": Vector2(1.35, 0.6), "out": 0.48, "beat": 0.48, "keep": 0.86, "tip": 0.06, "push": 4.0, "up": true},
	"pop": {"crush": Vector2(0.8, 1.14), "out": 0.2, "beat": 0.7, "keep": 0.78, "tip": 0.05, "push": 6.0},
	"slash": {"crush": Vector2(1.34, 0.7), "out": 0.42, "beat": 0.5, "keep": 0.84, "tip": 0.3, "push": 10.0},
	"pierce": {"crush": Vector2(0.62, 1.22), "out": 0.46, "beat": 0.52, "keep": 0.84, "tip": -0.08, "push": 20.0},
	"blast": {"crush": Vector2(1.36, 1.3), "out": 0.5, "beat": 0.46, "keep": 0.87, "tip": 0.0, "push": 0.0},
	"shock": {"crush": Vector2(0.8, 1.25), "out": -0.24, "beat": 0.5, "keep": 0.84, "tip": 0.0, "push": 0.0, "up": true},
	"burn": {"crush": Vector2(0.78, 1.28), "out": 0.3, "beat": 0.6, "keep": 0.86, "tip": 0.0, "push": 0.0, "up": true},
	"freeze": {"crush": Vector2(0.82, 0.86), "out": 0.12, "beat": 1.9, "keep": 0.9, "tip": 0.0, "push": 0.0},
	"splat": {"crush": Vector2(0.72, 1.24), "out": 0.36, "beat": 0.75, "keep": 0.91, "tip": 0.08, "push": 10.0},
	"snare": {"crush": Vector2(0.68, 1.18), "out": 0.3, "beat": 0.5, "keep": 0.85, "tip": -0.1, "push": -8.0},
}


static func _look(type: String) -> Dictionary:
	return TYPES.get(type, TYPES[DEFAULT])


## How hard a blow lands (0 to 1), from the frames it freezes for (4 for a tap, 10 for the hardest).
## A crushing one (`type` "crush") is never less than CRUSH_POWER: every hammer makes a pancake.
static func power(hit_stop: int, type := "") -> float:
	var p := clampf(0.4 + (hit_stop - 4) / 6.0 * 0.6, CHIP_POWER, 1.0)
	return maxf(p, CRUSH_POWER) if type == "crush" else p


## The body's (x, y) scale `since` frames into the freeze: most of the crush on contact, all of it a
## frame later, and then held. An electric shock rattles between two shapes instead.
static func held(type: String, strength: float, since: int) -> Vector2:
	var full: Vector2 = _look(type)["crush"]
	var k := strength * (0.75 if since <= 0 else 1.0)
	if type == "shock" and (since / 2) % 2 == 1:
		full = Vector2(1.18, 0.85)
	return Vector2.ONE + (full - Vector2.ONE) * k


## How far the body is stretched along its way `since` frames after it is let go: positive long,
## negative squashed, each swing smaller than the last.
static func wobble(type: String, strength: float, since: int) -> float:
	if since < 0 or since >= TAIL:
		return 0.0
	var look := _look(type)
	# The last few frames ease what is left to nothing, so the wobble never stops dead.
	var ending := minf(1.0, float(TAIL - since) / 6.0)
	return strength * float(look["out"]) * pow(float(look["keep"]), since) * cos(float(look["beat"]) * since) * ending


## A wobble as (along, across): what it gains one way it gives up the other.
static func along_across(a: float) -> Vector2:
	var along := clampf(1.0 + a, LEAST, MOST)
	return Vector2(along, clampf(1.0 / along, LEAST, MOST))


## Whether this type springs straight up when let go, not along its flight.
static func springs_up(type: String) -> bool:
	return bool(_look(type).get("up", false))


static func tip(type: String) -> float:
	return float(_look(type)["tip"])


static func push(type: String) -> float:
	return float(_look(type)["push"])


# ---- The weapons' swings ----

## The throws among the weapons that borrow the jab (the rest of those point and shoot).
const THROW_VERBS := ["Throw", "Fling", "Chuck"]
const HEAVY_SHOT := 13 # damage from which a shot shoves the shooter back
const STRIKE := 16     # the swing clips' strike frame, held for the weapon's active frames
const STRIKE_END := 20
const LENGTH := 40

## How a held weapon turns through a swing, by style: [drawn back to, carried through to], radians
## (0 points ahead, negative is up).
const ARCS := {"smash": [-2.6, 1.2], "swing": [-2.2, 1.0], "slash": [-2.3, 1.25], "sweep": [2.5, -0.1]}

static var _styles := PackedStringArray()


## The swing a weapon is used with ("" for one that keeps its borrowed fist move): smash, swing,
## sweep, slash, thrust, shoot, heavy_shoot, throw or place.
static func style(weapon: int) -> String:
	if _styles.is_empty():
		for id in WeaponTable.COUNT:
			_styles.append(_style_of(id))
	return _styles[weapon] if weapon > 0 and weapon < _styles.size() else ""


static func _style_of(weapon: int) -> String:
	if weapon <= 0:
		return ""
	var row := WeaponTable.ROWS[weapon]
	var borrowed := WeaponInfo.clip(weapon)
	match int(row[WeaponTable.C_USE]):
		WeaponTable.USE_SWING:
			if borrowed == "jab":
				return "thrust"
			if borrowed == "down_heavy":
				return "sweep"
			match WeaponInfo.impact(weapon):
				"crush":
					return "smash"
				"slash":
					return "slash"
			return "swing"
		WeaponTable.USE_BLAST:
			return "heavy_shoot" if borrowed == "jab" else ""
		WeaponTable.USE_SPRAY:
			return "shoot"
		WeaponTable.USE_SHOOT:
			if borrowed == "down_heavy":
				return "place"
			if borrowed != "jab" or THROW_VERBS.has(WeaponInfo.verb(weapon)):
				return "throw"
			return "heavy_shoot" if int(row[WeaponTable.C_DMG]) >= HEAVY_SHOT else "shoot"
	return ""


## A swing clip's frame for an attack `af` frames in: the wind-up stretched over the weapon's
## startup, the strike held over its active frames, the follow-through over its recovery.
static func swing_frame(af: int, startup: int, active: int, recovery: int) -> int:
	if af < startup:
		return int(float(af) * STRIKE / maxf(1.0, startup))
	if af < startup + active:
		return STRIKE + int(float(af - startup) * (STRIKE_END - STRIKE) / maxf(1.0, active))
	return clampi(STRIKE_END + int(float(af - startup - active) * (LENGTH - STRIKE_END) / maxf(1.0, recovery)), STRIKE_END, LENGTH - 1)


## The held weapon's angle through a swing of this style. It is drawn back early and waits, comes
## round so fast that the first frame out is most of the way there (so it meets whoever it hits),
## carries on a little past the end, and is brought back slowly. `connected`: frozen on its own hit.
static func swing_angle(which: String, af: int, startup: int, active: int, recovery: int, connected: bool, rest: float) -> float:
	var arc: Array = ARCS.get(which, ARCS["swing"])
	var back := float(arc[0])
	var end := float(arc[1])
	var way := signf(end - back)
	if af < startup:
		var t := clampf(float(af + 1) / maxf(1.0, startup * 0.7), 0.0, 1.0)
		return lerpf(rest, back, 1.0 - pow(1.0 - t, 2.0)) - way * 0.12 * clampf(float(af) / maxf(1.0, startup) - 0.7, 0.0, 0.3) / 0.3
	if af < startup + active:
		var u := float(af - startup + 1) / maxf(1.0, active)
		var out := 1.0 - pow(1.0 - u, 3.0)
		return lerpf(back, end, maxf(out, 0.9) if connected else out)
	var t2 := clampf(float(af - startup - active) / maxf(1.0, recovery), 0.0, 1.0)
	if t2 < 0.35:
		return end + way * 0.22 * sin(PI * t2 / 0.35)
	var s := (t2 - 0.35) / 0.65
	return lerpf(end, rest, s * s * (3.0 - 2.0 * s))


# ---- The clips ----
# A pose is [x, y, rotation] from rest for the body, back hand, front hand, back foot, front foot,
# facing right with the attacker on the right, so the blow travels left. Feet never go below rest
# (y > 0), or they would sink into the floor.

const PARTS := ["head", "backHand", "frontHand", "backFoot", "frontFoot"]
const ORDER := ["backFoot", "head", "backHand", "frontFoot", "frontHand", "secondary", "detail", "boltEar", "loadingRing", "visorOff"]
const REST := [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]]
enum { LINEAR, STEP, IN, OUT, IN_OUT, OUT_BACK }

## Per type: the crushed pose, the pose as it is flung, and the pose it overshoots to.
const REACTS := {
	"crush": [
		[[0, 27, 0.0], [-44, 22, -0.7], [44, 22, 0.7], [-36, 0, -0.4], [36, 0, 0.4]],
		[[0, 8, 0.0], [14, 36, 0.3], [-14, 36, -0.3], [8, 0, 0.1], [-8, 0, -0.1]],
		[[0, 8, 0.06], [-12, -62, 0.6], [12, -62, -0.6], [-10, -8, -0.3], [10, -8, 0.3]]],
	"slam": [
		[[-12, 0, -0.26], [58, -12, -0.5], [30, -28, 0.7], [16, 0, 0.2], [28, -12, 0.6]],
		[[-8, -4, -0.4], [78, -20, -0.7], [34, -42, 0.9], [26, -8, 0.5], [36, -18, 0.8]],
		[[8, 0, 0.16], [-22, -34, 0.4], [-28, -22, -0.5], [-8, -4, -0.2], [-10, -2, -0.2]]],
	"uppercut": [
		[[0, -6, -0.2], [-6, 26, -0.3], [8, 26, 0.3], [-14, 0, -0.2], [16, -4, 0.3]],
		[[-4, -18, -0.5], [14, 40, 0.2], [-18, 44, -0.2], [8, 0, 0.5], [-4, 0, 0.6]],
		[[2, 4, 0.14], [-8, -50, 0.5], [10, -56, -0.5], [-8, -14, -0.3], [8, -14, 0.2]]],
	"pop": [
		[[-8, -2, -0.16], [14, -12, -0.2], [-4, -18, 0.3], [0, 0, 0.0], [6, -4, 0.15]],
		[[-5, 0, -0.1], [18, -10, -0.2], [4, -14, 0.2], [2, 0, 0.0], [6, -2, 0.1]],
		[[3, 0, 0.05], [-6, -4, 0.1], [-6, -2, -0.1], [0, 0, 0.0], [0, 0, 0.0]]],
	"slash": [
		[[-10, 0, -0.34], [-20, 16, -0.6], [-10, -80, 1.2], [-8, 0, -0.1], [22, -16, 0.7]],
		[[-6, -6, -0.5], [4, 22, -0.8], [10, -86, 1.6], [4, -4, 0.3], [32, -20, 1.0]],
		[[6, 2, 0.24], [-14, -36, 0.4], [-20, 10, -0.5], [-6, -2, -0.2], [-6, -4, -0.2]]],
	"pierce": [
		[[-16, 4, 0.3], [88, 2, -0.4], [34, -4, 0.4], [32, -4, 0.4], [40, -14, 0.7]],
		[[-10, -2, 0.42], [100, -6, -0.5], [42, -14, 0.6], [40, -12, 0.6], [46, -22, 0.9]],
		[[6, -2, -0.24], [-18, -30, 0.4], [-24, -26, -0.4], [-8, -2, -0.2], [-10, -4, -0.2]]],
	"blast": [
		[[0, -4, 0.0], [-30, -54, -0.7], [30, -54, 0.7], [-24, -4, -0.6], [24, -4, 0.6]],
		[[0, 4, 0.1], [40, 4, 0.5], [-40, 4, -0.5], [12, -18, 0.4], [-12, -18, -0.4]],
		[[0, -2, -0.08], [-20, -36, -0.5], [20, -36, 0.5], [-14, -6, -0.4], [14, -6, 0.4]]],
	"shock": [
		[[0, -4, 0.0], [-26, -40, -0.5], [26, -40, 0.5], [-14, 0, -0.4], [14, 0, 0.4]],
		[[0, 6, 0.16], [8, 30, 0.2], [-8, 32, -0.2], [0, 0, 0.1], [0, 0, 0.1]],
		[[0, 2, -0.08], [4, 18, 0.0], [-4, 18, 0.0], [0, 0, 0.0], [0, 0, 0.0]]],
	"burn": [
		[[0, -18, 0.06], [-16, -60, 0.4], [16, -44, -0.4], [4, -24, 0.4], [-4, -30, -0.4]],
		[[0, -10, -0.08], [-20, -30, -0.4], [20, -64, 0.4], [-2, -30, -0.4], [2, -20, 0.4]],
		[[0, 0, 0.06], [-14, -56, 0.4], [14, -34, -0.4], [0, -8, 0.2], [0, -14, -0.2]]],
	"freeze": [
		[[0, 4, 0.0], [34, 4, 0.2], [-34, 4, -0.2], [10, 0, 0.0], [-10, 0, 0.0]],
		[[0, 4, 0.03], [34, 4, 0.2], [-34, 4, -0.2], [10, 0, 0.0], [-10, 0, 0.0]],
		[[0, 2, -0.03], [28, 4, 0.2], [-28, 4, -0.2], [8, 0, 0.0], [-8, 0, 0.0]]],
	"splat": [
		[[-12, 2, -0.2], [24, -14, -0.4], [4, -22, 0.4], [4, 0, 0.0], [12, -4, 0.2]],
		[[-6, 2, 0.14], [34, 10, -0.3], [12, 6, 0.4], [4, 0, 0.0], [10, 0, 0.1]],
		[[4, 2, -0.12], [-12, 16, 0.2], [-12, 16, -0.2], [0, 0, 0.0], [0, 0, 0.0]]],
	"snare": [
		[[8, 4, 0.2], [40, 6, 0.3], [-32, 6, -0.3], [12, 0, 0.1], [-12, 0, -0.1]],
		[[12, 2, 0.3], [-24, -10, 0.6], [-40, -14, -0.6], [-16, -6, 0.5], [-22, -8, 0.5]],
		[[-4, 0, -0.12], [10, -8, -0.2], [8, -8, 0.2], [2, 0, 0.0], [4, 0, 0.0]]],
}

## Per style: the wind-up, the strike and the follow-through. The body's entry may carry its own
## scale as two more numbers.
const SWINGS := {
	"smash": [
		[[-14, -8, -0.24, 0.94, 1.1], [34, -104, -0.4], [-72, -108, -1.2], [-12, 0, -0.1], [10, -14, 0.4]],
		[[24, 12, 0.42, 1.12, 0.88], [98, 2, 0.6], [44, 8, 0.9], [-10, -10, -0.4], [26, 0, 0.0]],
		[[28, 20, 0.5, 1.1, 0.9], [92, 18, 0.8], [32, 26, 1.2], [-8, -12, -0.5], [28, 0, 0.0]]],
	"swing": [
		[[-18, 2, -0.3, 0.95, 1.06], [2, -18, -0.5], [-96, -24, -0.8], [-14, 0, -0.1], [4, -6, 0.2]],
		[[20, 0, 0.3, 1.12, 0.92], [74, -10, 0.4], [52, -16, 0.5], [-4, -6, -0.3], [26, 0, 0.0]],
		[[26, 6, 0.42, 1.06, 0.95], [60, 0, 0.8], [24, 14, 1.2], [0, -12, -0.5], [28, 0, 0.0]]],
	"slash": [
		[[-14, -6, -0.28, 0.95, 1.07], [34, 4, -0.2], [-66, -86, -1.4], [-12, 0, -0.1], [6, -8, 0.3]],
		[[22, 2, 0.34, 1.12, 0.9], [-26, 10, -0.6], [48, -4, 0.5], [-8, -6, -0.3], [28, 0, 0.0]],
		[[26, 8, 0.44, 1.06, 0.95], [-34, -8, -0.8], [16, 30, 1.3], [-6, -10, -0.4], [30, 0, 0.0]]],
	"sweep": [
		[[-12, 8, -0.2, 1.02, 0.96], [6, 4, -0.2], [-84, 6, -0.6], [-16, 0, -0.1], [2, -4, 0.1]],
		[[16, 22, 0.3, 1.14, 0.86], [60, 20, 0.4], [48, 30, 0.4], [-18, -2, -0.2], [26, 0, 0.0]],
		[[20, 12, 0.14, 1.04, 0.96], [56, -4, 0.0], [36, -24, -0.6], [-10, -6, -0.3], [26, 0, 0.0]]],
	"thrust": [
		[[-20, 4, -0.14, 0.92, 1.06], [44, -10, 0.1], [-78, -2, 0.0], [-12, 0, 0.0], [6, -8, 0.3]],
		[[26, 0, 0.2, 1.16, 0.9], [-14, 6, -0.4], [50, -8, 0.0], [-12, -6, -0.4], [32, 0, 0.0]],
		[[20, 2, 0.14, 1.06, 0.96], [-10, 4, -0.3], [34, -4, 0.1], [-8, -4, -0.3], [26, 0, 0.0]]],
	"shoot": [
		[[4, 2, 0.05, 1.0, 1.0], [70, -6, 0.0], [4, -14, 0.0], [-6, 0, 0.0], [6, 0, 0.0]],
		[[-7, 0, -0.1, 0.98, 1.02], [58, -12, -0.1], [-12, -18, -0.2], [-8, 0, 0.0], [6, -2, 0.1]],
		[[-2, 2, -0.02, 1.02, 0.98], [66, -6, 0.0], [0, -14, 0.0], [-6, 0, 0.0], [6, 0, 0.0]]],
	"heavy_shoot": [
		[[10, 10, 0.1, 1.06, 0.93], [74, 0, 0.1], [2, -8, 0.0], [-18, 0, 0.0], [14, 0, 0.0]],
		[[-28, 0, -0.32, 0.92, 1.08], [32, -26, -0.5], [-44, -26, -0.5], [-22, 0, 0.0], [12, -18, 0.6]],
		[[-22, 8, -0.2, 1.05, 0.95], [44, -8, -0.2], [-24, -10, -0.2], [-22, 0, 0.0], [8, -6, 0.3]]],
	"throw": [
		[[-18, -4, -0.34, 0.95, 1.08], [92, -34, 0.3], [-112, -72, -1.5], [-12, 0, -0.1], [10, -18, 0.5]],
		[[24, 4, 0.36, 1.14, 0.9], [-12, 6, -0.6], [58, -32, 0.6], [-10, -8, -0.4], [30, 0, 0.0]],
		[[26, 12, 0.46, 1.06, 0.95], [-22, -14, -0.9], [16, 28, 1.4], [-6, -14, -0.5], [30, 0, 0.0]]],
	"place": [
		[[-4, -6, -0.1, 0.96, 1.06], [6, -20, 0.2], [-10, -34, -0.3], [0, 0, 0.0], [0, 0, 0.0]],
		[[12, 26, 0.3, 1.14, 0.84], [66, 34, 0.4], [14, 38, 0.5], [-12, 0, -0.1], [12, 0, 0.0]],
		[[8, 14, 0.16, 1.04, 0.96], [40, 20, 0.2], [10, 22, 0.2], [-8, 0, 0.0], [8, 0, 0.0]]],
}

static var _clips: Dictionary = {}


## A clip made here, by name: react_<type>, react_<type>_back (struck from behind) or
## weapon_<style>. {} for any other name.
static func clip(clip_name: String) -> Dictionary:
	if _clips.is_empty():
		for type: String in REACTS:
			_clips["react_" + type] = _react_clip(type, REACTS[type], false)
			_clips["react_" + type + "_back"] = _react_clip(type, REACTS[type], true)
		for which: String in SWINGS:
			_clips["weapon_" + which] = _swing_clip(SWINGS[which])
	return _clips.get(clip_name, {})


static func react_name(type: String, from_behind: bool) -> String:
	return "react_" + (type if REACTS.has(type) else DEFAULT) + ("_back" if from_behind else "")


## A pose's entry for a part. Struck from behind it is the mirror image: each hand and foot takes
## the other's place, turned round.
static func _entry(pose: Array, part: int, mirrored: bool) -> Array:
	if not mirrored:
		return pose[part]
	var other: Array = pose[[0, 2, 1, 4, 3][part]]
	return [-float(other[0]), other[1], -float(other[2])]


static func _key(frame: int, e: Array, ease_index: int) -> Array:
	return [frame, float(e[0]), float(e[1]), float(e[2]), float(e[3]) if e.size() > 3 else 1.0, float(e[4]) if e.size() > 4 else 1.0, 1.0, ease_index]


## `face`: the head's texture slot for the whole clip (the pack's whole-head expressions: hurt for a
## hit, effort for a swing). A rig without that slot keeps its own face (FighterPainter._plan).
static func _wrap(length: int, tracks: Dictionary, face: String) -> Dictionary:
	return {"d": length, "loop": false, "mode": "replace", "pm": 1, "tracks": tracks, "tex": {"head": [[0, face]]}, "order": [[0, ORDER]]}


static func _react_clip(type: String, poses: Array, mirrored: bool) -> Dictionary:
	var tracks := {}
	for n in PARTS.size():
		# The body goes first, the hands follow, and the feet come last.
		var late: int = [0, 2, 3, 3, 2][n]
		var crushed := _entry(poses[0], n, mirrored)
		var flung := _entry(poses[1], n, mirrored)
		var over := _entry(poses[2], n, mirrored)
		var keys: Array = [_key(0, [float(crushed[0]) * 0.8, float(crushed[1]) * 0.8, float(crushed[2]) * 0.8], LINEAR), _key(2, crushed, OUT)]
		if type == "shock" or type == "burn":
			# Rattling, or flapping, for as long as it is held.
			var other := _entry(poses[1 if type == "burn" else 2], n, mirrored)
			for k in 3:
				keys.append(_key(4 + k * 2, other if k % 2 == 0 else crushed, STEP))
		keys.append(_key(HOLD_LAST, crushed, STEP if type == "shock" or type == "burn" else LINEAR))
		keys.append(_key(10 + late / 2, flung, OUT))
		keys.append(_key(14 + late, over, IN_OUT))
		keys.append(_key(21 + late, [float(flung[0]) * 0.22, minf(0.0, float(flung[1]) * 0.22) if n >= 3 else float(flung[1]) * 0.22, float(flung[2]) * 0.22], IN_OUT))
		keys.append(_key(28 + late, REST[n], IN_OUT))
		tracks[PARTS[n]] = keys
	return _wrap(34, tracks, "hurt")


static func _swing_clip(poses: Array) -> Dictionary:
	var tracks := {}
	for n in PARTS.size():
		var late: int = [0, 1, 1, 2, 0][n]
		var back: Array = poses[0][n]
		var strike: Array = poses[1][n]
		var through: Array = poses[2][n]
		tracks[PARTS[n]] = [
			_key(0, REST[n], LINEAR),
			_key(9 + late, back, OUT),
			_key(15, back, LINEAR),      # drawn back, and held for a beat
			_key(STRIKE, strike, STEP),  # and out in one frame
			_key(STRIKE_END, strike, LINEAR),
			_key(24 + late, through, OUT),
			_key(29 + late, through, LINEAR),
			_key(LENGTH - 1, REST[n], IN_OUT),
		]
	return _wrap(LENGTH, tracks, "effort")
