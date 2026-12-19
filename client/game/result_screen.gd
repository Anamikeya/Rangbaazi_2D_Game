class_name ResultScreen
extends Control
## The result panel (docs/design/rooms-teams-view-ui-v1.md, 3.3; fixes 2 and 13), on its own
## CanvasLayer over the arena, which keeps running behind it at the whole-level view (the winners in
## their WON pose with a ring). main.gd shows it when the match is over and hides the touch controls.
##   Rooms, free-for-all: everyone ranked (Standings.fighters_ranked): place, face, name, KOs, falls;
##     the winner on top, your row lit; two columns past 8. A bar counts down to the lobby.
##   Rooms, teams: "BLUE TEAM WINS!" (or the draw and why), the MVP and their nickname (in a battle
##     royale, who was still in), then the teams
##     in rank order (Standings.teams_ranked), each with its members and their KOs.
##   Practice: "YOU WIN!" / "YOU LOSE", the two fighters, and Play again, Change fighter, Change arena
##     and Menu.
## It only reads the state it is given.
##
## The reveal (audit ui-ux-1, animation-7), all from the moment it is first shown (or reveal() is
## called): the panel rises into place and fades in; the headline punches in; the winner stands
## beside the result in a victory pose, full body (FighterStage), popping in, and in practice the
## loser stands on the other side; the rows slide in one by one and their KOs count up, ticking
## (`tick`); your row flashes as it lands; and for a win, confetti falls from the panel's top,
## drawn here in code. The last three seconds of a room's countdown turn red and tick.
## Entry points: show_practice() / show_room() every refresh while the result is up (the first call
## starts the reveal); reveal() starts it over. A caller that wants a beat after the final KO simply
## calls show_*() later.

signal play_again_pressed
signal change_fighter_pressed
signal change_arena_pressed
signal menu_pressed
## A count went up, or the countdown's last seconds: the scene plays a tick.
signal tick

const FILL := UiTheme.SURFACE_DEEP # the arena's tags don't show through
const EDGE := Color(1, 1, 1, 0.16)
const ROW_LIT := Color(1, 1, 1, 0.12)
const GOLD := UiTheme.GOLD # the winner, first place and the MVP only
const DIM := Color(1, 1, 1, 0.7)
const TOP := 112.0      # under the HUD band
const MARGIN := 40.0
const ROW_MAX := 64.0   # a fighter's row at most
const TEAM_HEAD := 64.0 # a team's header row
const MEMBER_ROW := 46.0
const PRACTICE_ROW := 78.0
const TIEBREAK_H := 36.0 # the "on fewer falls" line under a winner's title

var state: GameState
var rules: MatchRules
var names := PackedStringArray()
var characters := PackedStringArray()
## The fighter this screen plays, or -1 (watching; or two people at one keyboard).
var you := -1
var nickname := ""
var practice := false
## The room's countdown to the lobby: the fraction left (1 to 0), or below 0 for none.
var countdown := -1.0
var seconds_left := 0
var hint := ""

var _heads := {}
## Motion (rooms v1, polish 1): the panel fades in over FADE_SEC, then the rows (or team cards) slide
## in from the right one by one, ROW_SEC apart, each over FADE_SEC.
const FADE_SEC := 0.15
const ROW_SEC := 0.06
const ROW_SLIDE := 80.0
var _shown_msec := 0
## The reveal's other timings, in seconds from the moment the panel shows.
const RISE_SEC := 0.25      # the panel rises RISE_PX into place
const RISE_PX := 60.0
const TITLE_AT := 0.08      # the headline punches in from TITLE_FROM times its size
const TITLE_SEC := 0.2
const TITLE_FROM := 1.6
const COUNT_SEC := 0.6      # a row's KOs count up once it has landed
const LIT_SEC := 0.45       # your row's flash as it lands
const CONFETTI_SEC := 2.8
const CONFETTI := 70        # pieces, never more
const FOCUS_AFTER_SEC := 0.6 # keys and pads: Play again takes focus only after this (a key still held from the fight must not press it)
const ANIMATED_SEC := 3.2   # redraw every frame for this long, then only when something changes
## The winner (and in practice the loser) standing beside the result, full body.
var _winner_stage: FighterStage
var _loser_stage: FighterStage
var _staged_for := ""
## Confetti: x, y, x speed, y speed, turn, turn speed per piece (px and px per second), made once.
var _confetti := PackedFloat32Array()
var _confetti_on := false
var _last_msec := 0
var _counted := 0 # the count-ups' total shown last frame (it ticks as it rises)
var _tick_msec := 0
var _seconds_seen := -1
var _buttons: HBoxContainer
var _play_again: Button
var _hint: Label
var _panel := Rect2()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.build()
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 18)
	add_child(_buttons)
	_play_again = _button("Play again", play_again_pressed)
	UiTheme.make_primary(_play_again)
	_play_again.custom_minimum_size = Vector2(380, 110)
	_play_again.add_theme_font_size_override("font_size", 44)
	_button("Change fighter", change_fighter_pressed)
	_button("Change arena", change_arena_pressed)
	_button("Menu", menu_pressed)
	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", UiTheme.SMALL)
	_hint.add_theme_color_override("font_color", DIM)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
	_winner_stage = FighterStage.new()
	_winner_stage.lively = false
	_winner_stage.cycle = PackedStringArray(["victory_a", "victory_b", "taunt"])
	_winner_stage.disc = Color(GOLD, 0.35)
	_winner_stage.visible = false
	add_child(_winner_stage)
	_loser_stage = FighterStage.new()
	_loser_stage.lively = false
	_loser_stage.clip = "defeat"
	_loser_stage.disc = Color(1, 1, 1, 0.1)
	_loser_stage.dim = true
	_loser_stage.facing = -1
	_loser_stage.visible = false
	add_child(_loser_stage)
	resized.connect(_layout)


## Seconds since the panel appeared.
func _age() -> float:
	return (Time.get_ticks_msec() - _shown_msec) / 1000.0


## The panel's rise and fade, the confetti, and a redraw every frame while anything is still moving.
func _process(_delta: float) -> void:
	if not visible:
		return
	var age := _age()
	modulate.a = ArenaView.ease_in(age / FADE_SEC)
	position.y = 0.0 if UiFx.instant else rise_offset(age)
	var now := Time.get_ticks_msec()
	var dt := minf(0.05, (now - _last_msec) / 1000.0)
	_last_msec = now
	if _confetti_on:
		_step_confetti(dt)
		if age > CONFETTI_SEC + 1.5:
			_confetti_on = false
	# Focus is the scene's to give (main._tend_focus calls focus_default while this is the top
	# screen): grabbing it here took it from the fighter circle or arena picker opened over the panel.
	if age < ANIMATED_SEC or _confetti_on or (countdown >= 0.0 and seconds_left <= 3):
		queue_redraw()


## How far below its place (px) the panel is `age` seconds after it appeared: it rises RISE_PX over
## RISE_SEC and overshoots a little before it settles (back-out).
static func rise_offset(age: float) -> float:
	var t := clampf(age / RISE_SEC, 0.0, 1.0)
	var c := 1.70158
	var k := 1.0 + (c + 1.0) * pow(t - 1.0, 3.0) + c * pow(t - 1.0, 2.0)
	return (1.0 - k) * RISE_PX


## The headline's size factor `age` seconds in: TITLE_FROM down to 1 over TITLE_SEC from TITLE_AT.
static func title_scale(age: float) -> float:
	var t := clampf((age - TITLE_AT) / TITLE_SEC, 0.0, 1.0)
	return lerpf(TITLE_FROM, 1.0, ArenaView.ease_in(t))


## A count on its way up: `value` reached COUNT_SEC after `landed` seconds have passed since its row
## landed (0 before).
static func counted(value: int, landed: float) -> int:
	if landed <= 0.0:
		return 0
	return mini(value, ceili(value * minf(1.0, landed / COUNT_SEC)))


## Seconds since row k landed (negative: not yet). It lands FADE_SEC after it starts to slide.
static func row_landed(k: int, age: float) -> float:
	return age - FADE_SEC * 1.5 - ROW_SEC * k


## Starts the reveal over from the beginning (the panel is shown if it wasn't).
func reveal() -> void:
	show()
	_shown_msec = Time.get_ticks_msec()
	_last_msec = _shown_msec
	_counted = 0
	_seconds_seen = -1
	_staged_for = ""
	_start_confetti()
	_stage_fighters()
	_process(0.0)
	queue_redraw()


## Keys and pads: Play again, once the reveal has had a moment (see FOCUS_AFTER_SEC).
func focus_default() -> void:
	if practice and _age() >= FOCUS_AFTER_SEC:
		UiFx.grab(_play_again)


## How far right (px) row k is drawn `age` seconds after the panel appeared, or -1 while it hasn't
## started: it slides in over FADE_SEC, ROW_SEC after the one above it.
static func row_slide(k: int, age: float) -> float:
	var t := (age - FADE_SEC * 0.5 - ROW_SEC * k) / FADE_SEC
	if t < 0.0:
		return -1.0
	return (1.0 - ArenaView.ease_in(t)) * ROW_SLIDE


func _button(text: String, emit: Signal) -> Button:
	var b := Button.new()
	b.text = text
	UiFx.focus_ready(b)
	b.custom_minimum_size = Vector2(0, 110)
	b.add_theme_font_size_override("font_size", 36)
	b.pressed.connect(func() -> void: emit.emit())
	_buttons.add_child(b)
	return b


## Shows a room's result. `left` is the countdown's fraction left (below 0: none).
func show_room(match_state: GameState, match_rules: MatchRules, fighter_names: PackedStringArray, fighter_characters: PackedStringArray,
		mine: int, nick: String, left: float, seconds: int) -> void:
	state = match_state
	rules = match_rules
	names = fighter_names
	characters = fighter_characters
	you = mine
	nickname = nick
	practice = false
	countdown = left
	seconds_left = seconds
	hint = ""
	_show()


## Shows a practice result: `mine` is 0, or -1 with two people at one keyboard.
func show_practice(match_state: GameState, match_rules: MatchRules, fighter_names: PackedStringArray, fighter_characters: PackedStringArray,
		mine: int, nick: String, keys_hint: String) -> void:
	state = match_state
	rules = match_rules
	names = fighter_names
	characters = fighter_characters
	you = mine
	nickname = nick
	practice = true
	countdown = -1.0
	hint = keys_hint
	_show()


func _show() -> void:
	_buttons.visible = practice
	_hint.visible = practice and hint != ""
	_hint.text = hint
	if not visible:
		reveal()
	_stage_fighters()
	_layout()
	# The countdown's last three seconds tick.
	if countdown >= 0.0 and seconds_left != _seconds_seen:
		if _seconds_seen >= 0 and seconds_left <= 3 and seconds_left > 0:
			tick.emit()
		_seconds_seen = seconds_left
	queue_redraw()


## Who stands beside the result: the winner (the MVP of a winning team), and in practice the loser.
func _stage_fighters() -> void:
	if state == null or _winner_stage == null:
		return
	var w := state.winner_index
	var winner_id := characters[w] if w >= 0 and w < characters.size() else ""
	var loser_id := ""
	if practice and w >= 0 and state.fighters.size() == 2:
		var other := 1 - w
		loser_id = characters[other] if other < characters.size() else ""
	var key := "%s|%s" % [winner_id, loser_id]
	if key == _staged_for:
		return
	_staged_for = key
	_winner_stage.fighter_id = winner_id
	_winner_stage.visible = winner_id != ""
	_loser_stage.fighter_id = loser_id
	_loser_stage.visible = loser_id != ""
	_winner_stage.pop()
	_loser_stage.pop()


## Where the winner stands: in the gutter left of the rows when there is one (a single column), big;
## else small beside the headline. [winner rect, loser rect] (the loser's is empty when it has no
## room: it only stands in the right gutter).
func stage_rects() -> Array:
	var gutter := _gutter()
	if gutter >= 150.0:
		# Beside the rows, clear of the headline above and the buttons or the countdown below.
		var w := minf(gutter - 6.0, 320.0)
		var room := _panel.size.y - 110.0 - (190.0 if practice else 70.0)
		var h := clampf(minf(room, w * 1.1), 120.0, 380.0)
		var y := _panel.position.y + 110.0 + maxf(0.0, (room - h) * 0.4)
		return [Rect2(_panel.position.x + 10.0 + (gutter - w) / 2.0, y, w, h),
			Rect2(_panel.end.x - 10.0 - (gutter + w) / 2.0, y, w, h)]
	return [Rect2(_panel.position.x + 26.0, _panel.position.y + 8.0, 150.0, 156.0), Rect2()]


## The free width left of the rows or cards (and right of them: they are centred).
func _gutter() -> float:
	if state == null:
		return 0.0
	if practice or (not (rules != null and rules.has_teams()) and state.fighters.size() <= 8):
		return (_panel.size.x - minf(_panel.size.x - 60.0, 900.0)) / 2.0 - 16.0
	return 0.0


func _start_confetti() -> void:
	_confetti_on = false
	if state == null or UiFx.instant or SoundDirector.result_sting(state, rules, you) != "win":
		return
	_confetti_on = true
	_confetti.resize(CONFETTI * 6)
	var view := size if size.x > 0.0 else Vector2(1920, 1080)
	var panel := panel_rect(view)
	for i in CONFETTI:
		var o := i * 6
		_confetti[o] = panel.position.x + randf() * panel.size.x
		_confetti[o + 1] = panel.position.y - randf() * 260.0 - 10.0
		_confetti[o + 2] = randf_range(-60.0, 60.0)
		_confetti[o + 3] = randf_range(240.0, 520.0)
		_confetti[o + 4] = randf() * TAU
		_confetti[o + 5] = randf_range(-7.0, 7.0)


func _step_confetti(dt: float) -> void:
	for i in CONFETTI:
		var o := i * 6
		_confetti[o] += _confetti[o + 2] * dt
		_confetti[o + 1] += _confetti[o + 3] * dt
		_confetti[o + 4] += _confetti[o + 5] * dt


## The confetti, over the panel: small turning rectangles in the fighters' colours (or the winning
## team's and gold), fading out at the end.
func _draw_confetti() -> void:
	if not _confetti_on or _confetti.size() < CONFETTI * 6:
		return
	var fade := clampf((CONFETTI_SEC + 1.2 - _age()) / 0.8, 0.0, 1.0)
	var w := state.winner_index
	var team := rules.team_of(w) if rules != null and rules.has_teams() and w >= 0 else 0
	for i in CONFETTI:
		var o := i * 6
		var at := Vector2(_confetti[o], _confetti[o + 1])
		if at.y < _panel.position.y - 20.0 or at.y > size.y + 20.0:
			continue
		var c: Color
		if team > 0:
			c = TeamStyle.color_of(team) if i % 3 != 0 else GOLD
		else:
			c = ArenaView.PLAYER_COLORS[i % ArenaView.PLAYER_COLORS.size()] if i % 4 != 0 else GOLD
		# A piece seen edge-on is thin: its height swings as it turns.
		draw_set_transform(at, _confetti[o + 4], Vector2(1.0, 0.35 + 0.65 * absf(cos(_confetti[o + 4] * 1.7))))
		draw_rect(Rect2(-7.0, -4.0, 14.0, 8.0), Color(c, fade))
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _layout() -> void:
	if state == null:
		return
	_panel = panel_rect(size)
	if practice:
		_buttons.reset_size()
		var w := _buttons.get_combined_minimum_size().x
		# The keys hint goes under the buttons' real bottom; the buttons move up by its height when
		# it shows (_content_height leaves 40 px for it).
		var lift := 40.0 if _hint.visible else 0.0
		_buttons.position = Vector2(_panel.get_center().x - w / 2.0, _panel.end.y - 150.0 - lift)
		_hint.reset_size()
		var buttons_bottom := _buttons.position.y + _buttons.get_combined_minimum_size().y
		_hint.position = Vector2(_panel.get_center().x - _hint.size.x / 2.0, buttons_bottom + 8.0)
	if _winner_stage != null:
		var rects := stage_rects()
		var wr: Rect2 = rects[0]
		_winner_stage.position = wr.position
		_winner_stage.size = wr.size
		var lr: Rect2 = rects[1]
		_loser_stage.position = lr.position
		_loser_stage.size = lr.size
		if lr.size.x <= 0.0:
			_loser_stage.visible = false


## Where the panel is on a screen of this size (for the smoke test too): as tall as what it holds,
## under the HUD band, never past the screen's foot.
func panel_rect(view: Vector2) -> Rect2:
	var room := view.y - TOP - 30.0
	var h := minf(room, _content_height())
	# Clear of a phone's cut-outs at the sides (UiTheme.safe_insets: zero elsewhere).
	var w := minf(view.x - 2.0 * maxf(MARGIN, UiTheme.safe_insets().x + 12.0), 1400.0 if practice else 1560.0)
	var top := TOP + (maxf(0.0, (room - h) / 2.0) if practice else 0.0)
	return Rect2(Vector2((view.x - w) / 2.0, top), Vector2(w, h))


## The height of what the panel shows: the title and its line, the rows or team cards, and the
## buttons (practice) or the countdown (rooms).
func _content_height() -> float:
	if state == null:
		return 600.0
	var head := 178.0 + (TIEBREAK_H if not practice and tiebreak_line(state, rules) != "" else 0.0)
	if practice:
		return head + state.fighters.size() * PRACTICE_ROW + 30.0 + 150.0 + (40.0 if hint != "" else 0.0)
	if rules != null and rules.has_teams():
		var ranked := Standings.teams_ranked(state, rules)
		var most := 0
		for t: Dictionary in ranked:
			most = maxi(most, (t["members"] as Array).size())
		var per_col := ceili(ranked.size() / 2.0) if ranked.size() > 1 else 1
		return head + per_col * (TEAM_HEAD + most * MEMBER_ROW + 28.0) + 80.0
	var n := state.fighters.size()
	return head + ceili(n / (2.0 if n > 8 else 1.0)) * ROW_MAX + 90.0


# ---- drawing ----

func _draw() -> void:
	if state == null:
		return
	var font := ThemeDB.fallback_font
	draw_style_box(_box(FILL, EDGE, UiTheme.RADIUS), _panel)
	var y := _panel.position.y + 86.0
	var teams := not practice and rules != null and rules.has_teams()
	y = _draw_title(font, y, teams)
	if teams:
		_draw_teams(font, y)
	else:
		_draw_ranked(font, y)
	if countdown >= 0.0:
		_draw_countdown(font)
	_draw_confetti()
	# The counts tick as they rise (at most one tick every 60 ms).
	if _count_total > _counted:
		var now := Time.get_ticks_msec()
		if now - _tick_msec >= 60:
			_tick_msec = now
			tick.emit()
	_counted = _count_total
	_count_total = 0


## The count-ups' total as drawn this frame (see _counted).
var _count_total := 0


## A row's count on its way up; adds it to the frame's total so the rise can tick.
func _count(value: int, k: int) -> int:
	var shown := value if UiFx.instant else counted(value, row_landed(k, _age()))
	_count_total += shown
	return shown


## The headline and the nickname (or MVP) line under it; returns the y under them.
func _draw_title(font: Font, y: float, teams: bool) -> float:
	var w := state.winner_index
	var cx := _panel.get_center().x
	if teams:
		var ranked := Standings.teams_ranked(state, rules)
		var team := rules.team_of(w) if w >= 0 else 0
		if team > 0:
			var text := "%s WINS!" % TeamStyle.title_of(team)
			_punch(cx, y - 24.0)
			_centred(font, text, cx, y, 68, TeamStyle.color_of(team))
			draw_set_transform_matrix(Transform2D.IDENTITY)
			var half := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 68).x / 2.0
			TeamStyle.draw_glyph(self, Vector2(cx - half - 44.0, y - 24.0), 24.0, team)
			TeamStyle.draw_glyph(self, Vector2(cx + half + 44.0, y - 24.0), 24.0, team)
			y += 52.0
			y = _draw_tiebreak(font, y, cx)
			var mvp := "MVP  %s" % _name(w)
			var standing := standing_line(state, rules, names)
			if standing != "":
				# A battle royale's winner is whoever is left, not the one with the most KOs.
				mvp = standing
			elif nickname != "":
				mvp += "  %s" % nickname
			# Up to four names: kept clear of the winner's portrait at the panel's left.
			var fitted := fit_line(font, mvp, 34, _panel.size.x - 2.0 * PORTRAIT_SIDE)
			_centred(font, fitted[0], cx, y, fitted[1], GOLD)
		else:
			var text := "DRAW"
			if Standings.is_royale(rules):
				_centred(font, ROYALE_DRAW, cx, y + 52.0, 34, Color.WHITE)
			elif ranked.size() >= 2:
				text = "DRAW: %s and %s level on %d KOs and %d falls" % [TeamStyle.name_of(ranked[0]["team"]), TeamStyle.name_of(ranked[1]["team"]),
					int(ranked[0]["kos"]), int(ranked[0]["falls"])]
			_punch(cx, y - 24.0)
			_centred(font, text, cx, y, 52 if text.length() > 4 else 68, Color.WHITE)
			draw_set_transform_matrix(Transform2D.IDENTITY)
			if Standings.is_royale(rules):
				y += 52.0
		return y + 40.0
	var title := "DRAW"
	var color := Color.WHITE
	if w >= 0:
		if practice and you >= 0:
			title = "YOU WIN!" if w == you else "YOU LOSE"
		else:
			title = "YOU WIN!" if w == you else "%s WINS!" % _name(w).to_upper()
		color = GOLD if w == you or not practice else Color.WHITE
		if practice and you >= 0 and w != you:
			color = Color("ff8a80")
		# A battle royale you didn't win says where you came.
		if Standings.is_royale(rules) and you >= 0 and w != you and not Simulation.allies(rules, w, you):
			title = "YOU PLACED %s OF %d" % [Standings.ordinal(Standings.royale_place(state, you)).to_upper(), state.fighters.size()]
	_punch(cx, y - 24.0)
	_centred(font, title, cx, y, 68, color)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	y += 52.0
	if not practice:
		y = _draw_tiebreak(font, y, cx)
	var draw_line_text := ""
	if w < 0 and Standings.is_royale(rules):
		draw_line_text = ROYALE_DRAW
	elif w < 0 and not practice:
		draw_line_text = draw_line_for(state, names)
	if draw_line_text != "":
		var fit := font.get_string_size(draw_line_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
		var line_size := 34 if fit <= _panel.size.x - 60.0 else maxi(24, int(34 * (_panel.size.x - 60.0) / fit))
		_centred(font, draw_line_text, cx, y, line_size, Color.WHITE)
	elif nickname != "":
		var line := nickname if (practice and you >= 0 and w == you) or w < 0 else "%s  %s" % [_name(w), nickname]
		_centred(font, line, cx, y, 34, GOLD)
	return y + 40.0


## The headline's punch: what is drawn next is scaled about `at` (title_scale), until the transform
## is put back. _centred draws about x = cx, so the scale is about the headline's own middle.
func _punch(cx: float, cy: float) -> void:
	var k := 1.0 if UiFx.instant else title_scale(_age())
	if k != 1.0:
		draw_set_transform_matrix(Transform2D(0.0, Vector2(k, k), 0.0, Vector2(cx, cy) * (1.0 - k)))


## The tiebreak line under a winner's title, when the win was decided on falls; returns the y under it.
func _draw_tiebreak(font: Font, y: float, cx: float) -> float:
	var line := tiebreak_line(state, rules)
	if line == "":
		return y
	_centred(font, line, cx, y - 6.0, 30, Color(1, 1, 1, 0.8))
	return y + TIEBREAK_H


const PORTRAIT_SIDE := 184.0 # what the corner portrait (stage_rects) takes of the title's width, each side


## A line and its font size, to go in `room` px: smaller down to LINE_MIN, then cut with an ellipsis.
## Static, for tests.
const LINE_MIN := 24
static func fit_line(font: Font, text: String, font_size: int, room: float) -> Array:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if width <= room:
		return [text, font_size]
	var small := maxi(LINE_MIN, int(font_size * room / width))
	var cut := text
	while cut.length() > 1 and font.get_string_size(cut, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x > room:
		cut = cut.trim_suffix("…").left(-1).strip_edges() + "…"
	return [cut, small]


## A battle royale nobody won: the last ones in were knocked out on the same frame.
const ROYALE_DRAW := "The last ones in went out together"


## Under a winning team's title in a battle royale, who of them was still in: "Last one standing:
## Raju", or "Still standing: Raju and Meena". "" in any other match.
static func standing_line(match_state: GameState, match_rules: MatchRules, fighter_names: PackedStringArray) -> String:
	if match_state.winner_index < 0 or not Standings.is_royale(match_rules):
		return ""
	var left := PackedStringArray()
	for i in match_state.fighters.size():
		if match_state.fighters[i].action != Fighter.Action.ELIMINATED:
			left.append(fighter_names[i] if i < fighter_names.size() else "P%d" % (i + 1))
	if left.is_empty():
		return ""
	var who := left[0]
	for k in range(1, left.size()):
		who += (" and " if k == left.size() - 1 else ", ") + left[k]
	return ("Last one standing: " if left.size() == 1 else "Still standing: ") + who


## "on fewer falls (11 v 12)" when the winner (a team, or in a free-for-all a fighter) is level on KOs
## with the next best and won on fewer falls, so the result says why (final round); else "".
static func tiebreak_line(match_state: GameState, match_rules: MatchRules) -> String:
	if match_state == null or match_state.winner_index < 0 or Standings.is_royale(match_rules):
		return "" # a battle royale is won by being the last in, never on falls
	if match_rules != null and match_rules.has_teams():
		var ranked := Standings.teams_ranked(match_state, match_rules)
		if ranked.size() >= 2 and int(ranked[0]["kos"]) == int(ranked[1]["kos"]) and int(ranked[0]["falls"]) < int(ranked[1]["falls"]):
			return "on fewer falls (%d v %d)" % [int(ranked[0]["falls"]), int(ranked[1]["falls"])]
		return ""
	var order := Standings.fighters_ranked(match_state)
	if order.size() < 2:
		return ""
	var a := match_state.fighters[int(order[0])]
	var b := match_state.fighters[int(order[1])]
	if a.kos == b.kos and a.falls < b.falls:
		return "on fewer falls (%d v %d)" % [a.falls, b.falls]
	return ""


## A free-for-all draw says who drew under its "DRAW", as the team draw does: "CPU 5 and CPU 7 level
## on 3 KOs and 2 falls", everyone sharing first place (three or more as "A, B and C"). "" when
## nobody ties.
static func draw_line_for(match_state: GameState, fighter_names: PackedStringArray) -> String:
	var order := Standings.fighters_ranked(match_state)
	if order.size() < 2:
		return ""
	var best := match_state.fighters[int(order[0])]
	var level := PackedStringArray()
	for i: int in order:
		var f := match_state.fighters[i]
		if f.kos == best.kos and f.falls == best.falls:
			level.append(fighter_names[i] if i < fighter_names.size() else "P%d" % (i + 1))
	if level.size() < 2:
		return ""
	var who := level[0]
	for k in range(1, level.size()):
		who += (" and " if k == level.size() - 1 else ", ") + level[k]
	return "%s level on %d KOs and %d falls" % [who, best.kos, best.falls]


## Everyone ranked: place, face, name, KOs and falls, the winner on top, your row lit; two columns
## past 8 fighters.
func _draw_ranked(font: Font, top: float) -> void:
	var order := Standings.fighters_ranked(state, rules)
	var royale := Standings.is_royale(rules) # every place is its own: 1st to last
	var n := order.size()
	var cols := 2 if n > 8 else 1
	var per_col := ceili(float(n) / cols)
	var bottom := _panel.end.y - ((180.0 + (40.0 if _hint.visible else 0.0)) if practice else 80.0)
	var row_h := minf(PRACTICE_ROW if practice else ROW_MAX, (bottom - top) / maxf(1.0, per_col))
	var inner := _panel.grow(-30.0)
	var col_gap := 30.0
	var col_w := (inner.size.x - col_gap * (cols - 1)) / cols
	if cols == 1:
		col_w = minf(col_w, 900.0)
	var x0 := _panel.get_center().x - (col_w * cols + col_gap * (cols - 1)) / 2.0
	var place := 0
	for k in n:
		var i: int = order[k]
		# Fighters level on KOs and falls share a place.
		if royale or k == 0 or state.fighters[i].kos != state.fighters[order[k - 1]].kos or state.fighters[i].falls != state.fighters[order[k - 1]].falls:
			place = k + 1
		var col := k / per_col
		var r := Rect2(x0 + col * (col_w + col_gap), top + (k % per_col) * row_h, col_w, row_h - 6.0)
		# The rows slide in one by one, the winner's first (polish 1).
		var slide := row_slide(k, _age())
		if slide < 0.0:
			continue
		draw_set_transform(Vector2(slide, 0.0))
		_draw_fighter_row(font, r, i, place, k == 0 and state.winner_index == i, k)
		draw_set_transform(Vector2.ZERO)


func _draw_fighter_row(font: Font, r: Rect2, i: int, place: int, winner: bool, k := 0) -> void:
	var f := state.fighters[i]
	var mine := i == you
	if mine:
		# Your row flashes once as it lands.
		var landed := row_landed(k, _age())
		var flash := clampf(1.0 - landed / LIT_SEC, 0.0, 1.0) if landed >= 0.0 and not UiFx.instant else 0.0
		draw_style_box(_box(Color(1, 1, 1, ROW_LIT.a + 0.3 * flash), Color.WHITE, 12, 3), r)
	elif winner:
		draw_style_box(_box(Color(GOLD, 0.1), Color(GOLD, 0.6), 12, 2), r)
	var c := _color_of(i)
	draw_rect(Rect2(r.position.x + 4.0, r.position.y + 6.0, 7.0, r.size.y - 12.0), c)
	var size_px := clampi(int(r.size.y * 0.52), 28, 38)
	var base := r.position.y + r.size.y * 0.5 + size_px * 0.36
	_right(font, str(place), r.position.x + 62.0, base, size_px + 4, GOLD if place == 1 else Color.WHITE)
	var head := minf(r.size.y - 6.0, 60.0)
	_draw_head(i, Rect2(r.position.x + 74.0, r.get_center().y - head / 2.0, head * 1.2, head))
	var who := _name(i) + ("  (you)" if mine else "")
	var name_x := r.position.x + 82.0 + head * 1.2
	var stats_w := 290.0 if r.size.x > 640.0 else 210.0
	var room := r.end.x - stats_w - name_x - 10.0
	while who.length() > 3 and font.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > room:
		who = who.left(who.length() - 1)
	draw_string(font, Vector2(name_x, base), who, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, c.lightened(0.35) if not mine else Color.WHITE)
	if rules != null and rules.has_teams() and rules.team_of(i) > 0:
		TeamStyle.draw_glyph(self, Vector2(r.position.x + 74.0, r.position.y + 10.0), 8.0, rules.team_of(i))
	var kos_now := _count(f.kos, k)
	var falls_now := _count(f.falls, k)
	var kos := "%d KO%s" % [kos_now, "" if f.kos == 1 else "s"]
	var falls := "%d fall%s" % [falls_now, "" if f.falls == 1 else "s"]
	_right(font, falls, r.end.x - 16.0, base, size_px - 4, DIM)
	_right(font, kos, r.end.x - 16.0 - stats_w * 0.48, base, size_px, Color.WHITE)


## The teams in rank order: a header (symbol, name, KOs and falls) and each member's face, name and
## KOs under it; two columns of cards for three or four teams.
func _draw_teams(font: Font, top: float) -> void:
	var ranked := Standings.teams_ranked(state, rules)
	var cols := 1 if ranked.size() <= 1 else 2
	var inner := _panel.grow(-30.0)
	var col_gap := 30.0
	var col_w := (inner.size.x - col_gap * (cols - 1)) / cols
	var bottom := _panel.end.y - 80.0
	var per_col := ceili(float(ranked.size()) / cols)
	var most := 0
	for t: Dictionary in ranked:
		most = maxi(most, (t["members"] as Array).size())
	var member_h := MEMBER_ROW
	var card_h := TEAM_HEAD + most * member_h + 14.0
	if per_col * (card_h + 14.0) > bottom - top:
		member_h = maxf(28.0, ((bottom - top) / per_col - 14.0 - TEAM_HEAD - 14.0) / maxf(1.0, most))
		card_h = TEAM_HEAD + most * member_h + 14.0
	var leader := 0
	if Standings.is_royale(rules):
		# The team still in, however the KOs stand.
		leader = rules.team_of(state.winner_index) if state.winner_index >= 0 else 0
	elif ranked.size() > 0 and (ranked.size() == 1 or ranked[0]["kos"] != ranked[1]["kos"] or ranked[0]["falls"] != ranked[1]["falls"]):
		leader = int(ranked[0]["team"])
	for k in ranked.size():
		var t: Dictionary = ranked[k]
		var team := int(t["team"])
		var col := k % cols
		var row := k / cols
		var card := Rect2(inner.position.x + col * (col_w + col_gap), top + row * (card_h + 14.0), col_w, card_h)
		# The team cards slide in one by one, the winners' first (polish 1).
		var slide := row_slide(k * 2, _age())
		if slide < 0.0:
			continue
		draw_set_transform(Vector2(slide, 0.0))
		var c := TeamStyle.color_of(team)
		draw_style_box(_box(Color(0, 0, 0, 0.25), Color.WHITE if team == leader else Color(c, 0.5), 14, 3 if team == leader else 2), card)
		draw_rect(Rect2(card.position.x + 4.0, card.position.y + 6.0, 10.0, card.size.y - 12.0), c)
		var hy := card.position.y + TEAM_HEAD * 0.5
		_right(font, str(k + 1), card.position.x + 56.0, hy + 14.0, 40, GOLD if team == leader else Color.WHITE)
		TeamStyle.draw_glyph(self, Vector2(card.position.x + 88.0, hy), 18.0, team)
		draw_string(font, Vector2(card.position.x + 118.0, hy + 14.0), TeamStyle.name_of(team), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, c.lightened(0.15))
		_right(font, "%d KOs   %d falls" % [_count(int(t["kos"]), k * 2), _count(int(t["falls"]), k * 2)], card.end.x - 20.0, hy + 12.0, 32, Color.WHITE)
		var my := card.position.y + TEAM_HEAD
		for i: int in t["members"]:
			var r := Rect2(card.position.x + 30.0, my, card.size.x - 50.0, member_h - 4.0)
			if i == you:
				draw_style_box(_box(ROW_LIT, Color.WHITE, 10, 2), r)
			var fs := clampi(int(member_h * 0.66), 24, 32)
			var base := r.position.y + r.size.y * 0.5 + fs * 0.36
			var head := r.size.y - 4.0
			_draw_head(i, Rect2(r.position.x + 8.0, r.get_center().y - head / 2.0, head * 1.2, head))
			# A battle royale's winner is only the first of those still in, so there it is they who are
			# gold, and nobody is called the MVP.
			var royale := Standings.is_royale(rules)
			var lit := state.fighters[i].action != Fighter.Action.ELIMINATED if royale else i == state.winner_index
			var who := _name(i) + ("  (you)" if i == you else "") + ("  MVP" if lit and not royale else "")
			draw_string(font, Vector2(r.position.x + 16.0 + head * 1.2, base), who, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 200.0, fs,
				GOLD if lit else Color.WHITE)
			_right(font, "%d KO%s" % [state.fighters[i].kos, "" if state.fighters[i].kos == 1 else "s"], r.end.x - 10.0, base, fs, Color.WHITE)
			my += member_h
		draw_set_transform(Vector2.ZERO)


## The bar counting down to the lobby, along the panel's foot.
func _draw_countdown(font: Font) -> void:
	var bar := Rect2(_panel.position.x + 40.0, _panel.end.y - 34.0, _panel.size.x - 80.0, 10.0)
	draw_rect(bar, Color(1, 1, 1, 0.15))
	# The last three seconds: the bar turns red and pulses.
	var last := seconds_left <= 3
	var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 2.0)
	var colour := UiTheme.ERROR.lightened(0.25 * beat) if last else GOLD
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(countdown, 0.0, 1.0), bar.size.y)), colour)
	_centred(font, "Back to the lobby in %d s" % seconds_left, _panel.get_center().x, bar.position.y - 12.0, UiTheme.SMALL,
		colour if last else DIM)


# ---- helpers ----

func _name(i: int) -> String:
	return names[i] if i >= 0 and i < names.size() else "P%d" % (i + 1)


func _color_of(i: int) -> Color:
	if rules != null and rules.has_teams():
		return TeamStyle.color_of(rules.team_of(i))
	return ArenaView.PLAYER_COLORS[posmod(i, ArenaView.PLAYER_COLORS.size())]


func _draw_head(i: int, r: Rect2) -> void:
	var id := characters[i] if i >= 0 and i < characters.size() else ""
	if not _heads.has(id):
		_heads[id] = ArenaView.head_texture_for(id) if id != "" else null
	var tex: Texture2D = _heads[id]
	if tex == null:
		draw_circle(r.get_center(), minf(r.size.x, r.size.y) * 0.4, _color_of(i))
		return
	var k := minf(r.size.x / tex.get_width(), r.size.y / tex.get_height())
	var s := Vector2(tex.get_width(), tex.get_height()) * k
	draw_texture_rect(tex, Rect2(r.get_center() - s / 2.0, s), false)


func _centred(font: Font, text: String, cx: float, baseline: float, font_size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string_outline(font, Vector2(cx - w / 2.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, maxi(4, font_size / 9), Color(0, 0, 0, 0.6))
	draw_string(font, Vector2(cx - w / 2.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _right(font: Font, text: String, right: float, baseline: float, font_size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(right - w, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## A rounded box, made once per look and kept (the panel redraws every frame while it animates).
static var _boxes := {}


static func _box(fill: Color, edge: Color, radius: int, width := 2) -> StyleBoxFlat:
	var key := [fill, edge, radius, width]
	var kept: Variant = _boxes.get(key)
	if kept != null:
		return kept as StyleBoxFlat
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	if _boxes.size() > 200:
		_boxes.clear() # animated colours pass through: never let the store grow without end
	_boxes[key] = box
	return box
