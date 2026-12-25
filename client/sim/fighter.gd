class_name Fighter
extends RefCounted
## One fighter's rollback state (Fighter.cs). Plain ints and bools; positions and velocities are
## Fix (see Fx). New fields must be added to copy_from() and add_to(), in the same order as the
## C# reference, or the golden traces and the online checksum stop matching.

## GRAB and HELD (special powers v1) come last, so the older numbers keep their values: GRAB is a
## strongman's grab (grab_phase says which stage), HELD a fighter in a strongman's hands.
enum Action { IDLE, ATTACK, DODGE, HITSTUN, STUNNED, RESPAWNING, ELIMINATED, GRAB, HELD }

var pos_x := 0           # feet, y up
var pos_y := 0
var vel_x := 0
var vel_y := 0
var facing := 1          # +1 right, -1 left
var grounded := false
var air_jumps_left := 0
var josh := 0            # knockback percent, 0..300 (GDD B2)
var stocks := 0
var action: int = Action.IDLE
var move: int = MoveData.Id.NONE   # the move being performed while action is ATTACK
var action_frame := 0    # frames since the current action started
var hitstun_frames := 0  # frames left in HITSTUN or STUNNED
var attack_connected := false
var previous_buttons := 0
var hit_stop := 0        # frames left frozen in hit-stop
var frozen_by_hit := false
var dodge_cooldown := 0
var air_dodge_used := false
var recovery_used := false
var guts_used := false
var guts_timer := 0
var armor_frames := 0
var kos := 0             # ring-outs credited to this fighter (the timed match's score)
var falls := 0           # times this fighter has left the blast zone
var last_hit_by := 0     # 1 + index of the fighter who hit this one last, or 0
var last_hit_timer := 0  # frames left in which a ring-out still credits last_hit_by
var shield := 0          # hidden second wind: damage absorbed before Josh rises (never shown)
var weapon := 0          # the weapon in hand (Weapons), kept when hit
var weapon_supply := 0   # its ammo or durability
var burst_shots := 0     # shots fired in this hold of a repeating weapon (its spread pattern)
var streak := 0          # hits in a row on one target, for a weapon whose sweet spot is a streak
var streak_target := 0   # 1 + the fighter the streak is on, or 0
var flurry_next: int = MoveData.Id.NONE # the second hit of a fist flurry, queued; or NONE
var last_hit_weapon := 0 # the weapon the last hit taken came from (0: fists or a hazard)
var last_hit_sweet := false # that hit was a sweet spot
var hit_count := 0       # goes up on every hit taken, so a renderer can tell a new hit
# Statuses (combat spec v0.4, section 3.1). In the state and on the wire from batch 1; they stay 0
# until batch 3 gives them behaviour. Cleared on a spawn and on a KO.
var slow_frames := 0     # frames of slow left; also the chill that builds towards a freeze
var root_frames := 0     # frames rooted
var dot_frames := 0      # frames of poison or burn left
var dot_by := 0          # 1 + the fighter credited with it, or 0
var dot_weapon := 0      # the weapon id it is recorded under
var mark_frames := 0     # frames marked
var stun_immune := 0     # frames in which a stun, slip, root or freeze can't take hold
var stun_weapon := 0     # the weapon whose hold (root, stun, slip, freeze) the fighter is in now, or 0
var bucket_frames := 0   # frames left with a bucket over the head (the Balti)
var bucket_by := 0       # 1 + who put it on, or 0
# Stuck to someone or something (owner pass v2, batch 4): frames left (above 0), or, below 0, frames
# left in which nothing can stick (counting up to 0); the weapon that stuck them (its row's effect
# says how: tie the Badminton shuttle, glue the Glue Gun, or the Bowling Ball's ride); and what to:
# 1 + the fighter they are glued to (or who tied them), or -(1 + the prop slot) of the ball they ride, or 0.
var stuck_frames := 0
var stuck_weapon := 0
var stuck_to := 0
# The special power (docs/design/special-powers-v1.md, section 1.8): a strongman's grab, lift, carry
# and throw. Cleared on a spawn and on a KO; a pair's links are also cleared by Simulation._grabs.
var power_cooldown := 0  # frames until the power can be used again
var grab_phase := 0      # Powers.PHASE_*: 0 none, 1 reach, 2 lift, 3 carry, 4 throw (while the action is GRAB)
var holding := 0         # 1 + the fighter in this one's hands, or 0
var held_by := 0         # 1 + the fighter holding this one, or 0
var grip_frames := 0     # on the held fighter: frames left before they break free
var grab_immune := 0     # frames in which this fighter cannot be grabbed
var thrown_by := 0       # 1 + who threw them, while the throw's hitstun lasts; 0 after, or on any other hit


func is_active() -> bool:
	return action != Action.RESPAWNING and action != Action.ELIMINATED


func copy_from(o: Fighter) -> void:
	pos_x = o.pos_x
	pos_y = o.pos_y
	vel_x = o.vel_x
	vel_y = o.vel_y
	facing = o.facing
	grounded = o.grounded
	air_jumps_left = o.air_jumps_left
	josh = o.josh
	stocks = o.stocks
	action = o.action
	move = o.move
	action_frame = o.action_frame
	hitstun_frames = o.hitstun_frames
	attack_connected = o.attack_connected
	previous_buttons = o.previous_buttons
	hit_stop = o.hit_stop
	frozen_by_hit = o.frozen_by_hit
	dodge_cooldown = o.dodge_cooldown
	air_dodge_used = o.air_dodge_used
	recovery_used = o.recovery_used
	guts_used = o.guts_used
	guts_timer = o.guts_timer
	armor_frames = o.armor_frames
	kos = o.kos
	falls = o.falls
	last_hit_by = o.last_hit_by
	last_hit_timer = o.last_hit_timer
	shield = o.shield
	weapon = o.weapon
	weapon_supply = o.weapon_supply
	burst_shots = o.burst_shots
	streak = o.streak
	streak_target = o.streak_target
	flurry_next = o.flurry_next
	last_hit_weapon = o.last_hit_weapon
	last_hit_sweet = o.last_hit_sweet
	hit_count = o.hit_count
	slow_frames = o.slow_frames
	root_frames = o.root_frames
	dot_frames = o.dot_frames
	dot_by = o.dot_by
	dot_weapon = o.dot_weapon
	mark_frames = o.mark_frames
	stun_immune = o.stun_immune
	stun_weapon = o.stun_weapon
	bucket_frames = o.bucket_frames
	bucket_by = o.bucket_by
	stuck_frames = o.stuck_frames
	stuck_weapon = o.stuck_weapon
	stuck_to = o.stuck_to
	power_cooldown = o.power_cooldown
	grab_phase = o.grab_phase
	holding = o.holding
	held_by = o.held_by
	grip_frames = o.grip_frames
	grab_immune = o.grab_immune
	thrown_by = o.thrown_by


## Clears every status: on a spawn, and when the fighter is knocked out.
func clear_statuses() -> void:
	slow_frames = 0
	root_frames = 0
	dot_frames = 0
	dot_by = 0
	dot_weapon = 0
	mark_frames = 0
	stun_immune = 0
	stun_weapon = 0
	bucket_frames = 0
	bucket_by = 0
	stuck_frames = 0
	stuck_weapon = 0
	stuck_to = 0
	power_cooldown = 0
	grab_phase = 0
	holding = 0
	held_by = 0
	grip_frames = 0
	grab_immune = 0
	thrown_by = 0


func add_to(h: StateHasher) -> void:
	h.add_u64(pos_x)
	h.add_u64(pos_y)
	h.add_u64(vel_x)
	h.add_u64(vel_y)
	h.add_int(facing)
	h.add_bool(grounded)
	h.add_int(air_jumps_left)
	h.add_int(josh)
	h.add_int(stocks)
	h.add_int(action)
	h.add_int(move)
	h.add_int(action_frame)
	h.add_int(hitstun_frames)
	h.add_bool(attack_connected)
	h.add_int(previous_buttons)
	h.add_int(hit_stop)
	h.add_bool(frozen_by_hit)
	h.add_int(dodge_cooldown)
	h.add_bool(air_dodge_used)
	h.add_bool(recovery_used)
	h.add_bool(guts_used)
	h.add_int(guts_timer)
	h.add_int(armor_frames)
	h.add_int(kos)
	h.add_int(falls)
	h.add_int(last_hit_by)
	h.add_int(last_hit_timer)
	h.add_int(shield)
	h.add_int(weapon)
	h.add_int(weapon_supply)
	h.add_int(burst_shots)
	h.add_int(streak)
	h.add_int(streak_target)
	h.add_int(flurry_next)
	h.add_int(last_hit_weapon)
	h.add_bool(last_hit_sweet)
	h.add_int(hit_count)
	h.add_int(slow_frames)
	h.add_int(root_frames)
	h.add_int(dot_frames)
	h.add_int(dot_by)
	h.add_int(dot_weapon)
	h.add_int(mark_frames)
	h.add_int(stun_immune)
	h.add_int(stun_weapon)
	h.add_int(bucket_frames)
	h.add_int(bucket_by)
	h.add_int(stuck_frames)
	h.add_int(stuck_weapon)
	h.add_int(stuck_to)
	h.add_int(power_cooldown)
	h.add_int(grab_phase)
	h.add_int(holding)
	h.add_int(held_by)
	h.add_int(grip_frames)
	h.add_int(grab_immune)
	h.add_int(thrown_by)
