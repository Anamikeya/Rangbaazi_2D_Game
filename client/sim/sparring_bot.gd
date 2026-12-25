class_name SparringBot
## A simple CPU opponent (port of Diagnostics/SparringBot.cs, checked against its golden traces).
## Not the real AI.
##
## A pure function of (state, player, level): it reads GameState and returns buttons, never
## writes state or draws from the match RNG. Every online peer therefore computes the same
## buttons from the same state, so it is safe for CPU players and soak tests under rollback.
##
## Walks to the nearest opponent, faces them, attacks in reach, jumps after them onto platforms
## above, walks off a floating platform if they're below, and recovers (air jump, up heavy, air
## dodge). Jabs by default; heavies to punish and as finishers: at high Josh, or at less on a target
## near the stage's end, at jab range or with the side heavy's lunge from just outside it. Spot-dodges attacks
## about to hit it, timed to parry. Levels set attack odds, reaction time and dodge odds.
##
## With a special power (special powers v1, 1.9): empty-handed it sometimes grabs instead of
## attacking, a hurt opponent or any opponent when it is near the floor's end; carries them to the
## nearer end and throws them out; and, held itself, mashes Light.

enum Level { EASY, NORMAL, HARD }

const RING_MARGIN := 2 * Fx.ONE # how close to the ring's edge a bot will stand
## A heavy as a finisher (balance v1): jabs no longer launch far, so the ring-out is a heavy's job.
## At FINISHER_JOSH anywhere, or from EDGE_FINISHER_JOSH on a target within EDGE_FINISHER_REACH of
## the main stage's end the hit would launch them towards; 1 time in the odds.
const FINISHER_JOSH := 60
const FINISHER_ODDS := 3
const EDGE_FINISHER_JOSH := 40
const EDGE_FINISHER_ODDS := 2
const EDGE_FINISHER_REACH := 8 * Fx.ONE
const PARRY_LEAD := 3

const HESITATE_SALT := -6510698340416275396 # 0xA5A55A5AC3C33C3C
const HEAVY_SALT := -7046029254386353131    # 0x9E3779B97F4A7C15
const DODGE_SALT := 4354685564936845355     # 0x3C6EF372FE94F82B
const GRAB_SALT := 7640891576956012809      # 0x6A09E667F3BCC909

## The special power (special powers v1, 1.9). It grabs, instead of attacking, an opponent at
## GRAB_JOSH or more, or anyone when it stands within GRAB_EDGE_REACH of the end of the floor it is
## on: 1 time in GRAB_ODDS[level]. Carrying, it walks to the nearer end and throws outward once
## within CARRY_THROW_WITHIN[power] of it, or when the grip has GRIP_LOW frames or fewer left.
## Held, it presses Light afresh every MASH_EVERY[level] frames of the carry.
const GRAB_JOSH := 30
const GRIP_LOW := 20
const GRAB_ODDS: Array[int] = [6, 3, 2]
const MASH_EVERY: Array[int] = [20, 12, 8]
static var GRAB_EDGE_REACH := Fx.from_int(8)
static var CARRY_STOP := Fx.ONE
static var CARRY_THROW_WITHIN: Array[int] = [0, Fx.from_int(5), Fx.from_int(4)]

const A_IDLE := Fighter.Action.IDLE
const A_ATTACK := Fighter.Action.ATTACK
const A_STUNNED := Fighter.Action.STUNNED
const A_GRAB := Fighter.Action.GRAB
const A_HELD := Fighter.Action.HELD

static var JAB_RANGE := Fx.ratio(6, 5)
## Jump after an opponent standing this much higher or more: the height gap past which the bot no
## longer attacks (1 m), so it never just stands under someone on a low step.
static var CHASE_HEIGHT := Fx.ONE
static var CHASE_DISTANCE := Fx.from_int(4)
static var EDGE_MARGIN := Fx.ONE
static var STOP_DISTANCE := Fx.ratio(1, 8)
static var LANDING_MARGIN := Fx.HALF
static var LUNGE_ROOM := Fx.ratio(3, 2)
## The side heavy's lunge reaches a target this far ahead (its 0.7 m of travel and 1.5 m hitbox).
static var LUNGE_REACH := Fx.ratio(11, 5)
static var THREAT_PADDING := Fx.HALF
## A weapon the bot throws (its row's cpuMax is -1) is thrown at an opponent lined up this close.
static var THROW_RANGE := Fx.from_int(5)
## The Crate Detonator is pressed again once an opponent is this close to one of the bot's crates.
static var CRATE_NEAR := Fx.ratio(3, 2)


## [attack odds, reaction frames, dodge odds] per level.
static var _SKILLS: Array[PackedInt32Array] = [PackedInt32Array([16, 10, 4]), PackedInt32Array([6, 6, 3]), PackedInt32Array([2, 3, 2])]


static func skill_for(level: int) -> PackedInt32Array:
	if level >= Level.EASY and level <= Level.HARD:
		return _SKILLS[level] # made once: think() asks for it every call
	push_error("Unknown CPU level %d" % level)
	return _SKILLS[Level.HARD]


## The bot's buttons for this frame.
static func think(state: GameState, rules: MatchRules, self_index: int, level: int = Level.HARD) -> int:
	return _think(state, rules, self_index, level, PackedInt32Array(), false, 0)


## think() for each fighter in who, into inputs: what every bot asks of the same state (the props in
## use, the ring) is worked out once. The same buttons as think() gives each.
static func think_many(state: GameState, rules: MatchRules, who: PackedInt32Array, level: int, inputs: PackedInt32Array) -> void:
	if who.is_empty():
		return
	var live := _live_slots(state.props)
	var ring := Simulation.ring_half(rules, state.frame)
	for p in who:
		inputs[p] = _think(state, rules, p, level, live, true, ring)


static func _think(state: GameState, rules: MatchRules, self_index: int, level: int, live: PackedInt32Array, shared: bool, ring: int) -> int:
	var skill := skill_for(level)
	var fighters := state.fighters
	var me := fighters[self_index]
	var stage: FxRect = rules.stage.platforms[0]
	var t := rules.tuning

	if me.hit_stop > 0:
		return Buttons.NONE
	if me.action == A_ATTACK:
		# A repeating weapon or a spray: keep the button held for the row's burst (shots or ticks).
		# Nothing else is held, so the Parat's guard never waits: its bash comes straight out.
		var firing := WeaponTable.ROWS[Weapons.row_of_move(me.move)]
		# A blink below the stage top is a recovery: Up stays held, so it lands on a platform above.
		if firing[WeaponTable.C_USE] == WeaponTable.USE_BLINK:
			return Buttons.UP if me.pos_y < stage.max_y else Buttons.NONE
		var repeats: bool = firing[WeaponTable.C_INTERVAL] > 0 or firing[WeaponTable.C_USE] == WeaponTable.USE_SPRAY
		if repeats and me.burst_shots < firing[WeaponTable.C_CPU_BURST]:
			return Buttons.LIGHT
		return _steer_during_move(me, stage, t)
	if me.action == A_HELD:
		return _mash(state, me, self_index, level)
	if me.action == A_GRAB:
		var carry_ring := ring if shared else Simulation.ring_half(rules, state.frame)
		return _carry(state, rules, me, self_index, carry_ring)
	if me.action != A_IDLE:
		return Buttons.NONE

	var last := me.previous_buttons # jump, attacks and dodge only fire on a fresh press
	var can_jump := (last & Buttons.JUMP) == 0
	var can_jab := (last & Buttons.LIGHT) == 0
	var can_heavy := (last & Buttons.HEAVY) == 0
	var can_dodge := (last & Buttons.DODGE) == 0 and me.dodge_cooldown == 0 and (me.grounded or not me.air_dodge_used)

	# Recovery: off the sides of the main stage, or below its top surface.
	var off_stage := me.pos_x < stage.min_x or me.pos_x > stage.max_x or (not me.grounded and me.pos_y < stage.max_y)
	if off_stage:
		return _recover(me, rules.stage, stage, can_jump, can_jab, can_heavy, can_dodge)

	# The ring (battle royale): outside it, or within RING_MARGIN of its edge, walk to the middle
	# before anything else.
	if rules.ring_close_frames > 0:
		# A small ring keeps a smaller margin (half its half-width), so there is room left to fight in.
		var half := ring if shared else Simulation.ring_half(rules, state.frame)
		if absi(me.pos_x) > half - mini(RING_MARGIN, half / 2):
			return Buttons.LEFT if me.pos_x > 0 else Buttons.RIGHT

	# A black hole near it (fun pass v1; owner pass v2: any hole, its own and its team's too, from the
	# moment it is thrown): run straight away, or, inside the distance a run can't get out from at the
	# hole's pull now, dodge away (its intangible frames ignore the pull). Not off the stage.
	# The props in use, in slot order: every prop question below looks only at these.
	if not shared:
		live = _live_slots(state.props)
	var hole := _pulling_hole(state, rules, self_index, live)
	if hole >= 0:
		var hp := state.props[hole]
		var away := -1 if me.pos_x < hp.pos_x else 1
		if (away < 0 and me.pos_x > stage.min_x + EDGE_MARGIN) or (away > 0 and me.pos_x < stage.max_x - EDGE_MARGIN):
			var run := Buttons.LEFT if away < 0 else Buttons.RIGHT
			var hole_row := WeaponTable.ROWS[Weapons.shot_row(hp)]
			var reach: int = hole_row[WeaponTable.C_REACH]
			var pull := Weapons.hole_pull(hp, hole_row)
			var escape := reach - Fx.div(Fx.mul(reach, t.run_speed), pull) if pull > t.run_speed else 0
			if me.grounded and can_dodge and absi(hp.pos_x - me.pos_x) <= escape:
				return Buttons.DODGE | run
			return run

	var target := _nearest_opponent(state, self_index, rules, live)
	if target < 0:
		return Buttons.NONE
	var op := fighters[target]

	# Defence first: a spot dodge doesn't move, so it can't take the bot off the stage.
	if me.grounded and can_dodge and _should_dodge(state, rules, self_index, skill):
		return Buttons.DODGE

	var dx := op.pos_x - me.pos_x
	var dy := op.pos_y - me.pos_y
	var dir := 1 if dx >= 0 else -1
	var toward := Buttons.RIGHT if dir > 0 else Buttons.LEFT

	var b := Buttons.NONE
	var floor_index := _standing_on(me, rules.stage) if me.grounded else -1
	# Armed with a weapon it shouldn't press at fist range now, on the ground or in the air: a
	# Detonator whose crates are out (they would go off), or a row it only throws.
	var armed := WeaponTable.ROWS[me.weapon]
	var hold_fire: bool = me.weapon != Weapons.NONE and ((armed[WeaponTable.C_USE] == WeaponTable.USE_DETONATE and _owns_decoy(state, self_index, live)) \
			or armed[WeaponTable.C_CPU_MAX] < 0)

	# Weapons: empty-handed, fetch a box or loose weapon on the same platform; with a gun, the bow,
	# the bombs or the ball, fire from range once lined up. Melee weapons fight like fists.
	if rules.weapons and floor_index >= 0:
		if me.weapon == Weapons.NONE:
			var item := _nearest_item(state, rules, me, self_index, rules.stage.platforms[floor_index], live)
			if item >= 0 and absi(dx) > JAB_RANGE:
				var to_item := state.props[item].pos_x - me.pos_x
				return Buttons.RIGHT if to_item > 0 else Buttons.LEFT
		else:
			# The row's range: how far it is worth firing from (0: used like fists), and how close
			# is too close (a lobbed bomb would land behind them, or on the bot).
			var held := WeaponTable.ROWS[me.weapon]
			if held[WeaponTable.C_USE] == WeaponTable.USE_DETONATE and hold_fire:
				# Its crates are out: burst them once an opponent is beside one and the bot isn't.
				if can_jab and _crate_sprung(state, rules, self_index, held, live):
					return Buttons.LIGHT
			elif held[WeaponTable.C_CPU_MAX] < 0:
				# A row it throws (the Teleporter, kept for recovering when it is off the stage).
				if absi(dy) < Fx.ONE and absi(dx) <= THROW_RANGE:
					if me.facing != dir:
						return toward
					return Buttons.DROP_WEAPON if (last & Buttons.DROP_WEAPON) == 0 and not _hesitates(state.frame, self_index, skill[0]) else Buttons.NONE
			elif held[WeaponTable.C_CPU_MAX] > 0 and absi(dy) < Fx.ONE and absi(dx) <= held[WeaponTable.C_CPU_MAX] and absi(dx) >= held[WeaponTable.C_CPU_MIN]:
				if me.facing != dir:
					return toward
				return Buttons.LIGHT if can_jab and not _hesitates(state.frame, self_index, skill[0]) else Buttons.NONE
	if floor_index > 0 and dy < -Fx.ONE:
		# On a floating platform with them below: walk off the end on their side.
		var p: FxRect = rules.stage.platforms[floor_index]
		b |= Buttons.LEFT if op.pos_x * 2 < p.min_x + p.max_x else Buttons.RIGHT
	elif absi(dx) <= JAB_RANGE and _safe_to_attack(me, stage, t):
		if hold_fire:
			pass # nothing to press at fist range: it waits beside them
		elif me.facing != dir:
			b |= toward # turn to face them
		elif absi(dy) < Fx.ONE and not _hesitates(state.frame, self_index, skill[0]):
			# Lunge room is measured on whatever it stands on: a floating platform's end is an edge too.
			var ground: FxRect = rules.stage.platforms[floor_index] if floor_index >= 0 else stage
			if _wants_grab(state, rules, me, op, ground, self_index, level):
				b |= Buttons.DROP_WEAPON
			else:
				b |= _attack(me, op, ground, stage, t, state.frame, self_index, toward, can_jab, can_heavy)
	elif floor_index >= 0 and can_heavy and me.weapon == Weapons.NONE and absi(dx) <= LUNGE_REACH and absi(dy) < Fx.ONE \
			and _lunge_finisher(me, op, dir, rules.stage.platforms[floor_index], stage, state.frame, self_index, skill[0]):
		b |= Buttons.HEAVY | toward # past jab range: the side heavy's lunge as a finisher
	else:
		# Walk after them, but only as far as the edge margin.
		var goal := clampi(op.pos_x, stage.min_x + EDGE_MARGIN, stage.max_x - EDGE_MARGIN)
		var to_goal := goal - me.pos_x
		if to_goal > STOP_DISTANCE:
			b |= Buttons.RIGHT
		elif to_goal < -STOP_DISTANCE:
			b |= Buttons.LEFT

	# Jump after them only when they stand on a platform above.
	if me.grounded and can_jump and op.grounded and dy >= CHASE_HEIGHT and absi(dx) < CHASE_DISTANCE:
		b |= Buttons.JUMP
	return b


## Whether to grab the opponent in reach instead of attacking them (the caller has checked the
## reach, the height and the facing): it has a power, is on the ground with empty, free hands and
## the cooldown over, can press Throw afresh, the opponent can be grabbed (not dodging, armored, held,
## carrying, riding or just let go), and they have GRAB_JOSH or more or the bot stands within
## GRAB_EDGE_REACH of an end of its floor; then 1 time in GRAB_ODDS.
static func _wants_grab(state: GameState, rules: MatchRules, me: Fighter, op: Fighter, ground: FxRect, self_index: int, level: int) -> bool:
	if rules.power_of(self_index) == Powers.NONE or not me.grounded or me.weapon != Weapons.NONE or me.power_cooldown > 0:
		return false
	if (me.previous_buttons & Buttons.DROP_WEAPON) != 0 or me.bucket_frames > 0 or Simulation.hands_tied(me):
		return false
	if Simulation.is_intangible(op, rules.tuning) or op.armor_frames > 0 or op.grab_immune > 0 or op.held_by != 0 or op.holding != 0 			or (op.stuck_frames > 0 and op.stuck_to < 0):
		return false
	var to_end := mini(me.pos_x - ground.min_x, ground.max_x - me.pos_x)
	if op.josh < GRAB_JOSH and to_end > GRAB_EDGE_REACH:
		return false
	var roll := SimRandom.new(((state.frame & 0xFFFFFFFF) << 8) ^ (self_index & 0xFFFFFFFF) ^ GRAB_SALT)
	return roll.chance(1, GRAB_ODDS[level])


## Mid-grab. Only the carry takes buttons: walk to the nearer end of the floor it stands on (in a
## battle royale, the nearer of that and the ring's edge), stopping CARRY_STOP short of it, and throw
## outward (the direction is held on the press, which turns it first) once within
## CARRY_THROW_WITHIN of the end, or when the grip is about to give.
static func _carry(state: GameState, rules: MatchRules, me: Fighter, self_index: int, ring: int) -> int:
	if me.grab_phase != Powers.PHASE_CARRY or me.holding == 0:
		return Buttons.NONE
	var floor_index := _standing_on(me, rules.stage)
	var ground: FxRect = rules.stage.platforms[floor_index] if floor_index >= 0 else rules.stage.platforms[0]
	var left_end := ground.min_x
	var right_end := ground.max_x
	if rules.ring_close_frames > 0:
		left_end = maxi(left_end, -ring)
		right_end = mini(right_end, ring)
	var to_left := me.pos_x - left_end
	var to_right := right_end - me.pos_x
	var out := Buttons.LEFT if to_left < to_right else Buttons.RIGHT
	var to_end := mini(to_left, to_right)
	var power := rules.power_of(self_index)
	if to_end <= CARRY_THROW_WITHIN[power] or state.fighters[me.holding - 1].grip_frames <= GRIP_LOW:
		return out | Buttons.DROP_WEAPON if (me.previous_buttons & Buttons.DROP_WEAPON) == 0 else out
	return out if to_end > CARRY_STOP else Buttons.NONE


## Held: in the carry, a fresh Light press every MASH_EVERY frames (the lift is closed to mashing).
static func _mash(state: GameState, me: Fighter, self_index: int, level: int) -> int:
	if me.held_by == 0 or state.fighters[me.held_by - 1].grab_phase != Powers.PHASE_CARRY:
		return Buttons.NONE
	return Buttons.LIGHT if (state.frame + self_index) % MASH_EVERY[level] == 0 else Buttons.NONE


## The finisher's odds on this target, launched in direction dir: EDGE_FINISHER_ODDS, FINISHER_ODDS,
## or 0 when a heavy wouldn't ring them out yet.
static func _finisher_odds(op: Fighter, dir: int, stage: FxRect) -> int:
	var to_edge := stage.max_x - op.pos_x if dir > 0 else op.pos_x - stage.min_x
	if op.josh >= EDGE_FINISHER_JOSH and to_edge <= EDGE_FINISHER_REACH:
		return EDGE_FINISHER_ODDS
	return FINISHER_ODDS if op.josh >= FINISHER_JOSH else 0


## Whether to lunge with the side heavy at a target past jab range (the caller has checked the
## reach, the height and the bot's hands): only as a finisher, with room for the lunge on the
## platform it stands on, and only at a target who can't get a jab in first: one in the air, in
## hitstun or in a dodge.
static func _lunge_finisher(me: Fighter, op: Fighter, dir: int, ground: FxRect, stage: FxRect, frame: int, self_index: int, attack_odds: int) -> bool:
	if op.grounded and op.action != Fighter.Action.HITSTUN and op.action != Fighter.Action.DODGE:
		return false
	var lunge_end := me.pos_x + LUNGE_ROOM * dir
	if lunge_end <= ground.min_x or lunge_end >= ground.max_x:
		return false
	var odds := _finisher_odds(op, dir, stage)
	return odds > 0 and not _hesitates(frame, self_index, attack_odds) and _picks_heavy(frame, self_index, odds)


static func _attack(me: Fighter, op: Fighter, ground: FxRect, stage: FxRect, t: FighterTuning, frame: int, self_index: int,
		toward: int, can_jab: bool, can_heavy: bool) -> int:
	if me.grounded and can_heavy:
		if op.action == A_STUNNED:
			if op.hit_stop + op.hitstun_frames > t.moves.neutral_heavy.startup:
				return Buttons.HEAVY
			return Buttons.LIGHT if can_jab else Buttons.NONE # too little stun left for the heavy to land

		var lunge_end := me.pos_x + LUNGE_ROOM * me.facing
		var room := lunge_end > ground.min_x and lunge_end < ground.max_x

		# Punish a move with no active frame left, with whichever heavy lands before the opponent
		# can act again: the side heavy if it fits and there's room, else the neutral one.
		var theirs := Simulation.current_move(op, t)
		if theirs != null and op.action_frame + 1 >= theirs.startup + theirs.active:
			var left := op.hit_stop + theirs.total_frames() - op.action_frame
			if room and left > t.moves.side_heavy.startup:
				return Buttons.HEAVY | toward
			if left > t.moves.neutral_heavy.startup:
				return Buttons.HEAVY
		var odds := _finisher_odds(op, me.facing, stage)
		if odds > 0 and _picks_heavy(frame, self_index, odds):
			return Buttons.HEAVY | toward if room else Buttons.HEAVY
	return Buttons.LIGHT if can_jab else Buttons.NONE


## The nearest box or loose weapon resting on this platform within 5 m, or -1. A decoy looks like a
## box to everyone but its owner's side, so the bot walks to those too.
static func _nearest_item(state: GameState, rules: MatchRules, me: Fighter, self_index: int, floor_rect: FxRect, live: PackedInt32Array) -> int:
	var best := -1
	var best_dist := 0
	for i in live:
		var p := state.props[i]
		var decoy := p.kind == Weapons.PROP_SHOT and p.shot == Weapons.SHOT_DECOY and (p.owner < 0 or not Simulation.allies(rules, self_index, p.owner))
		if (p.kind != Weapons.PROP_BOX and p.kind != Weapons.PROP_ITEM and not decoy) or not p.grounded or p.ignore_fighter == self_index + 1:
			continue
		if p.pos_y != floor_rect.max_y or p.pos_x < floor_rect.min_x or p.pos_x > floor_rect.max_x:
			continue
		var d := absi(p.pos_x - me.pos_x)
		if d > Fx.from_int(5):
			continue
		if best < 0 or d < best_dist:
			best = i
			best_dist = d
	return best


## Off the stage: steer home, air-jump, then up heavy, then air-dodge up and home, each saved
## until falling below the stage top.
static func _recover(me: Fighter, arena: StageDefinition, stage: FxRect, can_jump: bool, can_jab: bool, can_heavy: bool, can_dodge: bool) -> int:
	var home := Buttons.RIGHT if me.pos_x < 0 else Buttons.LEFT
	var falling := me.vel_y < 0 and me.pos_y < stage.max_y
	if not falling:
		return home
	# A Teleporter with a blink left goes first, when there is a platform to blink onto (facing home).
	var held := WeaponTable.ROWS[me.weapon]
	if held[WeaponTable.C_USE] == WeaponTable.USE_BLINK and me.weapon_supply > 0:
		var facing_home := Fighter.new()
		facing_home.copy_from(me)
		facing_home.facing = 1 if me.pos_x < 0 else -1
		if not Simulation.blink_spot(arena, facing_home, held[WeaponTable.C_REACH], true).is_empty():
			return home | Buttons.UP | Buttons.LIGHT if can_jab else home
	if me.air_jumps_left > 0:
		return home | Buttons.JUMP if can_jump else home
	if not me.recovery_used:
		return home | Buttons.UP | Buttons.HEAVY if can_heavy else home
	return home | Buttons.UP | Buttons.DODGE if can_dodge else home


## Whether the bot owns a decoy on the stage (a Crate Detonator's rigged crate, or a Decoy Crate).
static func _owns_decoy(state: GameState, self_index: int, live: PackedInt32Array) -> bool:
	for i in live:
		var p := state.props[i]
		if p.kind == Weapons.PROP_SHOT and p.shot == Weapons.SHOT_DECOY and p.owner == self_index:
			return true
	return false


## Time to burst its crates: an opponent stands within 1.5 m of one of the bot's decoys, and the bot
## itself is clear (by a metre) of every one's blast, since they all go off together.
static func _crate_sprung(state: GameState, rules: MatchRules, self_index: int, detonator: PackedInt64Array, live: PackedInt32Array) -> bool:
	var fighters := state.fighters
	var me := fighters[self_index]
	var clear: int = detonator[WeaponTable.C_BLAST] + Fx.ONE
	for k in live:
		var p := state.props[k]
		if p.kind != Weapons.PROP_SHOT or p.shot != Weapons.SHOT_DECOY or p.owner != self_index:
			continue
		if absi(me.pos_x - p.pos_x) <= clear and absi(me.pos_y - p.pos_y) <= clear:
			return false
	for k in live:
		var p := state.props[k]
		if p.kind != Weapons.PROP_SHOT or p.shot != Weapons.SHOT_DECOY or p.owner != self_index:
			continue
		for d in fighters.size():
			if Simulation.allies(rules, self_index, d) or not fighters[d].is_active():
				continue
			if absi(fighters[d].pos_x - p.pos_x) <= CRATE_NEAR and absi(fighters[d].pos_y - p.pos_y) < Fx.ONE:
				return true
	return false


## During a move the bot can steer (the up heavy), steer home if it is off the side.
static func _steer_during_move(me: Fighter, stage: FxRect, t: FighterTuning) -> int:
	var m := Simulation.current_move(me, t)
	if m == null or not m.air_control or me.grounded:
		return Buttons.NONE
	if me.pos_x > stage.max_x - EDGE_MARGIN:
		return Buttons.LEFT
	if me.pos_x < stage.min_x + EDGE_MARGIN:
		return Buttons.RIGHT
	return Buttons.NONE


## True when an opponent's attack is about to hit the bot, it can react in time to parry, and
## the per-attack roll says this is one it dodges.
static func _should_dodge(state: GameState, rules: MatchRules, self_index: int, skill: PackedInt32Array) -> bool:
	var fighters := state.fighters
	var me := fighters[self_index]
	var hb := Simulation.hurtbox(me, rules.tuning)

	for i in fighters.size():
		var op := fighters[i]
		# Only an attack in progress can be a threat (current_move is null otherwise): asked first.
		if op.action != A_ATTACK or op.attack_connected or op.hit_stop > 0:
			continue
		if Simulation.allies(rules, self_index, i):
			continue # itself, or a teammate's swing
		var m := Simulation.current_move(op, rules.tuning)
		if m == null:
			continue

		var a := op.action_frame
		var arrives := m.startup
		if m.plunge_speed != 0:
			arrives = _slam_arrival(op, m, a, hb, rules.stage)
			if arrives < 0:
				continue

		# One chance per attack, on the frame it would press to parry. Asked before the boxes below
		# (both must pass, and neither has a side effect): on every other frame they are skipped.
		var press_at := maxi(skill[1], arrives - PARRY_LEAD)
		if a != press_at or press_at >= arrives:
			continue

		# Is the bot in the way? Judge where it could be by the time the attack arrives.
		var box := Simulation.move_hitbox(op, m)
		var pad := THREAT_PADDING + Fx.ONE if m.lunge_speed != 0 else THREAT_PADDING
		var bottom := hb.min_y if m.plunge_speed != 0 else box.min_y - pad
		var danger := FxRect.new(box.min_x - pad, bottom, box.max_x + pad, maxi(box.max_y + pad, hb.max_y))
		if not danger.overlaps(_reach(me, hb, arrives - a, rules.tuning)):
			continue
		if dodges_attack(state.frame - a, i, self_index, skill[2]):
			return true
	return false


## The hurtbox stretched sideways over where the fighter could be in `frames` frames.
static func _reach(me: Fighter, hb: FxRect, frames: int, t: FighterTuning) -> FxRect:
	var vx := me.vel_x
	if vx == 0 or frames <= 0:
		return hb
	var brake := t.ground_accel if me.grounded else t.air_accel
	var travel := absi(vx) * frames + Fx.div(Fx.mul(vx, vx), brake * 2)
	if vx > 0:
		return FxRect.new(hb.min_x, hb.min_y, hb.max_x + travel, hb.max_y)
	return FxRect.new(hb.min_x - travel, hb.min_y, hb.max_x, hb.max_y)


## When a ground slam on attack frame `a` will first come down to the height of the hurtbox, as an
## attack frame; -1 if it never will (C#'s SlamArrival returning false).
static func _slam_arrival(op: Fighter, m: MoveData, a: int, hb: FxRect, stage: StageDefinition) -> int:
	# It lands on the highest platform top under it.
	var land := stage.blast_zone.min_y
	for plat in stage.platforms:
		if op.pos_x >= plat.min_x and op.pos_x <= plat.max_x and plat.max_y <= op.pos_y and plat.max_y > land:
			land = plat.max_y
	if land + m.hitbox_bottom >= hb.max_y:
		return -1 # stops above the bot's head
	if maxi(op.pos_y - m.plunge_speed, land) + m.hitbox_top <= hb.min_y:
		return -1
	var start := maxi(a + 1, m.startup)
	var gap := op.pos_y + m.hitbox_bottom - hb.max_y
	var arrives := start if gap < 0 else start + Fx.floor_to_int(Fx.div(gap, m.plunge_speed))
	return arrives if arrives < m.startup + m.active else -1


## In the air, only attack if the jab's drift still ends over the main stage.
static func _safe_to_attack(me: Fighter, stage: FxRect, t: FighterTuning) -> bool:
	if me.grounded:
		return true
	var vx := me.vel_x
	var brake := Fx.div(Fx.mul(vx, absi(vx)), t.air_accel * 2)
	var end_x := me.pos_x + vx * t.moves.jab.total_frames() + brake
	return end_x >= stage.min_x + LANDING_MARGIN and end_x <= stage.max_x - LANDING_MARGIN


## Index of the platform the fighter is standing on, or -1. Platform 0 is the main stage.
static func _standing_on(me: Fighter, stage: StageDefinition) -> int:
	for i in stage.platforms.size():
		var p := stage.platforms[i]
		if me.pos_y == p.max_y and me.pos_x >= p.min_x and me.pos_x <= p.max_x:
			return i
	return -1


## The nearest black hole within its reach of the bot, whoever threw it and whether it is open yet or
## still flying (owner pass v2: a hole pulls everyone), or -1.
static func _pulling_hole(state: GameState, rules: MatchRules, self_index: int, live: PackedInt32Array) -> int:
	var me := state.fighters[self_index]
	var best := -1
	var best_dist := 0
	for i in live:
		var p := state.props[i]
		if p.kind != Weapons.PROP_SHOT or p.shot != Weapons.SHOT_HOLE:
			continue
		var row := WeaponTable.ROWS[Weapons.shot_row(p)]
		var d := absi(p.pos_x - me.pos_x)
		if d >= row[WeaponTable.C_REACH]:
			continue
		if best < 0 or d < best_dist:
			best = i
			best_dist = d
	return best


## The nearest fighter who is still in and isn't on the bot's team, or -1. A fighter hidden in a cloud is
## only seen from 2 m or nearer.
static func _nearest_opponent(state: GameState, self_index: int, rules: MatchRules, live: PackedInt32Array) -> int:
	var fighters := state.fighters
	var seen := (Weapons.HIDDEN_SEEN * Weapons.HIDDEN_SEEN) >> Fx.FRAC_BITS # Fx.mul
	var at_x := fighters[self_index].pos_x
	var at_y := fighters[self_index].pos_y
	var teams := rules.teams
	var my_team := teams[self_index] if self_index < teams.size() else 0 # rules.team_of
	var clouds: Array[Prop] = []
	var clouds_known := false
	var best := -1
	var best_dist := 0
	for i in fighters.size():
		var f := fighters[i]
		# Simulation.allies and Fighter.is_active, written out.
		if i == self_index or f.action == Fighter.Action.RESPAWNING or f.action == Fighter.Action.ELIMINATED:
			continue
		if my_team != 0 and i < teams.size() and teams[i] == my_team:
			continue
		var dx := f.pos_x - at_x
		var dy := f.pos_y - at_y
		var d := ((dx * dx) >> Fx.FRAC_BITS) + ((dy * dy) >> Fx.FRAC_BITS)
		if best >= 0 and d >= best_dist:
			continue # no nearer than the best so far: whether it is hidden doesn't matter
		if d > seen:
			if not clouds_known:
				for k in live: # Simulation.is_hidden's clouds, once a think and only if needed
					var q := state.props[k]
					if q.kind == Weapons.PROP_SHOT and q.shot == Weapons.SHOT_ZONE and WeaponTable.ROWS[Weapons.shot_row(q)][WeaponTable.C_HIDES] != 0:
						clouds.append(q)
				clouds_known = true
			if not clouds.is_empty() and Simulation.hidden_in(clouds, f, rules):
				continue # hidden in a cloud: seen only from 2 m or nearer
		best = i
		best_dist = d
	return best


## The slots of state.props in use (kind not PROP_NONE), in order.
static func _live_slots(props: Array[Prop]) -> PackedInt32Array:
	var live := PackedInt32Array()
	for i in props.size():
		if props[i].kind != Weapons.PROP_NONE:
			live.append(i)
	return live


static func _hesitates(frame: int, self_index: int, odds: int) -> bool:
	var roll := SimRandom.new(((frame & 0xFFFFFFFF) << 8) ^ (self_index & 0xFFFFFFFF) ^ HESITATE_SALT)
	return roll.chance(odds - 1, odds)


static func _picks_heavy(frame: int, self_index: int, odds: int) -> bool:
	var roll := SimRandom.new(((frame & 0xFFFFFFFF) << 8) ^ (self_index & 0xFFFFFFFF) ^ HEAVY_SALT)
	return roll.chance(1, odds)


## Dodges 1 attack in `odds`, rolled once per attack (keyed by when it started and who threw it).
static func dodges_attack(attack_start: int, attacker: int, self_index: int, odds: int) -> bool:
	var roll := SimRandom.new(((attack_start & 0xFFFFFFFF) << 16) ^ ((attacker & 0xFFFFFFFF) << 8)
		^ (self_index & 0xFFFFFFFF) ^ DODGE_SALT)
	return roll.chance(1, odds)
