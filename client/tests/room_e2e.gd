extends SceneTree
## End-to-end check of rooms of up to 15 (the server runs the match) against a real server:
##   dotnet run --project server/Rangbaazi.Relay
##   godot --headless --path client -s res://tests/room_e2e.gd -- --relay ws://127.0.0.1:8080
## A host and a guest RoomSession join one room; the host checks the 10-15 minute limit, adds 3
## CPUs and starts. Then, in real time (60 ticks a second): the guest holds right and must move
## right, both must see the same 5 fighters and frames from the server, the guest's auto play must
## press buttons and attack over ten seconds, a quick-chat line must
## reach the host, the host's Veer must walk up to someone and grab them (special powers v1: the
## grab and the throw are read from the guest's frames), and the host ends the match, which must bring both back to the lobby.
## Exit code 0 = pass.

const TIMEOUT_MS := 100_000 # the grab step alone may take 30 s


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var room := "RE%04d" % rng.randi_range(0, 9999)
	var host := RoomSession.new(room, true, 10, "Host", "veer") # a strongman: the grab step below
	var grab_ticks := 0
	var caught := -1
	var thrown := false
	var guest: RoomSession = null
	var started := Time.get_ticks_msec()
	var next_tick := started
	var step := "join"
	var result := ""
	var guest_x0 := 0
	var hold_ticks := 0
	var moved := 0
	var auto_ticks := 0
	var auto_pressed := 0
	var auto_attacks := 0
	print("room e2e: %s" % RoomSession.url_for_room(room, true, 10, "Host", "veer"))

	while result == "":
		var now := Time.get_ticks_msec()
		if now < next_tick:
			OS.delay_msec(next_tick - now)
			continue
		next_tick += 16
		var guest_buttons := Buttons.RIGHT if step == "move" else Buttons.NONE
		if step == "auto":
			guest_buttons = guest.autopilot_buttons(SparringBot.Level.NORMAL)
			auto_pressed += 1 if guest_buttons != 0 else 0
			auto_attacks += 1 if (guest_buttons & (Buttons.LIGHT | Buttons.HEAVY)) != 0 else 0
		host.tick(_chase(host, grab_ticks) if step == "grab" else Buttons.NONE)
		if guest != null:
			guest.tick(guest_buttons)
		if host.phase == RoomSession.Phase.ENDED or (guest != null and guest.phase == RoomSession.Phase.ENDED):
			result = "FAIL ended early (host: %s / guest: %s)" % [host.end_message, guest.end_message if guest != null else ""]
			break
		if Time.get_ticks_msec() - started > TIMEOUT_MS:
			result = "FAIL timed out at step %s" % step
			break

		match step:
			"join":
				if host.phase == RoomSession.Phase.LOBBY and host.is_host():
					guest = RoomSession.new(room, false, 10, "Guest")
					step = "lobby"
			"lobby":
				if guest.phase == RoomSession.Phase.LOBBY and host.players.size() == 2:
					host.set_minutes(42) # above the limit: the server keeps it at 15
					host.set_bots(3)
					step = "settings"
			"settings":
				if host.minutes == 15 and host.bot_count() == 3 and guest.players.size() == 5:
					host.start_match()
					step = "start"
			"start":
				if host.phase == RoomSession.Phase.PLAYING and guest.phase == RoomSession.Phase.PLAYING \
						and guest.state != null and guest.state.frame > 30:
					if guest.state.fighters.size() != 5 or guest.my_fighter != 1 or host.my_fighter != 0:
						result = "FAIL fighters %d, guest is %d, host is %d" % [guest.state.fighters.size(), guest.my_fighter, host.my_fighter]
						break
					if guest.rules.time_limit_frames != 15 * 60 * 60:
						result = "FAIL time limit %d" % guest.rules.time_limit_frames
						break
					guest_x0 = guest.state.fighters[1].pos_x
					step = "move"
			"move":
				hold_ticks += 1
				if hold_ticks == 60:
					moved = guest.state.fighters[1].pos_x - guest_x0
					if moved <= 0:
						result = "FAIL the guest held right for a second but moved %d" % moved
						break
					if absi(host.state.frame - guest.state.frame) > 30:
						result = "FAIL host and guest are %d frames apart" % absi(host.state.frame - guest.state.frame)
						break
					step = "auto"
			"auto":
				# Auto play: a bot on the guest's side presses its buttons for ten seconds.
				auto_ticks += 1
				if auto_ticks == 600:
					if auto_pressed < 60 or auto_attacks == 0:
						result = "FAIL auto play pressed buttons on %d ticks and attacked on %d" % [auto_pressed, auto_attacks]
						break
					guest.say(0)
					step = "chat"
			"chat":
				if not host.chat_log.is_empty():
					var line: Dictionary = host.chat_log[-1]
					if str(line["text"]) != RoomSession.PHRASES[0] or int(line["fighter"]) != 1:
						result = "FAIL chat arrived as %s" % str(line)
						break
					step = "grab"
			"grab":
				# Special powers v1 (protocol 13): the host plays Veer, walks up to someone and presses
				# Throw; the grab, who holds whom and the throw reach the guest in the STATE frames.
				grab_ticks += 1
				if host.rules.power_of(0) != Powers.PRESS or guest.rules.power_of(0) != Powers.PRESS or guest.rules.power_of(1) != Powers.NONE:
					result = "FAIL the host's Veer has power %d here and %d on the guest's side" % [host.rules.power_of(0), guest.rules.power_of(0)]
					break
				var veer := guest.state.fighters[0]
				if caught < 0 and veer.holding > 0:
					caught = veer.holding - 1
					var held := guest.state.fighters[caught]
					if veer.action != Fighter.Action.GRAB or held.action != Fighter.Action.HELD or held.held_by != 1 or held.grip_frames <= 0:
						result = "FAIL the guest sees a grab as action %d holding %d, the held fighter as action %d held by %d with grip %d" % [
							veer.action, veer.holding, held.action, held.held_by, held.grip_frames]
						break
				if caught >= 0 and guest.state.fighters[caught].thrown_by != 0:
					thrown = true
				if caught >= 0 and (thrown or (veer.holding == 0 and veer.action != Fighter.Action.GRAB)):
					step = "weapons" # thrown, or they broke free or were knocked loose: the grab was seen
				elif grab_ticks > 30 * 60:
					result = "FAIL Veer caught nobody in 30 s"
					break
			"weapons":
				# Prop Boxes drop within seconds and reach every client in the STATE frames.
				for prop in guest.state.props:
					if prop.kind == Weapons.PROP_BOX and prop.weapon != Weapons.NONE:
						host.end_match()
						step = "end"
						break
			"end":
				if host.phase == RoomSession.Phase.LOBBY and guest.phase == RoomSession.Phase.LOBBY:
					result = "PASS 5 fighters, guest moved %.1f m, auto play fought, chat delivered, a weapon box arrived, back to the lobby" % Fx.to_float(moved)

	host.close()
	if guest != null:
		guest.close()
	for n in 10:
		host.tick(0)
		if guest != null:
			guest.tick(0)
		OS.delay_msec(10)
	if result.begins_with("PASS"):
		result += "; Veer grabbed fighter %d (%s)" % [caught, "and threw them" if thrown else "who got loose"]
	print("ROOM E2E " + result)
	quit(0 if result.begins_with("PASS") else 1)


## The host's buttons for the grab step: walk up to the nearest fighter who can be caught, face
## them, and press Throw (a press every other tick, so the server sees presses); with someone in
## the hands, Throw again once they are overhead.
func _chase(host: RoomSession, ticks: int) -> int:
	if host.state == null or host.my_fighter < 0:
		return Buttons.NONE
	var me := host.state.fighters[host.my_fighter]
	if me.action == Fighter.Action.GRAB:
		return Buttons.DROP_WEAPON if me.grab_phase == Powers.PHASE_CARRY and ticks % 2 == 0 else Buttons.NONE
	var best := -1
	var best_d := 1 << 60
	for i in host.state.fighters.size():
		var f := host.state.fighters[i]
		if i == host.my_fighter or not f.is_active():
			continue
		var d := absi(f.pos_x - me.pos_x) + 3 * absi(f.pos_y - me.pos_y)
		if d < best_d:
			best_d = d
			best = i
	if best < 0:
		return Buttons.NONE
	var target := host.state.fighters[best]
	var dx := target.pos_x - me.pos_x
	var buttons := Buttons.RIGHT if dx > 0 else Buttons.LEFT
	if absi(dx) < Fx.ratio(6, 10):
		buttons = Buttons.NONE if (dx > 0) == (me.facing > 0) else buttons
	if target.pos_y > me.pos_y + Fx.ONE and me.grounded and ticks % 30 == 0:
		buttons |= Buttons.JUMP
	if absi(dx) < Fx.ratio(12, 10) and absi(target.pos_y - me.pos_y) < Fx.ONE and me.power_cooldown == 0 and ticks % 2 == 0:
		buttons |= Buttons.DROP_WEAPON
	return buttons
