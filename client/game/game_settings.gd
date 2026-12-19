class_name GameSettings
extends RefCounted
## The player's settings, kept in user://settings.cfg: their name for rooms, and the graphics
## options. Presentation only: nothing here ever reaches the sim.

const PATH := "user://settings.cfg"
const FPS_CHOICES := [60, 30]
const SETTINGS_VERSION := 2

static var player_name := ""
## The fighter picked in the character circle (one of the 31 ids), and the arena for practice.
static var character := "shahn"
static var arena := "rooftops"
## The fighter made in the character creator (a "mix" id, see ArtLibrary), or "" for none yet.
static var custom := ""
## Frames drawn per second (60 or 30). The game itself always runs at 60; 30 saves battery.
static var max_fps := 60
## Screen shake on a hit (Settings' "Screen shake"; the key keeps its first name, "effects"). Off
## is calmer and a little cheaper.
static var effects := true
## The whole-screen flash on a heavy hit or a KO (Settings' "Flashes"), apart from the shake, so
## someone who minds flashing light can turn it off and keep the shake.
static var flashes := true
## Vibration on a phone (Settings' "Vibration"): touch presses, hits and KOs (UiFx.haptic).
static var haptics := true
static var show_hitboxes := false
static var show_debug := false
## The camera follows the fight (zooming in on it); off, the whole arena is always shown.
static var follow_camera := true
## The how-to-play card has been shown once.
static var seen_help := false
## Volumes, 0 to 1: the music and ambience, and everything else.
static var music_volume := 0.7
static var effects_volume := 0.9
## The touch controls (TouchControls reads both): how big (a factor on their sizes and their
## distances from the corners) and how solid (a factor on their fills' and rings' opacity).
## Small / Medium / Large and Low / Medium / High in Settings (rooms v1, fix 20).
const TOUCH_SCALES := [0.85, 1.0, 1.15]
const TOUCH_ALPHAS := [0.55, 1.0, 1.8]
static var touch_scale := 1.0
static var touch_alpha := 1.0
## How many more times the touch controls prompt "Up + Heavy" off the stage: the prompt stops once
## the recovery has been used this many times.
static var up_hints_left := 3
## The host's last room choices, used when they host the next room (rooms v1, polish 4): the teams
## chip (0 free-for-all, or 2 to 4 teams), the match length in minutes, the mode (a timed match or a
## battle royale) and a battle royale's lives.
const ROOM_TEAM_CHOICES := [0, 2, 3, 4]
const ROOM_MINUTES_MIN := 10
const ROOM_MINUTES_MAX := 15
static var room_teams := 0
static var room_minutes := 10
const ROOM_MODES := ["timed", "royale"]
static var room_mode := "timed"
static var room_lives := 3
## Battle royale (docs/design/battle-royale-v1.md): how many fighters an offline one has (you and
## the CPUs) and the lives each gets.
const ROYALE_FIGHTERS_MIN := 4
const ROYALE_FIGHTERS_MAX := 15
const ROYALE_LIVES_MIN := 1
const ROYALE_LIVES_MAX := 5
static var royale_fighters := 8
static var royale_lives := 3

static var _loaded := false


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	player_name = clean_name(str(cfg.get_value("player", "name", "")))
	character = str(cfg.get_value("player", "character", "shahn"))
	arena = str(cfg.get_value("player", "arena", "rooftops"))
	custom = str(cfg.get_value("player", "custom", ""))
	max_fps = int(cfg.get_value("graphics", "max_fps", 60))
	if not FPS_CHOICES.has(max_fps):
		max_fps = 60
	effects = bool(cfg.get_value("graphics", "effects", true))
	flashes = bool(cfg.get_value("graphics", "flashes", true))
	haptics = bool(cfg.get_value("touch", "haptics", true))
	up_hints_left = clampi(int(cfg.get_value("touch", "up_hints_left", 3)), 0, 3)
	show_hitboxes = bool(cfg.get_value("graphics", "show_hitboxes", false))
	# Settings saved before version 2 had the debug hitboxes on by default: turn them off once.
	if int(cfg.get_value("player", "settings_version", 1)) < SETTINGS_VERSION:
		show_hitboxes = false
	follow_camera = bool(cfg.get_value("graphics", "follow_camera", true))
	seen_help = bool(cfg.get_value("player", "seen_help", false))
	show_debug = bool(cfg.get_value("graphics", "show_debug", false))
	music_volume = clampf(float(cfg.get_value("sound", "music", 0.7)), 0.0, 1.0)
	effects_volume = clampf(float(cfg.get_value("sound", "effects", 0.9)), 0.0, 1.0)
	touch_scale = _one_of(float(cfg.get_value("touch", "scale", 1.0)), TOUCH_SCALES)
	touch_alpha = _one_of(float(cfg.get_value("touch", "alpha", 1.0)), TOUCH_ALPHAS)
	room_teams = room_teams_choice(int(cfg.get_value("room", "teams", 0)))
	room_minutes = room_minutes_choice(int(cfg.get_value("room", "minutes", ROOM_MINUTES_MIN)))
	room_mode = room_mode_choice(str(cfg.get_value("room", "mode", "timed")))
	room_lives = room_lives_choice(int(cfg.get_value("room", "lives", 3)))
	royale_fighters = clampi(int(cfg.get_value("royale", "fighters", 8)), ROYALE_FIGHTERS_MIN, ROYALE_FIGHTERS_MAX)
	royale_lives = clampi(int(cfg.get_value("royale", "lives", 3)), ROYALE_LIVES_MIN, ROYALE_LIVES_MAX)


## A saved team choice if it is one of the mode chips' (0, 2, 3, 4), else free-for-all.
static func room_teams_choice(value: int) -> int:
	return value if ROOM_TEAM_CHOICES.has(value) else 0


## A saved match length kept to the lobby slider's 10 to 15 minutes.
static func room_minutes_choice(value: int) -> int:
	return clampi(value, ROOM_MINUTES_MIN, ROOM_MINUTES_MAX)


## A saved mode if it is one the lobby has, else the timed match.
static func room_mode_choice(id: String) -> String:
	return id if ROOM_MODES.has(id) else "timed"


## A saved number of lives kept to the lobby slider's 1 to 5.
static func room_lives_choice(value: int) -> int:
	return clampi(value, ROYALE_LIVES_MIN, ROYALE_LIVES_MAX)


## Remembers the host's mode and lives and saves them if they changed.
static func remember_room_mode(mode: String, lives: int) -> void:
	var m := room_mode_choice(mode)
	var l := room_lives_choice(lives)
	if m == room_mode and l == room_lives:
		return
	room_mode = m
	room_lives = l
	save()


## Remembers the host's choice (the lobby's team chips or minutes slider) and saves it if it changed.
static func remember_room(teams: int, minutes: int) -> void:
	var t := room_teams_choice(teams)
	var m := room_minutes_choice(minutes)
	if t == room_teams and m == room_minutes:
		return
	room_teams = t
	room_minutes = m
	save()


## The value if it is one of the choices, else the middle one (Medium).
static func _one_of(value: float, choices: Array) -> float:
	for c: float in choices:
		if is_equal_approx(c, value):
			return c
	return choices[1]


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", player_name)
	cfg.set_value("player", "character", character)
	cfg.set_value("player", "arena", arena)
	cfg.set_value("player", "custom", custom)
	cfg.set_value("graphics", "max_fps", max_fps)
	cfg.set_value("graphics", "effects", effects)
	cfg.set_value("graphics", "flashes", flashes)
	cfg.set_value("touch", "haptics", haptics)
	cfg.set_value("touch", "up_hints_left", up_hints_left)
	cfg.set_value("graphics", "show_hitboxes", show_hitboxes)
	cfg.set_value("player", "settings_version", SETTINGS_VERSION)
	cfg.set_value("graphics", "follow_camera", follow_camera)
	cfg.set_value("player", "seen_help", seen_help)
	cfg.set_value("graphics", "show_debug", show_debug)
	cfg.set_value("sound", "music", music_volume)
	cfg.set_value("sound", "effects", effects_volume)
	cfg.set_value("touch", "scale", touch_scale)
	cfg.set_value("touch", "alpha", touch_alpha)
	cfg.set_value("room", "teams", room_teams)
	cfg.set_value("room", "minutes", room_minutes)
	cfg.set_value("room", "mode", room_mode)
	cfg.set_value("room", "lives", room_lives)
	cfg.set_value("royale", "fighters", royale_fighters)
	cfg.set_value("royale", "lives", royale_lives)
	cfg.save(PATH)


## Puts the settings into effect (the frame cap; the arena reads the rest when it draws).
static func apply() -> void:
	Engine.max_fps = max_fps
	apply_audio()


## Makes the Music and Effects buses (once) and sets their volumes.
static func apply_audio() -> void:
	# The buses come from res://default_bus_layout.tres. Adding them here at run time is only a
	# fallback: on the web, Godot wires a bus added at run time into a loop with Master, and the
	# browser silences every sound that goes through a loop.
	for bus in ["Music", "Effects"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
	_set_volume("Music", music_volume)
	_set_volume("Effects", effects_volume)


static func _set_volume(bus: String, volume: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_mute(i, volume <= 0.001)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(volume, 0.001)))


## Letters, digits, spaces, '-' and '_', at most 12 characters (the server cleans names the same way).
static func clean_name(text: String) -> String:
	var out := ""
	for ch in text.strip_edges():
		if out.length() >= 12:
			break
		if (ch >= "A" and ch <= "Z") or (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch in [" ", "-", "_"]:
			out += ch
	return out.strip_edges()
