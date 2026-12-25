extends TestCase
## The binary messages between players (NetProtocol), and a room's STATE frame (RoomSession).

## A STATE frame of arena protocol 5, as the server encodes it: two fighters and five props, with a
## value in every field that protocol added, and in the four bytes a fighter of protocol 13 (the
## special power). The same bytes, and the state they come from, are in
## tests/Rangbaazi.Relay.Tests/ArenaTests.cs (SharedFrame, SharedState): change both together.
const SHARED_FRAME := "02D2040000CE87000000FF02008001000000000001000001000000000000000000000000000000000000870000000000000302B40000C0FCFF00000200FF04000000005700000000000000000014003407CE037F0D494E00000008FF00C3050120000000020000000000002C01FF0300000000041B0C0000FCFF00000000002C010100000000000407040000030000000100FF0000000000000000045E0E000006000000000000580201FF0100000004200D0000F8FF0000000000F000000002000000"


func test_messages_round_trip() -> void:
	var m := NetProtocol.decode(NetProtocol.hello(-1234567890123456789))
	check_eq(m.get("kind"), NetProtocol.Kind.HELLO, "hello kind")
	check_eq(m.get("version"), NetProtocol.VERSION, "hello version")
	check_eq(m.get("fingerprint"), -1234567890123456789, "hello fingerprint")

	m = NetProtocol.decode(NetProtocol.input(12345, Buttons.LEFT | Buttons.HEAVY, 12343, -3))
	check_eq(m.get("frame"), 12345, "input frame")
	check_eq(m.get("buttons"), Buttons.LEFT | Buttons.HEAVY, "input buttons")
	check_eq(m.get("sender_frame"), 12343, "input sender frame")
	check_eq(m.get("advantage"), -3, "input advantage")

	m = NetProtocol.decode(NetProtocol.checksum(600, -42))
	check_eq(m.get("frame"), 600, "checksum frame")
	check_eq(m.get("value"), -42, "checksum value")

	check_eq(NetProtocol.decode(NetProtocol.bye(NetProtocol.Bye.REMATCH)).get("reason"), NetProtocol.Bye.REMATCH, "bye")
	check_eq(NetProtocol.decode(NetProtocol.ping(NetProtocol.Kind.PONG, 99)).get("stamp"), 99, "pong")


func test_garbage_is_rejected() -> void:
	check(NetProtocol.decode(PackedByteArray()).is_empty(), "empty")
	check(NetProtocol.decode(PackedByteArray([99, 1, 2])).is_empty(), "unknown kind")
	var hello := NetProtocol.hello(1)
	check(NetProtocol.decode(hello.slice(0, hello.size() - 1)).is_empty(), "truncated")
	hello.append(0)
	check(NetProtocol.decode(hello).is_empty(), "too long")
	check(NetProtocol.decode(NetProtocol.input(-1, 0, 0, 0)).is_empty(), "negative frame")
	check(NetProtocol.decode(NetProtocol.checksum(-5, 0)).is_empty(), "negative checksum frame")


func test_unknown_buttons_are_masked() -> void:
	var b := NetProtocol.input(1, 0, 0, 0)
	b.encode_u16(5, 0xFFFF)
	check_eq(NetProtocol.decode(b).get("buttons"), Buttons.KNOWN, "only known buttons survive")


func test_relay_url() -> void:
	var url := OnlineSession.relay_url_for_room("ab12")
	check(url.ends_with("/relay/room/AB12"), "room code upper-cased at the end of the URL: " + url)
	check(url.begins_with("ws://") or url.begins_with("wss://"), "a WebSocket URL: " + url)


func test_a_state_frame_of_protocol_5_is_read() -> void:
	check_eq(RoomSession.PROTOCOL_VERSION, 13, "the arena protocol version (10, owner pass v2: a prop's target and age, a fighter's two stuck bytes and burst count; 11, the 40 m big level; 12, 38 fighters and arenas and the new harsh arena; 13, the special powers' four bytes a fighter)")
	check_eq([RoomSession.FIGHTER_BYTES, RoomSession.PROP_BYTES], [41, 20], "a fighter's and a prop's bytes")
	var frame := SHARED_FRAME.hex_decode()
	check_eq(frame.size(), RoomSession.HEADER_BYTES + 2 * RoomSession.FIGHTER_BYTES + 1 + 5 * RoomSession.PROP_BYTES, "the frame's size")
	var state := GameState.new(2, 0)
	var mains := PackedInt32Array([0, 0])
	var statuses := PackedInt32Array([0, 0])
	if not check(RoomSession.decode_state(frame, state, mains, statuses), "the frame is read"):
		return
	check_eq(state.frame, 1234, "the frame number")
	check_eq(state.match_over, false, "not over")

	var a := state.fighters[0]
	check_eq([a.pos_x, a.pos_y, a.facing, a.grounded], [Fx.ratio(3, 2), 0, 1, true], "fighter 1")
	check_eq(mains[0], WeaponTable.BOW | Nicknames.MASTER, "a bow master")
	check_eq([statuses[0], a.slow_frames, a.dot_weapon, a.stun_weapon], [0, 0, 0, 0], "no statuses")

	var b := state.fighters[1]
	check_eq([b.pos_x, b.pos_y, b.facing, b.action, b.josh, b.hitstun_frames], [Fx.ratio(-13, 4), Fx.from_int(2), -1, Fighter.Action.STUNNED, 87, 20], "fighter 2")
	check_eq([b.weapon, b.weapon_supply], [WeaponTable.KATANA, 7], "a weapon above 15, which used to mean all-rounder")
	check_eq([b.last_hit_weapon, b.last_hit_sweet, b.hit_count], [WeaponTable.FREEZE_RAY, true, 3], "the last hit")
	check_eq(mains[1], Nicknames.ALL_ROUNDER, "no damage dealt: 127")
	check_eq(statuses[1], RoomSession.STATUS_SLOWED | RoomSession.STATUS_DOT | RoomSession.STATUS_MARKED, "the status bits")
	check_eq([b.slow_frames, b.root_frames, b.dot_frames, b.mark_frames, b.stun_immune], [1, 0, 1, 1, 0], "a bit sets its status's frames to 1")
	check_eq([b.dot_weapon, b.stun_weapon], [WeaponTable.VENOM_DART_LAUNCHER, WeaponTable.FREEZE_RAY], "the weapons of the poison and of the hold")
	check_eq([a.stuck_frames, a.stuck_weapon, a.stuck_to, b.stuck_frames], [0, 0, 0, 0], "nothing stuck")
	# Protocol 13, the special power: the grab's stage and the thrown flag, who holds whom, the
	# cooldown, and the grip, which is sent halved (389 frames come back as 390).
	check_eq([a.grab_phase, a.holding, a.held_by, a.power_cooldown, a.grip_frames, a.thrown_by], [Powers.PHASE_CARRY, 2, 0, Powers.COOLDOWN_FRAMES, 0, 0], "fighter 1 carries fighter 2")
	check_eq([b.grab_phase, b.holding, b.held_by, b.power_cooldown, b.grip_frames, b.thrown_by], [0, 0, 1, 0, 390, 1], "fighter 2 is in their hands, and flagged thrown")

	# The props in use, in the first slots: kind, weapon, shot, x, facing, timer, owner, supply, wear.
	var want := [
		[Weapons.PROP_BOX, WeaponTable.MATKA, WeaponTable.FLIGHT_NONE, 2, 0, 300, -1, 3, 0],
		[Weapons.PROP_SHOT, WeaponTable.LOTA, WeaponTable.FLIGHT_ZONE, -4, 0, 300, 1, 0, 0],
		[Weapons.PROP_SHOT, WeaponTable.BOW, WeaponTable.FLIGHT_ARROW, 3, -1, 0, 0, 0, 0],
		[Weapons.PROP_SHOT, WeaponTable.SONIC_SPEAKER, WeaponTable.FLIGHT_SPEAKER, 6, 0, 600, 1, -1, 1],
		[Weapons.PROP_SHOT, WeaponTable.MATKA, WeaponTable.FLIGHT_WALL, -8, 0, 240, 0, 0, 2],
	]
	for i in want.size():
		var p := state.props[i]
		check_eq([p.kind, p.weapon, p.shot, p.pos_x, p.vel_x, p.timer, p.owner, p.supply, p.ignore_fighter],
			[want[i][0], want[i][1], want[i][2], Fx.from_int(want[i][3]), want[i][4], want[i][5], want[i][6], want[i][7], want[i][8]], "prop %d" % i)
	for i in range(want.size(), state.props.size()):
		check_eq(state.props[i].kind, Weapons.PROP_NONE, "slot %d is empty" % i)


func test_the_stuck_bytes_are_read() -> void:
	# Owner pass v2, batch 4: bytes 34 (the weapon that has them stuck) and 35 (1 + who to).
	var frame := SHARED_FRAME.hex_decode()
	frame[RoomSession.HEADER_BYTES + 34] = WeaponTable.GLUE_GUN
	frame[RoomSession.HEADER_BYTES + 35] = 2
	var state := GameState.new(2, 0)
	var mains := PackedInt32Array([0, 0])
	var statuses := PackedInt32Array([0, 0])
	if not check(RoomSession.decode_state(frame, state, mains, statuses), "read"):
		return
	var a := state.fighters[0]
	check_eq([a.stuck_frames, a.stuck_weapon, a.stuck_to], [1, WeaponTable.GLUE_GUN, 2], "glued to fighter 2")
	frame[RoomSession.HEADER_BYTES + 35] = 3
	check(not RoomSession.decode_state(frame, state, mains, statuses), "stuck to a fighter who isn't there: refused")
	frame[RoomSession.HEADER_BYTES + 35] = 0
	frame[RoomSession.HEADER_BYTES + 34] = WeaponTable.COUNT
	check(not RoomSession.decode_state(frame, state, mains, statuses), "a weapon past the table: refused")


func test_the_grab_bytes_are_read_and_checked() -> void:
	# Special powers v1 (protocol 13): bytes 37 to 40 of a fighter.
	var grab := RoomSession.HEADER_BYTES + 37
	var state := GameState.new(2, 0)
	var mains := PackedInt32Array([0, 0])
	var statuses := PackedInt32Array([0, 0])
	var frame := SHARED_FRAME.hex_decode()
	# Every stage, with and without the thrown flag.
	for phase in Powers.PHASE_THROW + 1:
		for thrown: int in [0, RoomSession.GRAB_THROWN]:
			frame[grab] = phase | thrown
			check(RoomSession.decode_state(frame, state, mains, statuses), "stage %d is read" % phase)
			check_eq([state.fighters[0].grab_phase, state.fighters[0].thrown_by], [phase, 1 if thrown != 0 else 0], "stage %d, thrown %d" % [phase, thrown])
	frame[grab] = 5
	check(not RoomSession.decode_state(frame, state, mains, statuses), "a stage this game doesn't know: refused")
	frame[grab] = Powers.PHASE_CARRY
	# The link: 1 + who is in the hands, or minus (1 + who holds), never the fighter itself or one who isn't there.
	frame.encode_s8(grab + 1, -2)
	check(RoomSession.decode_state(frame, state, mains, statuses), "held by fighter 2")
	check_eq([state.fighters[0].holding, state.fighters[0].held_by], [0, 2], "the link below 0 is who holds them")
	for bad: int in [1, -1, 3, -3, 127, -128]:
		frame.encode_s8(grab + 1, bad)
		check(not RoomSession.decode_state(frame, state, mains, statuses), "a link of %d: refused" % bad)
	frame.encode_s8(grab + 1, 0)
	check(RoomSession.decode_state(frame, state, mains, statuses), "no link")
	check_eq([state.fighters[0].holding, state.fighters[0].held_by], [0, 0], "nobody in the hands")
	# The grip at its most with health off (90 + 300): 195 on the wire, 390 here.
	frame[grab + 3] = (Powers.GRIP_FRAMES + 300 + 1) / 2
	frame[grab + 2] = 255
	check(RoomSession.decode_state(frame, state, mains, statuses), "read")
	check_eq([state.fighters[0].grip_frames, state.fighters[0].power_cooldown], [390, 255], "the grip doubled, the cooldown as sent")
	# The two new actions are known ones.
	for action: int in [Fighter.Action.GRAB, Fighter.Action.HELD]:
		frame[RoomSession.HEADER_BYTES + 9] = action
		check(RoomSession.decode_state(frame, state, mains, statuses), "action %d is read" % action)
		check_eq(state.fighters[0].action, action, "and kept")
	frame[RoomSession.HEADER_BYTES + 9] = Fighter.Action.HELD + 1
	check(not RoomSession.decode_state(frame, state, mains, statuses), "an action past HELD: refused")


func test_a_room_works_each_fighters_power_out_from_its_id() -> void:
	check_eq(Array(RoomSession.powers_of(PackedStringArray(["veer", "shahn", "dewashish", "mix.shahn.simran.raj.veer.Tiny", "mix.veer.simran.raj.shahn.Big"]))),
		[Powers.PRESS, Powers.NONE, Powers.HAMMER, Powers.PRESS, Powers.NONE], "by the moves piece")
	for mode: String in [RoomSession.MODE_TIMED, RoomSession.MODE_ROYALE]:
		var s := _offline_session()
		s._on_text(JSON.stringify({"type": "start", "mode": mode, "lives": 3, "stage": "rooftops", "minutes": 10, "time_limit_frames": 0 if mode == RoomSession.MODE_ROYALE else 36000,
			"you": 1, "teams": 0, "size": "big" if mode == RoomSession.MODE_ROYALE else "normal", "out": [],
			"fighters": [{"id": 0, "name": "A", "cpu": false, "character": "shahn", "team": 0}, {"id": 1, "name": "B", "cpu": false, "character": "dewashish", "team": 0},
				{"id": 2, "name": "C", "cpu": true, "character": "mix.shahn.simran.raj.veer.Tiny", "team": 0}]}))
		if not check(s.phase == RoomSession.Phase.PLAYING and s.rules != null, "%s: the match starts" % mode):
			continue
		check_eq([s.rules.power_of(0), s.rules.power_of(1), s.rules.power_of(2)], [Powers.NONE, Powers.HAMMER, Powers.PRESS], "%s: the rules carry the powers" % mode)
		check(s.rules.has_powers(), "%s: and say so" % mode)


func test_the_burst_count_and_a_prop_age_are_read() -> void:
	# Owner pass v2: byte 36 of a fighter (the shots of the move so far: how far the Pichkari's stream
	# has grown) and bytes 18-19 of a prop (its age: how big the Chicken has grown, a mine's blink).
	var frame := SHARED_FRAME.hex_decode()
	frame[RoomSession.HEADER_BYTES + RoomSession.FIGHTER_BYTES + 36] = 4
	frame.encode_u16(RoomSession.HEADER_BYTES + 2 * RoomSession.FIGHTER_BYTES + 1 + 18, 300)
	var state := GameState.new(2, 0)
	var mains := PackedInt32Array([0, 0])
	var statuses := PackedInt32Array([0, 0])
	if not check(RoomSession.decode_state(frame, state, mains, statuses), "read"):
		return
	check_eq([state.fighters[0].burst_shots, state.fighters[1].burst_shots], [0, 4], "the burst counts")
	check_eq([state.props[0].age, state.props[1].age], [300, 0], "the props' ages")


func test_every_status_bit_and_a_short_frame() -> void:
	var frame := SHARED_FRAME.hex_decode()
	var bits := RoomSession.HEADER_BYTES + 31
	var fields := ["slow_frames", "root_frames", "dot_frames", "mark_frames", "stun_immune"]
	var flags := [RoomSession.STATUS_SLOWED, RoomSession.STATUS_ROOTED, RoomSession.STATUS_DOT, RoomSession.STATUS_MARKED, RoomSession.STATUS_STUN_IMMUNE]
	check_eq(flags, [1, 2, 4, 8, 16], "the status bits")
	check_eq([RoomSession.STATUS_HIDDEN, RoomSession.STATUS_GUARDING, RoomSession.STATUS_BUCKET], [32, 64, 128], "hidden, guarding and the bucket")
	for k in fields.size():
		frame[bits] = flags[k]
		var state := GameState.new(2, 0)
		var mains := PackedInt32Array([0, 0])
		var statuses := PackedInt32Array([0, 0])
		check(RoomSession.decode_state(frame, state, mains, statuses), "read")
		for j in fields.size():
			check_eq(state.fighters[0].get(fields[j]), 1 if j == k else 0, "bit %d sets only %s" % [flags[k], fields[k]])
		check_eq(statuses[0], flags[k], "the bits as sent")
	frame[bits] = 127
	var all := GameState.new(2, 0)
	var all_statuses := PackedInt32Array([0, 0])
	check(RoomSession.decode_state(frame, all, PackedInt32Array([0, 0]), all_statuses), "read")
	check_eq(all_statuses[0], 127, "hidden and guarding are kept for the drawing code")
	check_eq(all.fighters[0].bucket_frames, 0, "no bucket under 128")
	frame[bits] = RoomSession.STATUS_BUCKET
	var bucketed := GameState.new(2, 0)
	check(RoomSession.decode_state(frame, bucketed, PackedInt32Array([0, 0]), PackedInt32Array([0, 0])), "read")
	check_eq([bucketed.fighters[0].bucket_frames, bucketed.fighters[0].slow_frames, bucketed.fighters[0].stun_immune], [1, 0, 0],
		"bit 128 sets only the bucket (fun pass v1)")

	# Too short, or for another number of fighters: refused, and nothing is half-written.
	var state := GameState.new(2, 0)
	check(not RoomSession.decode_state(frame.slice(0, RoomSession.HEADER_BYTES + 40), state, PackedInt32Array([0, 0]), PackedInt32Array([0, 0])), "a cut frame")
	check_eq(state.frame, 0, "a refused frame changes nothing")
	check(not RoomSession.decode_state(frame, GameState.new(3, 0), PackedInt32Array([0, 0, 0]), PackedInt32Array([0, 0, 0])), "another fighter count")


## A session that never dials, fed the server's TEXT messages directly.
func _offline_session() -> RoomSession:
	return RoomSession.new("TEST", true, 10, "Ravi", "shahn", false)


func test_lobby_and_start_carry_teams_and_left() -> void:
	var s := _offline_session()
	s._on_text(JSON.stringify({"type": "lobby", "protocol": RoomSession.PROTOCOL_VERSION, "room": "TEST", "phase": "lobby", "minutes": 10, "stage": "rooftops",
		"you": 1, "host": 0, "max": 15, "teams": 2, "players": [
			{"id": 0, "name": "Ravi", "cpu": false, "character": "shahn", "team": 1, "left": false},
			{"id": 1, "name": "Neha", "cpu": false, "character": "akmal", "team": 2, "left": false},
			{"id": 2, "name": "CPU 1", "cpu": true, "character": "faiz", "team": 1, "left": false},
			{"id": 3, "name": "CPU 2", "cpu": true, "character": "maaz", "team": 2, "left": false}]}))
	check_eq(s.phase, RoomSession.Phase.LOBBY, "in the lobby")
	check_eq(s.team_count, 2, "two teams")
	check_eq(s.my_team(), 2, "my team")
	check_eq(s.team_sizes()[1], 2, "team 1's size")
	check_eq(s.team_people()[2], 1, "people on team 2")
	check_eq(RoomSession.teams_needed(8), 2, "8 need 2 teams")
	check_eq(RoomSession.teams_needed(9), 3, "9 need 3")
	check_eq(RoomSession.teams_needed(13), 4, "13 need 4")

	s._on_text(JSON.stringify({"type": "start", "stage": "rooftops", "minutes": 10, "time_limit_frames": 36000, "you": 1,
		"teams": 2, "fighters": [
			{"id": 0, "name": "Ravi", "cpu": false, "character": "shahn", "team": 1},
			{"id": 1, "name": "Neha", "cpu": false, "character": "akmal", "team": 2},
			{"id": 2, "name": "CPU 1", "cpu": true, "character": "faiz", "team": 1},
			{"id": 3, "name": "CPU 2", "cpu": true, "character": "maaz", "team": 2}]}))
	check_eq(s.phase, RoomSession.Phase.PLAYING, "playing")
	check(s.rules.has_teams(), "the rules have the teams")
	check_eq([s.rules.team_of(0), s.rules.team_of(1), s.rules.team_of(2), s.rules.team_of(3)], [1, 2, 1, 2], "each fighter's team")
	check(not Simulation.allies(s.rules, 0, 1), "host and guest on different teams")
	check(not s.fighter_left(0), "nobody has left yet")

	# The host leaves mid-match: the lobby marks them, and the session finds their fighter.
	s._on_text(JSON.stringify({"type": "lobby", "protocol": RoomSession.PROTOCOL_VERSION, "room": "TEST", "phase": "playing", "minutes": 10, "stage": "rooftops",
		"you": 1, "host": 1, "max": 15, "teams": 2, "players": [
			{"id": 0, "name": "Ravi", "cpu": false, "character": "shahn", "team": 1, "left": true},
			{"id": 1, "name": "Neha", "cpu": false, "character": "akmal", "team": 2, "left": false},
			{"id": 2, "name": "CPU 1", "cpu": true, "character": "faiz", "team": 1, "left": false},
			{"id": 3, "name": "CPU 2", "cpu": true, "character": "maaz", "team": 2, "left": false}]}))
	check(s.fighter_left(0), "the leaver's fighter")
	check(not s.fighter_left(1), "not the guest's")
	check_eq(s.phase, RoomSession.Phase.PLAYING, "still playing")


func test_a_start_from_an_older_server_is_a_free_for_all() -> void:
	var s := _offline_session()
	s._on_text(JSON.stringify({"type": "lobby", "protocol": RoomSession.PROTOCOL_VERSION, "room": "TEST", "phase": "lobby", "minutes": 10, "stage": "rooftops",
		"you": 0, "host": 0, "max": 15, "players": [{"id": 0, "name": "Ravi", "cpu": false, "character": "shahn"}]}))
	check_eq(s.team_count, 0, "no teams field: a free-for-all")
	check_eq(s.my_team(), 0, "no team")
	s._on_text(JSON.stringify({"type": "start", "stage": "rooftops", "minutes": 10, "time_limit_frames": 36000, "you": 0,
		"fighters": [{"id": 0, "name": "Ravi", "cpu": false, "character": "shahn"}, {"id": 5, "name": "CPU 1", "cpu": true, "character": "faiz"}]}))
	check_eq(s.phase, RoomSession.Phase.PLAYING, "playing")
	check(not s.rules.has_teams(), "no teams in the rules")
	check_eq(s.fighter_teams, PackedInt32Array([0, 0]), "team 0 each")
	check_eq(s.rules.stage.size, StageDefinition.SIZE_NORMAL, "no size field: the normal level")
	check(s.rules.stage == StageDefinition.rooftops(), "the normal Rookie Rooftops")


## Rooms v1, 5.3: "size" in start picks the level; an unknown size means this game is out of date.
func test_the_start_size_picks_the_level() -> void:
	var fighters := []
	for i in 9:
		fighters.append({"id": i, "name": "CPU %d" % i, "cpu": i > 0, "character": "shahn", "team": 1 + i % 3})
	var s := _offline_session()
	s._on_text(JSON.stringify({"type": "start", "stage": "shubham", "minutes": 10, "time_limit_frames": 36000, "you": 0,
		"teams": 3, "size": "big", "fighters": fighters}))
	check_eq(s.phase, RoomSession.Phase.PLAYING, "playing")
	check_eq(s.rules.stage.size, StageDefinition.SIZE_BIG, "the big level")
	check(s.rules.stage == StageDefinition.by_id("shubham", StageDefinition.SIZE_BIG), "Gully Stadium's big level")
	check_eq(s.rules.stage.spawn_x.size(), 15, "15 spawn points")
	check_eq(s.rules.stage.platforms[0].max_x, Fx.from_int(20), "the 40 m floor")

	var normal := _offline_session()
	normal._on_text(JSON.stringify({"type": "start", "stage": "shubham", "minutes": 10, "time_limit_frames": 36000, "you": 0,
		"teams": 0, "size": "normal", "fighters": fighters.slice(0, 8)}))
	check_eq(normal.rules.stage.size, StageDefinition.SIZE_NORMAL, "size normal")
	check_eq(StageDefinition.size_for(8), StageDefinition.SIZE_NORMAL, "8 play the normal level")
	check_eq(StageDefinition.size_for(9), StageDefinition.SIZE_BIG, "9 the big one")

	var future := _offline_session()
	future._on_text(JSON.stringify({"type": "start", "stage": "shubham", "minutes": 10, "time_limit_frames": 36000, "you": 0,
		"teams": 0, "size": "huge", "fighters": fighters}))
	check_eq(future.phase, RoomSession.Phase.ENDED, "an unknown size ends the session")
	check_eq(future.end_message, "This game is too old for the room: update it.", "and says to update")


# ---- battle royale in rooms (battle-royale-v1.md, section 2) ----

## The TEXT a server sends for a room of `n` in battle royale, with `more` on top.
func _royale_text(type: String, n: int, more := {}) -> String:
	var members := []
	for i in n:
		members.append({"id": i, "name": "P%d" % i, "cpu": i > 0, "character": "shahn", "team": 0, "left": false})
	var msg := {"type": type, "mode": "royale", "lives": 2, "minutes": 10, "stage": "rooftops", "teams": 0, "you": 0}
	if type == "lobby":
		msg.merge({"protocol": RoomSession.PROTOCOL_VERSION, "room": "TEST", "phase": "lobby", "host": 0, "max": 15, "players": members})
	else:
		msg.merge({"time_limit_frames": 0, "size": "big", "fighters": members, "out": []})
	msg.merge(more, true)
	return JSON.stringify(msg)


func test_a_room_is_timed_until_the_server_says_royale() -> void:
	var s := _offline_session()
	check_eq([s.mode, s.lives, s.is_royale()], ["timed", 3, false], "a new room")
	s._on_text(_royale_text("lobby", 2))
	check_eq([s.mode, s.lives, s.is_royale()], ["royale", 2, true], "the host picked battle royale")
	s._on_text(_royale_text("lobby", 2, {"mode": "timed", "lives": 9}))
	check_eq([s.mode, s.lives, s.is_royale()], ["timed", 5, false], "and back; lives kept to the slider's range")
	for code in ["update_needed", "players_needed"]:
		s._on_text(JSON.stringify({"type": "error", "code": code, "message": code}))
		check_eq([s.phase, s.current_notice()], [RoomSession.Phase.LOBBY, code], "%s is a notice" % code)


func test_a_royale_start_builds_the_royale_rules() -> void:
	var s := _offline_session()
	s._on_text(_royale_text("start", 4))
	check_eq(s.phase, RoomSession.Phase.PLAYING, "playing")
	check(Standings.is_royale(s.rules), "a stock match with a ring")
	# Every fighter's power is given (none here), as the server gives its own sim (special powers v1).
	check_eq(s.rules.fingerprint(), MatchRules.battle_royale(StageDefinition.by_id("rooftops", StageDefinition.SIZE_BIG), 2, PackedInt32Array(), PackedInt32Array(),
		PackedInt32Array([Powers.NONE, Powers.NONE, Powers.NONE, Powers.NONE])).fingerprint(), "the same rules as the sim's own factory, on the big level")
	check(not s.rules.has_powers(), "nobody here has a power")
	check_eq(s.state.fighters.map(func(f: Fighter) -> int: return f.stocks), [2, 2, 2, 2], "everyone starts with the room's lives")
	check_eq(s.frames_left, 0, "no clock")

	# A server that shortens the matches (ARENA_MATCH_SECONDS) says how its ring runs.
	s._on_text(_royale_text("start", 4, {"ring_hold_frames": 490, "ring_close_frames": 1472, "ring_end_hold_frames": 218, "ring_end_close_frames": 220}))
	check_eq(Simulation.ring_half(s.rules, 490), s.rules.stage.blast_zone.max_x, "open until its hold ends")
	check_eq(Simulation.ring_half(s.rules, 490 + 1472), 6 * Fx.ONE, "then at its smallest")
	check_eq(Simulation.ring_half(s.rules, 2400), 0, "and gone at the 40 seconds")

	# Teams, as in a timed room; and a timed start after a royale is a timed match again.
	var teamed := _offline_session()
	teamed._on_text(_royale_text("start", 2, {"teams": 2, "fighters": [{"id": 0, "team": 1}, {"id": 1, "team": 2}]}))
	check_eq([teamed.rules.team_of(0), teamed.rules.team_of(1)], [1, 2], "the teams are in the rules")
	s._on_text(_royale_text("start", 4, {"mode": "timed", "time_limit_frames": 36000, "size": "normal"}))
	check(not Standings.is_royale(s.rules), "timed again")
	check_eq([s.rules.time_limit_frames, s.frames_left, s.state.fighters[0].stocks], [36000, 36000, 0], "with its clock and no lives")

	var future := _offline_session()
	future._on_text(_royale_text("start", 2, {"mode": "capture"}))
	check_eq([future.phase, future.end_code], [RoomSession.Phase.ENDED, "old_client"], "a mode this game doesn't know: update it")


func test_lives_follow_the_falls_in_every_state_frame() -> void:
	var s := _offline_session()
	s._on_text(_royale_text("start", 2))
	var frame := SHARED_FRAME.hex_decode()
	for falls: int in [1, 0, 2, 7]: # the first frame a late joiner gets may already have falls in it
		frame.encode_u16(RoomSession.HEADER_BYTES + 18, falls)
		s._apply(frame)
		check_eq(s.state.fighters[0].falls, falls, "falls")
		check_eq(s.state.fighters[0].stocks, maxi(0, 2 - falls), "%d falls of 2 lives" % falls)


## The server sends nothing after the frame that ends a match, so a buffer that has run dry must not
## wait for more than that.
func test_the_last_frames_of_a_match_are_shown_after_a_stall() -> void:
	var s := _offline_session()
	s._on_text(_royale_text("start", 2))
	var frame := SHARED_FRAME.hex_decode()
	frame[9] = frame[9] & 0xFE
	for n in 2:
		frame.encode_u32(1, 100 + n)
		s._buffer.append(frame.duplicate())
	s._play_buffer()
	check_eq(s.state.frame, 0, "mid-match it waits for three")
	frame.encode_u32(1, 102)
	frame[9] = frame[9] | 1
	s._buffer = [s._buffer[1], frame]
	for n in 2:
		s._play_buffer()
	check_eq([s.state.frame, s.state.match_over], [102, true], "two frames left, the second ending the match: both shown")
	for n in 5:
		s._play_buffer()
	check_eq(s.state.frame, 102, "then it stays on the last")


func test_the_out_order_comes_from_the_server_and_ends_with_the_match() -> void:
	var s := _offline_session()
	s._on_text(_royale_text("lobby", 5))
	s._on_text(JSON.stringify({"type": "out", "order": [1]}))
	check_eq(s.out_order.size(), 0, "nothing in the lobby")
	s._on_text(_royale_text("start", 5, {"out": [4, 0]}))
	check_eq(Array(s.out_order), [4, 0], "someone joining mid-match gets the order so far")
	s._on_text(JSON.stringify({"type": "out", "order": [4, 0, 2]}))
	check_eq(Array(s.out_order), [4, 0, 2], "the whole list each time")
	s._on_text(JSON.stringify({"type": "out", "order": [4, 0, 2, 2, 99, -1, "x"]}))
	check_eq(Array(s.out_order), [4, 0, 2], "only this match's fighters, once each")
	s._on_text(_royale_text("start", 5))
	check_eq(s.out_order.size(), 0, "a new match starts with nobody out")
	s._on_text(JSON.stringify({"type": "out", "order": [3]}))
	s._on_text(_royale_text("lobby", 5))
	check_eq(s.out_order.size(), 0, "and the lobby forgets it")


func test_team_full_and_teams_needed_are_notices_that_keep_the_session() -> void:
	var s := _offline_session()
	s._on_text(JSON.stringify({"type": "lobby", "protocol": RoomSession.PROTOCOL_VERSION, "room": "TEST", "phase": "lobby", "minutes": 10, "stage": "rooftops",
		"you": 0, "host": 0, "max": 15, "teams": 2, "players": []}))
	for code in ["team_full", "teams_needed", "not_allowed"]:
		s._on_text(JSON.stringify({"type": "error", "code": code, "message": "That team is full."}))
		check_eq(s.phase, RoomSession.Phase.LOBBY, "%s keeps the session" % code)
	check_eq(s.current_notice(), "That team is full.", "the notice shows")
	s._on_text(JSON.stringify({"type": "error", "code": "old_client", "message": "Out of date."}))
	check_eq(s.phase, RoomSession.Phase.ENDED, "old_client ends it")
	check_eq(s.end_code, "old_client", "with its code")


## A server from before protocol 5 sends no "protocol" in its lobby, and STATE frames in its own
## layout (31 bytes a fighter, 12 a prop) that this game used to misread until the view crashed.
func test_an_older_server_ends_the_session_instead_of_crashing() -> void:
	var s := _offline_session()
	s._on_text(JSON.stringify({"type": "lobby", "room": "TEST", "phase": "lobby", "minutes": 10, "stage": "rooftops",
		"you": 0, "host": 0, "max": 15, "players": [{"id": 0, "name": "Ravi", "cpu": false, "character": "shahn"}]}))
	check_eq(s.phase, RoomSession.Phase.ENDED, "no protocol in the lobby: the session ends")
	check_eq([s.end_code, s.end_message], ["old_server", RoomSession.OLD_SERVER], "saying the server isn't updated yet")
	check(MenuScreen.error_actions("old_server", "K7QPM", false).size() >= 2, "with a next step")
	var older := _offline_session()
	older._on_text(JSON.stringify({"type": "lobby", "protocol": 4, "room": "TEST", "phase": "lobby", "minutes": 10,
		"stage": "rooftops", "you": 0, "host": 0, "max": 15, "players": []}))
	check_eq(older.end_code, "old_server", "protocol 4 too")

	# Frames this game can't read are dropped whole, and a second of them ends the match.
	var good := SHARED_FRAME.hex_decode()
	check(RoomSession.frame_ok(good, 2, GameState.new(2, 0).props.size()), "the shared frame is fine")
	var old_layout := PackedByteArray()
	old_layout.resize(RoomSession.HEADER_BYTES + 31 * 2 + 1 + 12 * 2)
	old_layout[0] = RoomSession.STATE
	old_layout[11] = 2
	old_layout[RoomSession.HEADER_BYTES + 31 * 2] = 2
	var broken := []
	for field: Array in [[RoomSession.HEADER_BYTES + 9, 200], [RoomSession.HEADER_BYTES + 10, 255],
			[RoomSession.HEADER_BYTES + 26, 240], [RoomSession.HEADER_BYTES + 32, 149], [10, 7]]:
		var f := good.duplicate()
		f[field[0]] = field[1]
		broken.append(f)
	var longer := good.duplicate()
	longer.append(0)
	broken.append(longer)
	for i in broken.size():
		var state := GameState.new(2, 0)
		check(not RoomSession.decode_state(broken[i], state, PackedInt32Array([0, 0]), PackedInt32Array([0, 0])), "bad frame %d refused" % i)
		check_eq([state.frame, state.fighters[0].pos_x], [0, 0], "and nothing written")
	check(not RoomSession.decode_state(old_layout, GameState.new(2, 0), PackedInt32Array([0, 0]), PackedInt32Array([0, 0])), "the old layout refused")

	var playing := _offline_session()
	playing._on_text(JSON.stringify({"type": "start", "stage": "rooftops", "minutes": 10, "time_limit_frames": 36000, "you": 0,
		"fighters": [{"id": 0, "name": "Ravi", "cpu": false, "character": "shahn"}, {"id": 1, "name": "CPU 1", "cpu": true, "character": "faiz"}]}))
	playing._apply(good)
	check_eq(playing.state.frame, 1234, "a good frame is shown")
	for i in RoomSession.BAD_FRAMES_LIMIT - 1:
		playing._apply(old_layout)
	check_eq(playing.phase, RoomSession.Phase.PLAYING, "a few bad frames are only dropped")
	check_eq(playing.state.frame, 1234, "the last good frame stays")
	playing._apply(old_layout)
	check_eq([playing.phase, playing.end_code], [RoomSession.Phase.ENDED, "old_server"], "a second of them ends the match")


## Godot's socket can drop the refusal's text and keep only the close: the close names the code.
func test_a_refusal_close_names_its_code() -> void:
	check_eq(RoomSession.refusal_code(4000, "old_client"), "old_client", "old_client by its reason")
	check_eq(RoomSession.refusal_code(4000, "old client"), "old_client", "an older relay's reason")
	check_eq(RoomSession.refusal_code(4001, "full"), "full", "full")
	check_eq(RoomSession.refusal_code(4002, "server busy"), "busy", "busy by its status")
	check_eq(RoomSession.refusal_code(4004, "taken"), "taken", "taken")
	check_eq(RoomSession.refusal_code(4005, ""), "no_room", "no_room by its status alone")
	check_eq(RoomSession.refusal_code(4000, "bad room code"), "", "a bad code is no refusal of this game")
	check_eq(RoomSession.refusal_code(1000, "bye"), "", "a normal close")
	check_eq(RoomSession.refusal_code(-1, ""), "", "a lost connection")
	for code: String in RoomSession.REFUSALS:
		check(MenuScreen.error_actions(code, "K7QPM", false).size() >= 2, "%s has a next step" % code)
	check_eq(OnlineSession.closed_message(4001, "K7QPM"), "Room K7QPM already has two players. Try another code.", "a full duel")
	check_eq(OnlineSession.closed_message(1006, "K7QPM"), "", "a lost duel is no refusal")
