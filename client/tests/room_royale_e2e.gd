extends SceneTree
## End-to-end check of battle royale in rooms (docs/design/battle-royale-v1.md, section 2) against a
## real server. Start one with short matches, so the ring closes in time to watch a match end:
##   $env:ARENA_MATCH_SECONDS = 40; dotnet run --project server/Rangbaazi.Relay
##   godot --headless --path client -s res://tests/room_royale_e2e.gd -- --relay ws://127.0.0.1:8080
## (Against a relay with normal matches it works too, but takes up to 5 minutes.)
##
## 1. A host alone picks battle royale and can't start it: "players_needed".
## 2. Back on timed, a friend whose game is protocol 7 joins; with them in the room the host can't
##    pick royale ("update_needed"). They leave; in a royale room the same game is refused
##    ("old_client").
## 3. A guest joins: both see royale and 1 life, and only the host can change them. 10 CPUs, start:
##    both play the big level with the royale rules and one life each.
## 4. Someone is knocked out: both have the same order. A third person joins to watch and gets it.
## 5. The match ends: the winner is still in (or -1, nobody is), and all three work out the same
##    placings.
## 6. The lobby is still on royale, with the third person in it. The host goes back to a timed match
##    and starts it: the clock runs and nobody is out.
## 7. The ring the clients drew closed when the server's did.
## Exit code 0 = pass.

const TIMEOUT_MS := 360_000
const STEP_MS := 8_000
const CPUS := 10

var _started := 0
var _next_tick := 0
## Everyone in the room, ticked together.
var _all: Array[RoomSession] = []
## Every session ever made, closed at the end.
var _made: Array[RoomSession] = []


func _initialize() -> void:
	_started = Time.get_ticks_msec()
	_next_tick = _started
	var problem := _run()
	for s in _made:
		s.close()
	for n in 10:
		for s in _made:
			s.tick(0)
		OS.delay_msec(10)
	print("ROOM ROYALE E2E " + ("PASS" if problem == "" else "FAIL " + problem))
	quit(0 if problem == "" else 1)


## The whole check, in order; "" when all of it holds, else what went wrong.
func _run() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var room := "RR%04d" % rng.randi_range(0, 9999)
	print("room royale e2e: %s" % RoomSession.url_for_room(room, true, 10, "Host"))

	# 1. Alone.
	var host := _join(room, true, "Host")
	if not _until(func() -> bool: return host.phase == RoomSession.Phase.LOBBY and host.is_host()):
		return "the host got no lobby: " + host.end_message
	if host.mode != "timed" or host.lives != 3:
		return "a new room is %s with %d lives" % [host.mode, host.lives]
	host.set_mode("royale")
	if not _until(func() -> bool: return host.is_royale()):
		return "the host couldn't pick royale"
	host.start_match()
	if not _until(func() -> bool: return host.notice != ""):
		return "no notice for starting a royale alone"
	if host.phase != RoomSession.Phase.LOBBY or not host.notice.begins_with("Add a CPU"):
		return "starting alone: phase %d, '%s'" % [host.phase, host.notice]

	# 2. A game one protocol behind.
	host.set_mode("timed")
	if not _until(func() -> bool: return not host.is_royale()):
		return "the host couldn't go back to timed"
	var old := _join(room, false, "Old", 7)
	if not _until(func() -> bool: return old.phase == RoomSession.Phase.LOBBY and host.players.size() == 2):
		return "a protocol 7 game was kept out of a timed room: " + old.end_message
	host.notice = ""
	host.set_mode("royale")
	if not _until(func() -> bool: return host.notice != ""):
		return "no notice for picking royale with an old game in the room (mode %s)" % host.mode
	if host.is_royale() or not host.notice.contains("update"):
		return "with an old game in the room: mode %s, '%s'" % [host.mode, host.notice]
	old.close()
	_all.erase(old)
	if not _until(func() -> bool:
			old.tick(0)
			return host.players.size() == 1):
		return "the old game didn't leave"
	host.set_mode("royale")
	host.set_lives(1)
	if not _until(func() -> bool: return host.is_royale() and host.lives == 1):
		return "royale and 1 life: the host sees %s, %d" % [host.mode, host.lives]
	var refused := _join(room, false, "Old", 7)
	if not _until(func() -> bool: return refused.phase == RoomSession.Phase.ENDED, [refused]):
		return "a protocol 7 game got into a royale room"
	if refused.end_code != "old_client":
		return "a protocol 7 game was refused with '%s' (%s)" % [refused.end_code, refused.end_message]
	_all.erase(refused)
	print("room royale e2e: players_needed, update_needed and old_client as they should be")

	# 3. The guest, and the start.
	var guest := _join(room, false, "Guest")
	if not _until(func() -> bool: return guest.phase == RoomSession.Phase.LOBBY):
		return "the guest got no lobby: " + guest.end_message
	if not guest.is_royale() or guest.lives != 1:
		return "the guest sees %s, %d lives" % [guest.mode, guest.lives]
	guest.set_lives(5)
	if not _until(func() -> bool: return guest.notice != "") or host.lives != 1:
		return "the guest changed the lives (%d), or got no notice" % host.lives
	host.set_bots(CPUS)
	if not _until(func() -> bool: return guest.players.size() == CPUS + 2):
		return "the guest sees %d members" % guest.players.size()
	host.start_match()
	if not _until(func() -> bool: return _seen_frames(host, 5) and _seen_frames(guest, 5)):
		return "the match didn't start"
	for s: RoomSession in [host, guest]:
		var wrong := _start_problem(s)
		if wrong != "":
			return "%s: %s" % [s.players[s.my_fighter]["name"], wrong]
	var ring := host.rules.ring_hold_frames + host.rules.ring_close_frames + host.rules.ring_end_hold_frames + host.rules.ring_end_close_frames
	print("room royale e2e: %d fighters on the big level, one life each, the ring gone after %.1f s" % [host.state.fighters.size(), ring / 60.0])

	# 4. The first knock-out, and someone who joins after it.
	if not _until(func() -> bool: return _eliminated(host) > 0 and _eliminated(guest) > 0, [], TIMEOUT_MS):
		return "nobody was knocked out"
	if host.state.match_over:
		return "the match was over at the first knock-out"
	var both := _order_problem(host, guest)
	if both != "":
		return both
	var third := _join(room, false, "Third")
	if not _until(func() -> bool: return third.phase == RoomSession.Phase.PLAYING):
		return "the third person didn't get the match: " + third.end_message
	if third.out_order.is_empty():
		return "the third person got no order (the host has %s)" % str(host.out_order)
	both = _order_problem(host, third)
	if both != "":
		return "the third person: " + both
	if third.my_fighter != -1 or not Standings.is_royale(third.rules):
		return "the third person is fighter %d" % third.my_fighter
	print("room royale e2e: out so far %s; the third person joined and got %s" % [str(host.out_order), str(third.out_order)])

	# 5. The end.
	if not _until(func() -> bool:
			return _is_over(host) and _is_over(guest) and _is_over(third), [], TIMEOUT_MS):
		return "the match didn't end (frame %d, %d still in)" % [host.state.frame if host.state != null else -1, Standings.still_in(host.state) if host.state != null else -1]
	var placings: Array = []
	for s: RoomSession in [host, guest, third]:
		var w := s.state.winner_index
		if w >= 0 and s.state.fighters[w].action == Fighter.Action.ELIMINATED:
			return "the winner %d is out" % w
		if Standings.still_in(s.state) != (1 if w >= 0 else 0):
			return "%d still in with winner %d" % [Standings.still_in(s.state), w]
		if s.out_order.size() != _eliminated(s):
			return "%d are out but the order is %s" % [_eliminated(s), str(s.out_order)]
		for f in s.state.fighters:
			if f.stocks != maxi(0, 1 - f.falls) or (f.stocks == 0) != (f.action == Fighter.Action.ELIMINATED):
				return "a fighter with %d falls has %d lives (action %d)" % [f.falls, f.stocks, f.action]
		Standings.watch(null)
		Standings.watch(s.state, s.out_order)
		placings.append(Standings.royale_ranked(s.state))
		Standings.watch(null)
	if placings[0] != placings[1] or placings[0] != placings[2]:
		return "the placings differ: %s" % str(placings)
	var ended := host.state.frame
	print("room royale e2e: over at frame %d, winner %d, placings %s" % [ended, host.state.winner_index, str(placings[0])])

	# 6. Back in the lobby, then a timed match.
	if not _until(func() -> bool:
			return _all.all(func(s: RoomSession) -> bool: return s.phase == RoomSession.Phase.LOBBY and s.room_phase == "lobby"), [], 30_000):
		return "not everyone is back in the lobby"
	for s in _all:
		if not s.is_royale() or s.lives != 1 or not s.out_order.is_empty() or s.players.size() != CPUS + 3:
			return "back in the lobby: %s, %d lives, order %s, %d members" % [s.mode, s.lives, str(s.out_order), s.players.size()]
	host.set_mode("timed")
	if not _until(func() -> bool: return not guest.is_royale() and not third.is_royale()):
		return "the others still see royale"
	host.start_match()
	if not _until(func() -> bool: return _all.all(func(s: RoomSession) -> bool: return _seen_frames(s, 5))):
		return "the timed match didn't start"
	for s in _all:
		if Standings.is_royale(s.rules) or s.rules.time_limit_frames <= 0 or s.frames_left <= 0 or not s.out_order.is_empty():
			return "the timed match: limit %d, %d left, order %s" % [s.rules.time_limit_frames, s.frames_left, str(s.out_order)]
	if third.my_fighter < 0:
		return "the third person isn't in the timed match"
	var limit := host.rules.time_limit_frames
	host.end_match()
	if not _until(func() -> bool: return host.phase == RoomSession.Phase.LOBBY):
		return "the timed match didn't end"
	print("room royale e2e: still royale in the lobby, then a timed match of %.0f s started" % (limit / 60.0))

	# 7. A relay with short matches closes the ring in the same time; its start must say so, or the
	# clients draw a ring that isn't the one that hurts.
	var want := limit if limit < RoomSession.MIN_MINUTES * 3600 else 220 * 60
	if ring != want:
		return "the server's ring is gone after %.0f s but the clients drew one for %.0f s (ring_*_frames in start)" % [want / 60.0, ring / 60.0]
	return ""


## A session in the room, ticked with the others from now on; `version` stands in for an older game.
func _join(room: String, as_host: bool, who: String, version := RoomSession.PROTOCOL_VERSION) -> RoomSession:
	var s := RoomSession.new(room, as_host, 10, who, "shahn", false)
	s._url = s._url.replace("v=%d" % RoomSession.PROTOCOL_VERSION, "v=%d" % version)
	s._ws.connect_to_url(s._url)
	_all.append(s)
	_made.append(s)
	return s


## Ticks everyone in real time until `done`, for at most `ms`. False if it never was, or if a session
## ended that isn't in `may_end`.
func _until(done: Callable, may_end: Array = [], ms := STEP_MS) -> bool:
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < ms and Time.get_ticks_msec() - _started < TIMEOUT_MS:
		var now := Time.get_ticks_msec()
		if now < _next_tick:
			OS.delay_msec(_next_tick - now)
			continue
		_next_tick += 16
		for s in _all:
			s.tick(Buttons.NONE)
		if done.call():
			return true
		for s in _all:
			if s.phase == RoomSession.Phase.ENDED and not may_end.has(s):
				print("room royale e2e: a session ended: %s (%s)" % [s.end_code, s.end_message])
				return false
	return false


static func _seen_frames(s: RoomSession, frames: int) -> bool:
	return s.phase == RoomSession.Phase.PLAYING and s.state != null and s.state.frame >= frames


static func _is_over(s: RoomSession) -> bool:
	return s.state != null and s.state.match_over


static func _eliminated(s: RoomSession) -> int:
	return s.state.fighters.size() - Standings.still_in(s.state) if s.state != null else 0


## "" when the session plays a royale as the lobby set it: the big level, the ring, one life each.
static func _start_problem(s: RoomSession) -> String:
	if not Standings.is_royale(s.rules) or s.rules.stocks != 1 or s.rules.time_limit_frames != 0:
		return "lives %d, limit %d, ring %d" % [s.rules.stocks, s.rules.time_limit_frames, s.rules.ring_close_frames]
	if s.rules.stage.size != StageDefinition.SIZE_BIG:
		return "not the big level"
	if s.state.fighters.size() != CPUS + 2 or s.fighter_names.size() != CPUS + 2:
		return "%d fighters" % s.state.fighters.size()
	for f in s.state.fighters:
		if f.stocks != 1 - f.falls:
			return "a fighter with %d falls has %d lives" % [f.falls, f.stocks]
	return ""


## "" when neither order contradicts the other: one may be a knock-out ahead.
static func _order_problem(a: RoomSession, b: RoomSession) -> String:
	var n := mini(a.out_order.size(), b.out_order.size())
	if n == 0:
		return "someone is out, but the orders are %s and %s" % [str(a.out_order), str(b.out_order)]
	if a.out_order.slice(0, n) != b.out_order.slice(0, n):
		return "the orders differ: %s and %s" % [str(a.out_order), str(b.out_order)]
	return ""
