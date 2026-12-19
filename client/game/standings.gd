class_name Standings
extends RefCounted
## Team and fighter totals for the HUD and the result (docs/design/rooms-teams-view-ui-v1.md, 1.7).
## Presentation only: the sim decides the winner itself (Simulation.timed_team_winner); these rank
## by the same rule so what the screen shows agrees with it.


## The KOs of everyone on this team (team > 0).
static func team_kos(state: GameState, rules: MatchRules, team: int) -> int:
	var n := 0
	for i in state.fighters.size():
		if rules.team_of(i) == team:
			n += state.fighters[i].kos
	return n


static func team_falls(state: GameState, rules: MatchRules, team: int) -> int:
	var n := 0
	for i in state.fighters.size():
		if rules.team_of(i) == team:
			n += state.fighters[i].falls
	return n


## The teams that have fighters, best first: the most KOs, then the fewest falls, then the lower
## number. Each entry is {team, kos, falls, members (fighter indexes, best first)}.
static func teams_ranked(state: GameState, rules: MatchRules) -> Array:
	var by_team := {}
	for i in state.fighters.size():
		var team := rules.team_of(i)
		if team <= 0:
			continue
		if not by_team.has(team):
			by_team[team] = {"team": team, "kos": 0, "falls": 0, "members": []}
		var entry: Dictionary = by_team[team]
		entry["kos"] += state.fighters[i].kos
		entry["falls"] += state.fighters[i].falls
		(entry["members"] as Array).append(i)
	var out: Array = by_team.values()
	var order := fighters_ranked(state, rules)
	if is_royale(rules):
		# A battle royale: the team whose best fighter placed highest comes first.
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return _best_place(order, a["members"]) < _best_place(order, b["members"]))
	else:
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if a["kos"] != b["kos"]:
				return a["kos"] > b["kos"]
			if a["falls"] != b["falls"]:
				return a["falls"] < b["falls"]
			return a["team"] < b["team"])
	for entry: Dictionary in out:
		var members: Array = entry["members"]
		members.sort_custom(func(a: int, b: int) -> bool: return order.find(a) < order.find(b))
	return out


## The team ahead now (the HUD edges its plate), or 0 while the best two are level or with no teams:
## on KOs, then fewer falls; in a battle royale on the lives its fighters still have between them,
## then KOs. (teams_ranked goes by the best single fighter there: right for placings, not for this.)
static func leading_team(state: GameState, rules: MatchRules) -> int:
	if not rules.has_teams():
		return 0
	var royale := is_royale(rules)
	var best := 0
	var best_score := Vector2i.ZERO
	var level := false
	for entry: Dictionary in teams_ranked(state, rules):
		var score := Vector2i(entry["kos"], -int(entry["falls"]))
		if royale:
			var lives := 0
			for i: int in entry["members"]:
				if state.fighters[i].action != Fighter.Action.ELIMINATED:
					lives += state.fighters[i].stocks
			if lives == 0:
				continue # out of it
			score = Vector2i(lives, entry["kos"])
		if best == 0 or score > best_score:
			best = entry["team"]
			best_score = score
			level = false
		elif score == best_score:
			level = true
	return 0 if level else best


static func _best_place(order: Array, members: Array) -> int:
	var best := order.size()
	for i: int in members:
		best = mini(best, order.find(i))
	return best


# ---- Battle royale (docs/design/battle-royale-v1.md): placings ----

## The fighters knocked out of the match on show, the first out first. The sim keeps no order (the
## ring and the knock-outs add no state), so the scene calls watch() with every state it draws.
static var out_order: PackedInt32Array = []
static var _watched_frame := -1


## A battle royale: a stock match with a ring.
static func is_royale(rules: MatchRules) -> bool:
	return rules != null and rules.time_limit_frames <= 0 and rules.ring_close_frames > 0


## Notes who has just been knocked out. A new match (the frame went back, or nobody is out) starts
## the list afresh; null forgets it. `order` is a room's own list from the server
## (RoomSession.out_order), which wins over what was worked out here, so that every screen shows the
## same placings; it may name someone still in on this screen, who waits until they are seen to go.
static func watch(state: GameState, order := PackedInt32Array()) -> void:
	if state == null:
		out_order = PackedInt32Array()
		_watched_frame = -1
		return
	if state.frame < _watched_frame:
		out_order = PackedInt32Array()
	_watched_frame = state.frame
	var kept := PackedInt32Array()
	for i in order:
		if i >= 0 and i < state.fighters.size() and state.fighters[i].action == Fighter.Action.ELIMINATED and not kept.has(i):
			kept.append(i)
	for i in out_order:
		if not kept.has(i) and i < state.fighters.size() and state.fighters[i].action == Fighter.Action.ELIMINATED:
			kept.append(i)
	for i in state.fighters.size():
		if state.fighters[i].action == Fighter.Action.ELIMINATED and not kept.has(i):
			kept.append(i)
	out_order = kept


## How many fighters are still in.
static func still_in(state: GameState) -> int:
	var n := 0
	for f in state.fighters:
		if f.action != Fighter.Action.ELIMINATED:
			n += 1
	return n


## How many sides are still in: a team counts once however many of it are left, and a fighter with
## no team is a side of their own.
static func sides_in(state: GameState, rules: MatchRules) -> int:
	var firsts: Array[int] = []
	for i in state.fighters.size():
		if state.fighters[i].action == Fighter.Action.ELIMINATED:
			continue
		if not firsts.any(func(j: int) -> bool: return rules != null and Simulation.allies(rules, j, i)):
			firsts.append(i)
	return firsts.size()


## A battle royale's placings, best first: those still in (the winner first, then the most lives,
## the most KOs, the lower index), then those knocked out, the last out first. Someone knocked out
## before this screen was watching comes after the ones it saw.
static func royale_ranked(state: GameState) -> Array:
	var still: Array = []
	var seen_out: Array = []
	var unseen_out: Array = []
	for i in state.fighters.size():
		if state.fighters[i].action != Fighter.Action.ELIMINATED:
			still.append(i)
		elif not out_order.has(i):
			unseen_out.append(i)
	for k in range(out_order.size() - 1, -1, -1):
		if out_order[k] < state.fighters.size() and state.fighters[out_order[k]].action == Fighter.Action.ELIMINATED:
			seen_out.append(out_order[k])
	still.sort_custom(func(a: int, b: int) -> bool:
		if (a == state.winner_index) != (b == state.winner_index):
			return a == state.winner_index
		var fa := state.fighters[a]
		var fb := state.fighters[b]
		if fa.stocks != fb.stocks:
			return fa.stocks > fb.stocks
		if fa.kos != fb.kos:
			return fa.kos > fb.kos
		return a < b)
	return still + seen_out + unseen_out


## Fighter i's place in a battle royale, 1 the best.
static func royale_place(state: GameState, i: int) -> int:
	return royale_ranked(state).find(i) + 1


## "1st", "2nd", "3rd", "4th", "11th", "21st".
static func ordinal(n: int) -> String:
	var tail := "th"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1: tail = "st"
			2: tail = "nd"
			3: tail = "rd"
	return "%d%s" % [n, tail]


## Every fighter index, best first: the most KOs, then the fewest falls, then the lower index; in a
## battle royale (pass its rules), by placing.
static func fighters_ranked(state: GameState, rules: MatchRules = null) -> Array:
	if is_royale(rules):
		return royale_ranked(state)
	var order: Array = []
	for i in state.fighters.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		var fa := state.fighters[a]
		var fb := state.fighters[b]
		if fa.kos != fb.kos:
			return fa.kos > fb.kos
		if fa.falls != fb.falls:
			return fa.falls < fb.falls
		return a < b)
	return order
