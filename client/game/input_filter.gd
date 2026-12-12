class_name InputFilter
extends RefCounted
## The local player's buttons on their way to the sim, one call per sim tick (presentation side:
## it only decides which buttons to send, which is all a person does too, so the sim, the goldens
## and the netcode are untouched).
##
##   Tap latch: a button pressed and let go between two ticks (a quick tap at 30 frames a second,
##     or in a dropped frame) is still sent for one tick. A button let go and pressed again between
##     two ticks is sent as a release and then a press, so the sim sees a new press.
##   Early presses (only where the state given is exactly what the sim steps next: practice and an
##     offline battle royale): Jump, Kick, Heavy or Dodge pressed up to WINDOW ticks before the
##     fighter can do it (still recovering from an attack, in hitstun, frozen in hit-stop, a jump
##     pressed just before landing, a dodge just before its cooldown ends) is sent again on the first
##     tick it can, once. A press the sim could take is never sent twice: only a press made on a tick
##     the sim certainly ignored it is kept.
##
## Online and in rooms the state on screen is predicted or late, so a replayed press could land
## twice: there step() is called without a fighter and only the latch applies.

## How many ticks an early press is kept.
const WINDOW := 6
## The buttons that act on a press (the sim reads their rising edge).
const EDGE_BUTTONS := Buttons.JUMP | Buttons.LIGHT | Buttons.HEAVY | Buttons.DODGE | Buttons.DROP_WEAPON
## The buttons an early press is kept for.
const BUFFERED: Array[int] = [Buttons.JUMP, Buttons.LIGHT, Buttons.HEAVY, Buttons.DODGE]
const AIM := Buttons.UP | Buttons.DOWN

var _last_raw := 0
var _last_out := 0
## Buttons to press on the next tick: this tick sent them released so the sim sees the press.
var _carry := 0
## Ticks left for each kept press (by index into BUFFERED), and the aim held when it was made.
var _left := PackedInt32Array([0, 0, 0, 0])
var _aim := PackedInt32Array([0, 0, 0, 0])
## How many early presses were replayed, for tests.
var replayed := 0


func reset() -> void:
	_last_raw = 0
	_last_out = 0
	_carry = 0
	replayed = 0
	for i in _left.size():
		_left[i] = 0


## The buttons to send this tick. `held` is what is down now; `tapped` what was pressed since the
## last tick (down now or not); `f` the local fighter exactly as the sim will step it next, or null
## (no early presses).
func step(held: int, tapped: int, f: Fighter = null) -> int:
	var raw := (held | tapped | _carry) & Buttons.KNOWN
	var out := raw
	# What the sim last saw held. With the fighter in hand that is exact (hit-stop leaves it alone).
	var seen := f.previous_buttons if f != null else _last_out
	# Pressed again since the last tick, but the sim still has it down: a release now, the press next.
	var again := (tapped | _carry) & seen & EDGE_BUTTONS
	_carry = again
	out &= ~again

	if f == null:
		for i in _left.size():
			_left[i] = 0
	else:
		var fresh := raw & ~_last_raw
		for i in BUFFERED.size():
			var bit := BUFFERED[i]
			var can := can_take(f, bit)
			if (fresh & bit) != 0:
				# A new press: taken now if the fighter can, else kept. Up or Down held with it is kept
				# too (Up + Heavy pressed early is still the recovery).
				_left[i] = 0 if can else WINDOW + 1
				_aim[i] = raw & AIM
			if _left[i] <= 0:
				continue
			_left[i] -= 1
			if _left[i] <= 0 or not can:
				continue
			if (seen & bit) != 0:
				# Still held since the early press: let go for this tick, press on the next.
				out &= ~bit
				_carry |= bit
				_left[i] = 0
				replayed += 1
			elif (_carry & bit) == 0:
				out |= bit
				if (out & AIM) == 0:
					out |= _aim[i]
				_left[i] = 0
				replayed += 1
	_last_raw = (held | tapped) & Buttons.KNOWN
	_last_out = out
	return out


## Whether the sim would act on a fresh press of `button` for this fighter on its next step
## (Simulation._update_fighter and _handle_control: only an idle fighter out of hit-stop reads
## presses; a jump needs the ground or an air jump, a dodge its cooldown over).
static func can_take(f: Fighter, button: int) -> bool:
	if f.action != Fighter.Action.IDLE or f.hit_stop > 0:
		return false
	match button:
		Buttons.JUMP:
			return f.root_frames == 0 and (f.grounded or f.air_jumps_left > 0)
		Buttons.DODGE:
			return f.root_frames == 0 and f.dodge_cooldown == 0 and (f.grounded or not f.air_dodge_used)
	return true
