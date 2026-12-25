class_name PhoneBench
extends RefCounted
## A self-running frame-rate test for the phone (and the desktop): `--bench[=fighters,seconds,arena,cast]`
## starts an offline battle royale straight from launch, you on Auto against CPUs, logs the usual
## [perf] lines, restarts the match if it ends early, and quits after the seconds are up, printing
## "[bench] done". Nothing is saved to the player's settings. Presentation only: the match is an
## ordinary offline one, so nothing here touches the sim.
##
## On Android the launch arguments come from the intent:
##   adb shell am start -n com.artificialinteractive.rangbazi/com.godot.game.GodotApp --esa command_line_params --bench=15,60
## or, as a fallback, from a file pushed before launch (deleted once read):
##   adb push bench.txt /sdcard/Android/data/com.artificialinteractive.rangbazi/files/bench.txt

const FLAG := "--bench"
const DEFAULT_FIGHTERS := 15
const DEFAULT_SECONDS := 60
const DEFAULT_ARENA := "rooftops"
const ANDROID_FILE := "/sdcard/Android/data/com.artificialinteractive.rangbazi/files/bench.txt"
const USER_FILE := "user://bench.txt"

var fighters := DEFAULT_FIGHTERS
var seconds := DEFAULT_SECONDS
var arena := DEFAULT_ARENA
## Fighters who are in the match for certain, "veer+dewashish": the first is you, the others the
## first CPUs (the rest are drawn at random as usual). For measuring with the strongmen carrying.
var cast := PackedStringArray()
var started_msec := 0
var restarts := 0


## The bench asked for at launch, or null. Reads the launch arguments, then the trigger files.
static func requested() -> PhoneBench:
	var spec := ""
	var found := false
	for arg: String in Array(OS.get_cmdline_args()) + Array(OS.get_cmdline_user_args()):
		if arg == FLAG or arg.begins_with(FLAG + "="):
			found = true
			spec = arg.substr(FLAG.length() + 1) if arg.length() > FLAG.length() else ""
			break
	if not found:
		for path in [ANDROID_FILE, USER_FILE]:
			if FileAccess.file_exists(path):
				var f := FileAccess.open(path, FileAccess.READ)
				if f != null:
					spec = f.get_as_text().strip_edges()
					f.close()
					DirAccess.remove_absolute(path) # one run per push
					found = true
					break
	if not found:
		return null
	return PhoneBench.parse(spec)


## "15,60,rooftops,veer+dewashish" (any part may be left out or empty; unknown fighters are dropped).
static func parse(spec: String) -> PhoneBench:
	var b := PhoneBench.new()
	var parts := spec.split(",")
	if parts.size() > 0 and parts[0].strip_edges().is_valid_int():
		b.fighters = clampi(int(parts[0]), GameSettings.ROYALE_FIGHTERS_MIN, GameSettings.ROYALE_FIGHTERS_MAX)
	if parts.size() > 1 and parts[1].strip_edges().is_valid_int():
		b.seconds = maxi(5, int(parts[1]))
	if parts.size() > 2 and parts[2].strip_edges() != "":
		b.arena = parts[2].strip_edges()
	if parts.size() > 3:
		for id: String in parts[3].split("+", false):
			if ArtLibrary.is_fighter(id.strip_edges()) and not b.cast.has(id.strip_edges()):
				b.cast.append(id.strip_edges())
	return b


## Sets the in-memory settings the bench match uses (never saved).
func apply_settings() -> void:
	GameSettings.royale_fighters = fighters
	GameSettings.royale_lives = 3
	if StageDefinition.by_id(arena, StageDefinition.SIZE_BIG) != null:
		GameSettings.arena = arena
	else:
		GameSettings.arena = DEFAULT_ARENA
	GameSettings.seen_help = true # no how-to-play card in the way
	if not cast.is_empty():
		GameSettings.character = cast[0]


func start(now_msec: int) -> void:
	started_msec = now_msec
	print("[bench] start: battle royale, %d fighters, %s, %d s, you on Auto" % [fighters, GameSettings.arena, seconds])


func finished(now_msec: int) -> bool:
	return now_msec - started_msec >= seconds * 1000
