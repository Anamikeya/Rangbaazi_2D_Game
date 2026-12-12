class_name CombatHaptics
extends RefCounted
## The fight in your hand (audit input-touch-1, combat-feel-9): a pulse when YOUR fighter lands a
## hit, takes one, takes or lands a heavy one, is knocked out or scores a knock-out, or picks a
## weapon up. It only reads the state on show, once per match frame, and asks UiFx.haptic, which
## is behind Settings' Vibration and does nothing off a phone. Nothing is allocated per frame.
##
## Works on a room's state too: a room is not sent last_hit_by, so a hit you landed is read from
## your own attack_connected there (a blow), and from the victim's last_hit_by as well offline
## (which also covers your shots).

## A hit this hard on either side is "heavy" (hit-stop frames; ArenaView's solid hit).
const HEAVY_STOP := 8

var _you := -1
var _frame := -1
var _falls := 0
var _kos := 0
var _weapon := 0
var _connected := false
var _hits := PackedInt32Array() # every fighter's hit_count last frame


## Forgets the match (the menu, the lobby).
func reset() -> void:
	_you = -1
	_frame = -1


## Reads the frame on show and sends at most one pulse, the strongest that applies. Returns its
## kind ("" for none): "ko", "heavy", "hurt", "hit" or "pickup".
func observe(state: GameState, you: int) -> String:
	if state == null or you < 0 or you >= state.fighters.size():
		reset()
		return ""
	if state.frame == _frame and you == _you:
		return ""
	var count := state.fighters.size()
	var me := state.fighters[you]
	var fresh := you != _you or state.frame < _frame or _hits.size() != count
	var kind := ""
	if not fresh:
		kind = _read(state, you, me)
	if _hits.size() != count:
		_hits.resize(count)
	for i in count:
		_hits[i] = state.fighters[i].hit_count
	_you = you
	_frame = state.frame
	_falls = me.falls
	_kos = me.kos
	_weapon = me.weapon
	_connected = me.attack_connected
	if kind != "":
		UiFx.haptic(kind)
	return kind


func _read(state: GameState, you: int, me: Fighter) -> String:
	if me.falls != _falls or me.kos > _kos:
		return "ko"
	var kind := ""
	if me.hit_count != _hits[you]:
		kind = "heavy" if me.hit_stop >= HEAVY_STOP else "hurt"
	if kind != "heavy":
		var landed := me.attack_connected and not _connected
		var hard := landed and me.hit_stop >= HEAVY_STOP
		for i in state.fighters.size():
			if i == you:
				continue
			var f := state.fighters[i]
			if f.hit_count != _hits[i] and f.last_hit_by == you + 1:
				landed = true
				hard = hard or f.hit_stop >= HEAVY_STOP
		if hard:
			kind = "heavy"
		elif landed and kind == "":
			kind = "hit"
	if kind == "" and me.weapon != 0 and _weapon == 0:
		kind = "pickup"
	return kind
