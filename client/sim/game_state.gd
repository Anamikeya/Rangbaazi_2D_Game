class_name GameState
extends RefCounted
## Everything that changes during a match (GameState.cs). Rollback = clone() / copy_from(), then
## re-run Simulation.advance. Never put rendering, audio or effects here. New fields must go in
## copy_from() and checksum() in the reference's order.

var frame := 0
var random_state := 0   # SimRandom state (64-bit)
var fighters: Array[Fighter] = []
var match_over := false
var winner_index := -1
## Prop Boxes, loose weapons and projectiles: a fixed array, sized when the match is made
## (Weapons.prop_slots).
var props: Array[Prop] = []
var prop_timer := 0      # frames until the next Prop Box drops
var last_box_weapon := 0 # the weapon the last one held
## The crate deck (MatchRules.crate_deck): bit k of word k / 32 is set once Weapons.crate_list()[k]
## has dropped in this round of the deck. 32-bit words, hashed like the C# ints.
var crate_seen0 := 0
var crate_seen1 := 0
var crate_seen2 := 0
var crate_seen3 := 0
## Each fighter's match record, for the winner's nickname: Weapons.RECORD_INTS ints a fighter, six
## slots of [weapon + 1 (0 is fists, so 1), damage dealt to others, KOs, sweet-spot hits] and then
## all the damage they have done. Read it with Simulation.weapon_stat and Simulation.main_weapon.
var weapon_stats: PackedInt32Array = []


func _init(fighter_count: int = 2, seed: int = 0) -> void:
	random_state = seed
	for i in fighter_count:
		fighters.append(Fighter.new())
	for i in Weapons.prop_slots(fighter_count):
		props.append(Prop.new())
	weapon_stats.resize(fighter_count * Weapons.RECORD_INTS)


func clone() -> GameState:
	var copy := GameState.new(fighters.size(), 0)
	copy.copy_from(self)
	return copy


func copy_from(o: GameState) -> void:
	assert(o.fighters.size() == fighters.size(), "Fighter count mismatch")
	frame = o.frame
	random_state = o.random_state
	for i in fighters.size():
		fighters[i].copy_from(o.fighters[i])
	match_over = o.match_over
	winner_index = o.winner_index
	for i in props.size():
		props[i].copy_from(o.props[i])
	prop_timer = o.prop_timer
	last_box_weapon = o.last_box_weapon
	crate_seen0 = o.crate_seen0
	crate_seen1 = o.crate_seen1
	crate_seen2 = o.crate_seen2
	crate_seen3 = o.crate_seen3
	weapon_stats = o.weapon_stats.duplicate()


## Stable 64-bit checksum, equal to the C# GameState.Checksum() for the same state.
func checksum() -> int:
	var h := StateHasher.new()
	h.add_int(frame)
	h.add_u64(random_state)
	h.add_bool(match_over)
	h.add_int(winner_index)
	for f in fighters:
		f.add_to(h)
	h.add_int(prop_timer)
	h.add_int(last_box_weapon)
	h.add_int(crate_seen0)
	h.add_int(crate_seen1)
	h.add_int(crate_seen2)
	h.add_int(crate_seen3)
	for p in props:
		p.add_to(h)
	for v in weapon_stats:
		h.add_int(v)
	return h.value()
