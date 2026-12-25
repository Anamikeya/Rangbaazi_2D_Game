class_name SoundDirector
extends Node
## The game's sound, from the art packs' original audio (client/audio, see tools/import_audio.py)
## and a few small cues made from tones when the game starts (SynthSounds): each arena's music and
## ambience, each fighter's footsteps and whoosh, hits by strength, jumps, dodges, landings,
## parries, Guts, KOs, the countdown, the ring and clock warnings, the winner's jingle for the
## winning side (a whole team in a team match) and a lose sting for the rest, and the menus' and
## lobby's clicks. Presentation only: it watches the GameState the scene draws (practice, duel or
## room alike) and plays sounds when something changes; it never changes the state. Volumes are
## the Music and Effects buses (GameSettings).
##
## What it cannot see in the state is asked for by name: ui(kind), room_event(kind), sting(kind).

const STEP_FRAMES := 15 # a footstep every quarter second while running
const WARN_FRAMES := 600 # the last ten seconds tick
const START_FRAME := 50 # "FIGHT!" (ArenaView's start banner)
const LAUNCH_SPEED := 0.22 # metres a frame: a hit that sends someone off this fast whooshes
const SKIP_FRAMES := 30 # a jump of more frames than this is a new match, not a skipped frame

# Voices. A sound takes a free voice of its pool, or the pool's oldest: footsteps can only ever cut
# footsteps, and a KO, the countdown or a sting is never cut by the fight.
enum Pool { LOW, MAIN, STING, UI }
const POOL_SIZES: Array[int] = [4, 10, 3, 2]
const VOICES := 19 # the sum
const RETRIGGER_MS := 40 # the same sound again this soon is one louder sound, not two
const OTHERS_LOUD := 6 # fighters besides you whose fight sounds are heard on one frame

# Place: sounds away from the listener (you, or the middle of the fight when watching) are quieter
# and, off the web, to one side.
const FALLOFF_DB := 0.7 # per metre
const FALLOFF_MAX := 12.0
const FAR_METRES := 14.0 # past this, another fighter's steps, jumps and landings are not played
const CROWD_STEP_METRES := 6.0 # in a room of more than four, steps are heard only this close
const PAN_METRES := 12.0 # this far to one side is as far as the pan goes
const PAN_REACH := 0.45 # of the screen's width: at most about three quarters to one side
const PANNED_GAIN := 6.0 # an AudioStreamPlayer2D in the middle is 6 dB under a plain player

const MUSIC_SLEW := 40.0 # dB per second
const WIN_DUCK_DB := -14.0
const WIN_DUCK_MS := 3500
const HIT_DUCK_DB := -5.0
const HIT_DUCK_MS := 250
const HIT_DUCK_EVERY_MS := 600

var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _jingle: AudioStreamPlayer # a fighter's jingle: one at a time, a new one replaces the old
var _voices: Array = [] # AudioStreamPlayer2D where sounds are panned, AudioStreamPlayer otherwise
var _voice_started := PackedInt64Array()
var _voice_stream: Array[AudioStream] = []
var _pool_from := PackedInt32Array()
var _panned := false
var _streams: Dictionary = {} # path -> AudioStream (or null)
var _named: Dictionary = {} # sound name -> AudioStream (or null)
var _foley: Dictionary = {} # "step" / "swish" -> { character -> AudioStream }
var _weapon_names := PackedStringArray()
var _last_start: Dictionary = {} # AudioStream -> msec it last started
var _last_voice: Dictionary = {} # AudioStream -> the voice it started on
var _said: Dictionary = {} # ui / sting / room kind -> msec, for the ones that are rate-limited
var _scene := ""
var _music_base := 0.0
var _ambience_base := -8.0
var _duck_db := 0.0
var _duck_until := 0
var _hit_duck_at := 0
var _result_ms := -100000 # when the match's own result sting played

var _seen: Array[Seen] = []
var _seen_frame := -1
var _was_over := false
var _result_played := false # this match's result sting has played (it is not played twice)
var _ready_played := false
var _ready_frame := 0
var _ready_ms := -100000
var _last_warn_tick := -1
var _bursting: Array = [] # what could burst last frame (BurstWatch.snapshot)
## The level's half width plus 1 m (BurstWatch.bursts), set by the scene: 25 on the big level.
var arena_half := BurstWatch.ARENA_HALF
## Where the camera looks (metres), if the scene sets it: the listener when nobody is "you".
var camera_x := NAN
var _listener_x := 0.0
var _last_few := ArenaView.LastFew.new() # a battle royale's "5 LEFT", "FINAL 3", "FINAL DUEL"
var _crates := 0 # weapon crates resting on the stage last frame
var _boxes := 0 # crates on the stage or falling
var _landed := 0 # the same two, counted this frame (_count_props)
var _all_boxes := 0
var _box_x := 0.0 # where a crate is falling (metres)
var _your_kos := 0
var _streak := 0
var _streak_frame := -100000
var _others_loud := 0
var _hit_near := false
var _picked := false # a fighter took a weapon on this frame
var _crowd := 0 # fighters a crowd swing (a bat) sweet-spotted on this frame
var _holes := 0 # black holes pulling last frame

## Nothing plays while this is set (the app is in the background, the tab is hidden).
var suspended := false
var _js_visibility: JavaScriptObject

## For tests: when on, every cue asked for is noted in `trace` (its name), heard or not.
var trace_on := false
var trace := PackedStringArray()


## What was seen of one fighter on the last frame.
class Seen:
	var action := 0
	var grounded := false
	var falls := 0
	var heard_falls := 0 # the most falls heard: a KO that rollback takes back is not heard again
	var x := 0
	var y := 0
	var vy := 0
	var armor := 0
	var steps := 0
	var weapon := 0
	var action_frame := 0
	var hit_count := 0
	var josh := 0
	var air_jumps := 0
	var slow := 0
	var root := 0
	var dot := 0
	var hit_at := -100000
	var tick_at := -100000
	var jump_at := -100000
	var launch := false
	var odd_shot := false
	var bucket := 0
	var flat := false
	var grab_phase := 0 # special powers v1
	var holding := 0
	var held_by := 0
	var grip := 0
	var thrown := false

	func take(f: Fighter) -> void:
		action = f.action
		grounded = f.grounded
		falls = f.falls
		heard_falls = maxi(heard_falls, f.falls)
		x = f.pos_x
		y = f.pos_y
		armor = f.armor_frames
		weapon = f.weapon
		action_frame = f.action_frame
		hit_count = f.hit_count
		josh = f.josh
		air_jumps = f.air_jumps_left
		slow = f.slow_frames
		root = f.root_frames
		dot = f.dot_frames
		bucket = f.bucket_frames
		flat = FighterPainter.is_flat(f)
		grab_phase = f.grab_phase
		holding = f.holding
		held_by = f.held_by
		grip = f.grip_frames
		thrown = f.thrown_by != 0


func _ready() -> void:
	GameSettings.apply_audio()
	_music = _player("Music")
	_ambience = _player("Music")
	_ambience.volume_db = _ambience_base
	_jingle = _player("Effects")
	# Panning: off the web the fight's voices are 2D players around a listener of our own (nothing
	# else in the game uses 2D sound). On the web sounds play as browser samples: plain players
	# there, and distance is heard as loudness only.
	_panned = not OS.has_feature("web")
	if _panned:
		var listener := AudioListener2D.new()
		add_child(listener)
		listener.make_current()
	for pool in POOL_SIZES.size():
		_pool_from.append(_voices.size())
		for i in POOL_SIZES[pool]:
			if _panned and pool <= Pool.MAIN:
				var p := AudioStreamPlayer2D.new()
				p.bus = _bus("Effects")
				p.max_distance = 1000000.0
				p.attenuation = 1.0
				p.panning_strength = 2.0
				add_child(p)
				_voices.append(p)
			else:
				_voices.append(_player("Effects"))
			_voice_started.append(0)
			_voice_stream.append(null)
	_pool_from.append(_voices.size())
	if OS.has_feature("web"):
		# A hidden tab: the browser tells the page (focus notifications don't come for it).
		var document := JavaScriptBridge.get_interface("document")
		if document != null:
			_js_visibility = JavaScriptBridge.create_callback(_on_page_visibility)
			document.addEventListener("visibilitychange", _js_visibility)


func _bus(bus: String) -> String:
	return bus if AudioServer.get_bus_index(bus) >= 0 else "Master"


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = _bus(bus)
	add_child(p)
	return p


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			set_suspended(true)
		NOTIFICATION_APPLICATION_RESUMED:
			set_suspended(false)
		NOTIFICATION_PREDELETE:
			_stop_synth() # freed without ever leaving the tree: the worker must not outlive us


func _on_page_visibility(_args: Array) -> void:
	var document := JavaScriptBridge.get_interface("document")
	set_suspended(document != null and bool(document.hidden))


## Silence while the game is in the background: the music is held where it is and nothing new
## plays. The director calls it itself when the app is paused or the page is hidden.
func set_suspended(on: bool) -> void:
	if on == suspended or _music == null:
		return
	suspended = on
	_music.stream_paused = on
	_ambience.stream_paused = on
	_jingle.stream_paused = on
	if on:
		for voice in _voices:
			voice.stop()
	else:
		# Back: the music comes up from quiet (_process), so it doesn't pop.
		_music.volume_db = -30.0
		_ambience.volume_db = -30.0


## Art pack v11 brought eight fighters and eight arenas and no sound. Until they have their own,
## each borrows another's: a fighter its footstep, whoosh and victory jingle, an arena (by its art
## folder) its music and ambience. The new Harsh is among them: the monkey's own sounds, which his
## id used to name, are gone from client/audio (tools/import_audio.py, DROPPED). Take an entry out
## when its own files arrive.
const FIGHTER_SOUNDS := {
	"veer": "sarthak", "dewashish": "siraj", "harsh": "devanshu", "sanjana": "artha",
	"shalini": "akmal", "shruti": "manish", "raj": "rajat", "jisoo": "rishabh",
}
const ARENA_SOUNDS := {
	"veer": "siraj", "dewashish": "unnati", "harsh": "devanshu", "sanjana": "simran",
	"shalini": "akmal", "shruti": "manish", "raj": "ankit", "jisoo": "faizal",
}


## The fighter whose footstep, whoosh and jingle this one (or a mixed fighter's head) uses.
static func fighter_sounds(character: String) -> String:
	var id := ArtLibrary.look(character)
	return str(FIGHTER_SOUNDS.get(id, id))


## The art folder whose music and ambience an arena uses.
static func arena_sounds(folder: String) -> String:
	return str(ARENA_SOUNDS.get(folder, folder))


## Sets the background: "menu", or an arena's art folder (its music and ambience). Restarts the
## loops only when the place changes.
func set_scene(scene: String) -> void:
	if scene == _scene:
		return
	_scene = scene
	var folder := "shahn" if scene == "menu" else arena_sounds(scene)
	_loop(_music, "res://audio/music/%s.wav" % folder)
	if scene == "menu":
		_ambience.stop()
		_ambience.set_meta("loop", false)
	else:
		_loop(_ambience, "res://audio/ambience/%s.wav" % folder)
	_music_base = -6.0 if scene == "menu" else 0.0
	_music.volume_db = _music_base
	_ambience.volume_db = _ambience_base
	_duck_until = 0


func _loop(player: AudioStreamPlayer, path: String) -> void:
	var stream := _stream(path)
	if stream == null:
		player.stop()
		player.set_meta("loop", false)
		return
	player.set_meta("loop", true)
	if player.stream != stream or not player.playing:
		player.stream = stream
		player.play()


## On the web, Godot plays sounds as browser samples and the music and ambience don't loop there
## (the track plays once, then silence), so a loop that has stopped is started again here. The
## music also dips under the result jingle and, briefly, under a big hit or a boom.
func _process(delta: float) -> void:
	if suspended or _music == null:
		return
	if _music.stream != null and bool(_music.get_meta("loop", false)) and not _music.playing:
		_music.play()
	if _ambience.stream != null and bool(_ambience.get_meta("loop", false)) and not _ambience.playing:
		_ambience.play()
	var duck := _duck_db if Time.get_ticks_msec() < _duck_until else 0.0
	var step := MUSIC_SLEW * delta
	if _music.volume_db != _music_base + duck:
		_music.volume_db = move_toward(_music.volume_db, _music_base + duck, step)
	if _ambience.volume_db != _ambience_base + duck:
		_ambience.volume_db = move_toward(_ambience.volume_db, _ambience_base + duck, step)


func _duck(db: float, ms: int) -> void:
	var now := Time.get_ticks_msec()
	if now < _duck_until and _duck_db < db:
		return # a deeper dip is on
	_duck_db = db
	_duck_until = now + ms


## The dip under a heavy hit or a boom near the listener: at most one every HIT_DUCK_EVERY_MS, so a
## crowd doesn't pump the music.
func _hit_duck() -> void:
	var now := Time.get_ticks_msec()
	if now - _hit_duck_at > HIT_DUCK_EVERY_MS:
		_hit_duck_at = now
		_duck(HIT_DUCK_DB, HIT_DUCK_MS)


# --- Asking for a sound by name. ---

## A one-shot sound effect: client/audio/sfx/<name>.wav, or one of SynthSounds.NAMES. ("click" is
## the menus' tap, the same as ui("click").)
func play(name: String, volume_db := 0.0, pitch := 1.0) -> void:
	if name == "click":
		ui("click")
		return
	_emit(name, Pool.MAIN, volume_db, pitch)


## A fighter's own foley: "step" or "swish".
func foley(character: String, kind: String, volume_db := 0.0) -> void:
	_foley_at(character, kind, Pool.MAIN, volume_db, randf_range(0.94, 1.06), 0.0)


## A fighter's jingle: when you pick them, and for the winner. Only one plays at a time.
func cheer(character: String) -> void:
	_cheer(character, -3.0)


## The menus' and panels' small sounds. kind: "click" (any button), "back" (leaving, closing),
## "toggle" (a switch or chip), "slide" (a slider or carousel moving, as often as it likes: at
## most one is heard every 50 ms), "error", "confirm", "tick" (a count stepping), "whoosh" (a
## panel sliding), "pop" (something appearing).
func ui(kind: String) -> void:
	match kind:
		"click":
			_emit("ui_click", Pool.UI, -8.0, 1.0)
		"back":
			_emit("ui_back", Pool.UI, -7.0, 1.0)
		"toggle":
			_emit("ui_toggle", Pool.UI, -9.0, 1.0)
		"slide":
			if _not_said("slide", 50):
				_emit("ui_tick", Pool.UI, -12.0, randf_range(0.96, 1.04))
		"tick":
			if _not_said("tick", 50):
				_emit("ui_tick", Pool.UI, -9.0, 0.8)
		"error":
			_emit("ui_error", Pool.UI, -7.0, 1.0)
		"confirm":
			_emit("ui_confirm", Pool.UI, -7.0, 1.0)
		"whoosh":
			_emit("whoosh", Pool.UI, -10.0, 0.9)
		"pop":
			_emit("pop", Pool.UI, -7.0, 1.0)


## What happens in a room's lobby. kind: "join" (someone came in), "leave", "chat" (a quick chat
## arrived; at most one is heard every 150 ms), "start" (the host started the match).
func room_event(kind: String) -> void:
	match kind:
		"join":
			_emit("join", Pool.UI, -7.0, 1.0)
		"leave":
			_emit("leave", Pool.UI, -10.0, 1.0)
		"chat":
			if _not_said("chat", 150):
				_emit("pop", Pool.UI, -6.0, randf_range(0.97, 1.05))
		"start":
			if _not_said("start", 600):
				_emit("start", Pool.STING, -4.0, 1.0)


## The big moments, for a scene that shows them. kind: "match_start" (the READY cue), "final_ko"
## (the blow that ends the match), "victory", "defeat", "result" (the result panel coming in), and
## the announcer's lines in a battle royale: "5 LEFT", "FINAL 3", "FINAL DUEL".
## The match's own cues (observe) are the same sounds, and one asked for twice is heard once.
func sting(kind: String) -> void:
	match kind:
		"match_start":
			_ready_cue()
		"final_ko":
			if _not_said("final_ko", 1500):
				_emit("final_ko", Pool.STING, 0.0, 1.0)
				_duck(HIT_DUCK_DB * 2.0, 700)
		"victory":
			# Not on top of the winner's jingle the match just played.
			if Time.get_ticks_msec() - _result_ms > 4000 and _not_said("victory", 1500):
				_emit("victory", Pool.STING, -2.0, 1.0)
				_duck(WIN_DUCK_DB, 1500)
		"defeat":
			if Time.get_ticks_msec() - _result_ms > 4000 and _not_said("defeat", 1500):
				lose_sting()
		"result":
			if _not_said("result", 1500):
				_emit("result", Pool.STING, -6.0, 1.0)
		# The knock-out that brings a line has its own KO, "out" and reward on the sting voices: the
		# line takes one of the menus' voices, idle in a fight, so it never cuts them.
		"5 LEFT":
			_emit("last_few", Pool.UI, -3.0, 1.0)
		"FINAL 3":
			_emit("last_few", Pool.UI, -2.0, 1.19)
		"FINAL DUEL":
			_emit("final_duel", Pool.UI, -1.0, 1.0)
			_duck(HIT_DUCK_DB * 2.0, 700)


## The lose sting: a falling phrase over the KO sound, low and slow.
func lose_sting() -> void:
	_emit("defeat", Pool.STING, -3.0, 1.0)
	_emit("ko", Pool.STING, -7.0, 0.6)


## The lobby's small confirmations: you joined a team, the link was copied.
func team_joined() -> void:
	ui("confirm")


func copied() -> void:
	ui("toggle")


## True (and noted) unless `kind` was said less than `ms` ago.
func _not_said(kind: String, ms: int) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_said.get(kind, -100000)) < ms:
		return false
	_said[kind] = now
	return true


func _ready_cue() -> void:
	if Time.get_ticks_msec() - _ready_ms < 1500:
		return
	_ready_ms = Time.get_ticks_msec()
	_emit("ready", Pool.STING, -2.0, 1.0)


func _cheer(character: String, volume_db: float) -> void:
	if trace_on:
		trace.append("cheer")
	if suspended or _jingle == null:
		return
	var stream := _stream("res://audio/cheer/%s.wav" % fighter_sounds(character))
	if stream == null:
		return
	_jingle.stop()
	_jingle.stream = stream
	_jingle.volume_db = volume_db
	if is_inside_tree():
		_jingle.play()


# --- Voices. ---

func _emit(name: String, pool: int, volume_db: float, pitch: float, pan := 0.0) -> void:
	if trace_on:
		trace.append(name)
	if suspended or _voices.is_empty():
		return
	if not _named.has(name):
		_named[name] = SynthSounds.stream(name) if SynthSounds.has(name) else _stream("res://audio/sfx/%s.wav" % name)
	_start(_named[name], pool, volume_db, pitch, pan)


func _foley_at(character: String, kind: String, pool: int, volume_db: float, pitch: float, pan: float) -> void:
	if trace_on:
		trace.append(kind)
	if suspended or _voices.is_empty():
		return
	if not _foley.has(kind):
		_foley[kind] = {}
	var by_character: Dictionary = _foley[kind]
	if not by_character.has(character):
		by_character[character] = _stream("res://audio/foley/%s.%s.wav" % [fighter_sounds(character), kind])
	_start(by_character[character], pool, volume_db, pitch, pan)


func _start(stream: AudioStream, pool: int, volume_db: float, pitch: float, pan: float) -> void:
	if stream == null:
		return
	var now := Time.get_ticks_msec()
	var panned := _panned and pool <= Pool.MAIN
	var level := volume_db + (PANNED_GAIN if panned else 0.0)
	# The same sound twice within a moment (two fighters landing together, a click asked for
	# twice): one sound, a little louder.
	if now - int(_last_start.get(stream, -100000)) < RETRIGGER_MS:
		var k := int(_last_voice.get(stream, -1))
		if k >= 0 and _voice_stream[k] == stream:
			# Never quieter: a far fighter's copy of your own sound must not pull yours down.
			var playing: float = _voices[k].volume_db
			_voices[k].volume_db = maxf(playing, minf(maxf(playing, level) + 1.5, level + 4.5))
		return
	var from := _pool_from[pool]
	var to := _pool_from[pool + 1]
	var pick := from
	for k in range(from, to):
		if not _voices[k].playing:
			pick = k
			break
		if _voice_started[k] < _voice_started[pick]:
			pick = k
	var voice = _voices[pick]
	voice.stream = stream
	voice.volume_db = level
	voice.pitch_scale = pitch
	if is_inside_tree(): # (not in a headless test, whose tree never starts)
		if panned:
			voice.position = Vector2(clampf(pan, -1.0, 1.0) * get_viewport().get_visible_rect().size.x * PAN_REACH, 0.0)
		voice.play()
	_voice_started[pick] = now
	_voice_stream[pick] = stream
	_last_start[stream] = now
	_last_voice[stream] = pick


func _stream(path: String) -> AudioStream:
	if not _streams.has(path):
		# One the warm-up asked for is taken from it (waiting for it if it is still loading).
		if _requested.has(path):
			_requested.erase(path)
			_streams[path] = ResourceLoader.load_threaded_get(path) as AudioStream
		else:
			_streams[path] = load(path) if ResourceLoader.exists(path) else null
	return _streams[path]


# --- Warm-up: loading sounds ahead of time, so the first shot of a weapon doesn't stop the match. ---
# Loading one sound takes 10 to 60 ms on a phone. warm_all() names every effect, footstep and jingle
# when the game starts; they load on worker threads, a few at a time, and pump() collects them. On a
# build without threads (the web) pump() loads them a few ms a frame instead, only while nobody is
# playing (see _pump_unthreaded). The made sounds (SynthSounds) are worked out on a worker thread
# the same way, or within those few ms; one that is needed before then is made on the spot.

const WARM_FOLDERS: Array[String] = ["res://audio/sfx", "res://audio/foley", "res://audio/cheer"]
const WARM_AT_ONCE := 4
const WARM_BUDGET_USEC := 3000 # without threads: no more is started in a frame once this is spent

var _to_warm: Array[String] = []
var _requested: Dictionary = {} # path -> true: loading on a worker thread
var _synth_left: Array[String] = [] # still to make without threads, the first to make last
var _synth_task := -1
var _synth_made: Dictionary = {} # name -> bytes, from the worker thread (under _synth_lock)
var _synth_lock := Mutex.new()
var _synth_stop := false
var _synth_waiting := 0


func warm_all() -> void:
	for folder in WARM_FOLDERS:
		for file in DirAccess.get_files_at(folder):
			# An exported build lists "<name>.wav.import"; the editor lists both.
			var path := "%s/%s" % [folder, file.trim_suffix(".import")]
			if path.ends_with(".wav") and not _streams.has(path) and not _to_warm.has(path):
				_to_warm.append(path)
	if _synth_task >= 0 or not _synth_left.is_empty():
		return
	var missing: Array[String] = []
	for name in SynthSounds.NAMES:
		if not SynthSounds.is_ready(name):
			missing.append(name)
	if missing.is_empty():
		return
	if ArtLibrary.threaded():
		_synth_waiting = missing.size()
		_synth_stop = false
		_synth_task = WorkerThreadPool.add_task(_make_synth.bind(missing), false, "Making the small sounds")
	else:
		missing.reverse()
		_synth_left = missing


## On a worker thread: only SynthSounds.bytes (a pure function) and the locked dictionary.
func _make_synth(names: Array[String]) -> void:
	for name in names:
		if _synth_stop:
			return
		var data := SynthSounds.bytes(name)
		_synth_lock.lock()
		_synth_made[name] = data
		_synth_lock.unlock()


func _collect_synth() -> void:
	if _synth_task < 0:
		return
	var done := WorkerThreadPool.is_task_completed(_synth_task)
	if done:
		WorkerThreadPool.wait_for_task_completion(_synth_task)
		_synth_task = -1
	_synth_lock.lock()
	for name: String in _synth_made:
		SynthSounds.adopt(name, _synth_made[name])
		_synth_waiting -= 1
	_synth_made.clear()
	_synth_lock.unlock()
	if done:
		_synth_waiting = 0


func _exit_tree() -> void:
	_stop_synth()


func _stop_synth() -> void:
	if _synth_task >= 0:
		_synth_stop = true
		WorkerThreadPool.wait_for_task_completion(_synth_task)
		_synth_task = -1
		_synth_waiting = 0


## Every frame, from the scene.
func pump(idle: bool) -> void:
	if not ArtLibrary.threaded():
		_pump_unthreaded(idle)
		return
	_collect_synth()
	for path: String in _requested.keys():
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_stream(path)
	while _requested.size() < WARM_AT_ONCE and not _to_warm.is_empty():
		var path: String = _to_warm.pop_back()
		if not _streams.has(path) and ResourceLoader.load_threaded_request(path) == OK:
			_requested[path] = true


## Without threads (the web): sounds are made and loaded on the main thread whenever nobody is
## playing: the scene's idle screens, and by the director's own account a lobby or wait (no match
## watched), the READY countdown and the result. So a match opened from a link, which never shows
## the menu, is still warmed before its first blow. Short ones go several to a frame, within
## WARM_BUDGET_USEC; a long one has a frame to itself.
func _pump_unthreaded(idle: bool) -> void:
	if not (idle or _seen.is_empty() or _was_over or _seen_frame < START_FRAME):
		return
	var began := Time.get_ticks_usec()
	while true:
		if not _synth_left.is_empty():
			SynthSounds.stream(_synth_left.pop_back())
		elif not _to_warm.is_empty():
			_stream(_to_warm.pop_back())
		else:
			return
		if Time.get_ticks_usec() - began >= WARM_BUDGET_USEC:
			return


## How many sounds are still to load or make.
func warming() -> int:
	return _to_warm.size() + _requested.size() + _synth_left.size() + _synth_waiting


# --- The match, watched. ---

## Plays what changed since the last frame. characters: each fighter's art id; you: the local
## fighter (their sounds are full volume and in the middle; the others' fall away with distance)
## or -1; frames_left: the room clock, or -1; rules: the match's (for who is on whose team at the
## result, the ring, health and lives), or null.
func observe(state: GameState, characters: PackedStringArray, you: int, frames_left: int, rules: MatchRules = null) -> void:
	if state == null:
		_seen.clear()
		_was_over = false
		_result_played = false
		_ready_played = false
		_last_few.step(null, null)
		return
	if suspended or state.frame == _seen_frame:
		return
	# It knows a new match and a late joiner by itself, so it is asked before the fresh start below:
	# a room that stalled for a second still says who is left.
	var line := _last_few.step(state, rules)
	if line != "":
		sting(line)
	if rules != null and rules.time_limit_frames <= 0:
		frames_left = -1 # no clock: a room's frames say 0 left, which is not the last second
	var before := _seen_frame
	var count := state.fighters.size()
	# A few frames skipped (a room catching up) are heard as one step: the KO, the hit, the boom
	# in them still play. Only a new match, or a long gap, starts from nothing.
	var gap := state.frame - before
	var fresh := _seen.size() != count or gap < 0 or gap > SKIP_FRAMES
	_seen_frame = state.frame
	if you >= count:
		you = -1
	if fresh:
		_seen.clear()
		for f in state.fighters:
			var s := Seen.new()
			s.take(f)
			_seen.append(s)
		_was_over = state.match_over
		_result_played = false
		_bursting = BurstWatch.snapshot(state)
		_count_props(state)
		_crates = _landed
		_boxes = _all_boxes
		_your_kos = state.fighters[you].kos if you >= 0 else 0
		_streak = 0
		_streak_frame = -100000
		_last_warn_tick = -1
		# A match that took the last one's place (play again, a rematch) says READY again.
		if gap < 0:
			_ready_played = false
		if state.frame < START_FRAME and not _ready_played and not state.match_over:
			_ready_played = true
			_ready_frame = state.frame
			_ready_cue() # "READY?"
		return

	# The countdown: two beats after READY, then "FIGHT!" as the banner pops.
	if not state.match_over and before < START_FRAME:
		if state.frame >= START_FRAME:
			_emit("go", Pool.STING, -1.0, 1.0)
		else:
			for beat: int in [START_FRAME / 3, START_FRAME * 2 / 3]:
				if before < beat and state.frame >= beat and beat - _ready_frame >= 10:
					_emit("beep", Pool.STING, -6.0, 1.0)
					break

	_listener_x = _listener(state, you)
	_others_loud = 0
	_hit_near = false
	_picked = false
	_crowd = 0
	var fell := false
	# You first, so that a crowd never uses up the voices your own sounds need.
	if you >= 0:
		fell = _watch(state, you, characters, true, gap, rules)
	for i in count:
		if i != you and _watch(state, i, characters, false, gap, rules):
			fell = true

	# Your KO: three rising notes, higher for each one soon after the last.
	if you >= 0:
		var kos := state.fighters[you].kos
		if kos > _your_kos:
			_streak = mini(_streak + 1, 4) if state.frame - _streak_frame <= 240 else 0
			_streak_frame = state.frame
			_emit("ko_reward", Pool.STING, 1.0, pow(2.0, _streak * 2.0 / 12.0))
		# The most seen: in an online duel a guessed KO can be taken back, then happen.
		_your_kos = maxi(_your_kos, kos)

	if _crowd >= 2:
		_emit("roar", Pool.STING, -2.0, 1.0) # HOME RUN!
	_watch_bursts(state, gap)
	_watch_holes(state)
	_watch_crates(state)
	_watch_clock(state, frames_left)
	_watch_ring(state, before, rules)
	_watch_health(state, before, you, rules)
	if _hit_near:
		_hit_duck()

	if state.match_over and not _was_over and not _result_played:
		_result_played = true
		# The result (rooms v1, polish 2): the winner's jingle for the winning side (in a team match
		# the whole winning team) and for anyone watching; the lose sting for the rest. The music
		# steps back for it.
		if fell:
			sting("final_ko")
		var winner := state.winner_index
		_result_ms = Time.get_ticks_msec()
		_duck(WIN_DUCK_DB, WIN_DUCK_MS)
		match result_sting(state, rules, you):
			"win":
				_cheer(characters[winner] if winner < characters.size() else "shahn", 1.0)
			"lose":
				lose_sting()
			_:
				_emit("result", Pool.STING, -4.0, 1.0)
	_was_over = state.match_over


## Where the listener is (metres): you; or, with nobody as "you", where the camera looks if the
## scene said, or else the middle of the fighters still in.
func _listener(state: GameState, you: int) -> float:
	if you >= 0:
		return Fx.to_float(state.fighters[you].pos_x)
	if not is_nan(camera_x):
		return camera_x
	var sum := 0.0
	var n := 0
	for f in state.fighters:
		if f.is_active():
			sum += Fx.to_float(f.pos_x)
			n += 1
	return sum / n if n > 0 else 0.0


## How much quieter a sound this far from the listener is (dB, 0 or less).
static func falloff(metres: float) -> float:
	return -minf(absf(metres) * FALLOFF_DB, FALLOFF_MAX)


## How hard a hit was, 0 (a jab) to 1 (the heaviest): from its hit-stop and the Josh it added.
static func hit_strength(hit_stop: int, damage: int) -> float:
	return clampf(maxf((hit_stop - 4) / 6.0, damage / 24.0), 0.0, 1.0)


## The hit sample's pitch for a hit this hard (before the random spread): a jab is bright, a heavy
## blow low.
static func hit_pitch(strength: float) -> float:
	return lerpf(1.18, 0.8, strength)


## One fighter's sounds. True if they were knocked out on this frame.
func _watch(state: GameState, i: int, characters: PackedStringArray, is_you: bool, gap: int, rules: MatchRules) -> bool:
	var f := state.fighters[i]
	var s := _seen[i]
	var who := characters[i] if i < characters.size() else "shahn"
	var dx := 0.0 if is_you else Fx.to_float(f.pos_x) - _listener_x
	var near := 0.0 if is_you else -2.0 + falloff(dx)
	var pan := dx / PAN_METRES
	var close := is_you or absf(dx) <= FAR_METRES
	var vy := (f.pos_y - s.y) / gap
	var same_life := f.falls == s.falls
	if f.is_active() and (is_you or _others_loud < OTHERS_LOUD):
		var loud := false
		var attacking := f.action == Fighter.Action.ATTACK
		var firing := WeaponTable.ROWS[Weapons.row_of_move(f.move) if attacking else 0]
		var release: int = firing[WeaponTable.C_S]
		var repeats: bool = (firing[WeaponTable.C_INTERVAL] > 0 or firing[WeaponTable.C_USE] == WeaponTable.USE_SPRAY) and f.weapon != Weapons.NONE
		if attacking and (s.action != Fighter.Action.ATTACK or f.action_frame < s.action_frame):
			# A weapon's own sound as its move starts; a repeating one is heard shot by shot instead.
			if repeats:
				pass
			elif firing[WeaponTable.C_ID] != 0 and f.weapon != Weapons.NONE:
				_emit(_weapon_sound(f.weapon), Pool.MAIN, near, randf_range(0.96, 1.04), pan)
			elif f.move == MoveData.Id.WEAPON_THROW:
				_foley_at(who, "swish", Pool.MAIN, near, randf_range(0.68, 0.74), pan) # a throw: a heavier swing
			else:
				_foley_at(who, "swish", Pool.MAIN if is_you else Pool.LOW, near, randf_range(0.94, 1.06), pan)
			loud = true
		# A repeating weapon (the Uzi, the Tommy Gun, the Minigun) plays its sound on every shot, and a
		# spray on every tick of its stream: its move has just reached its release frame, or has
		# looped back to it for the next one. Read from the fighter's move and frame, which a room
		# is sent too. Shot by shot the pitch wanders and the level rocks, so a burst isn't one note.
		if repeats and f.action_frame >= release and (s.action != Fighter.Action.ATTACK or s.action_frame < release or f.action_frame < s.action_frame):
			s.odd_shot = not s.odd_shot
			_emit(_weapon_sound(f.weapon), Pool.MAIN, near - 6.0 + (1.5 if s.odd_shot else -1.5), randf_range(0.9, 1.1), pan)
		if f.weapon != s.weapon and same_life:
			if f.weapon != Weapons.NONE:
				if not attacking:
					_emit("pickup", Pool.MAIN, near, 1.0, pan)
					_picked = true
			elif is_you and f.move != MoveData.Id.WEAPON_THROW:
				_emit("empty", Pool.MAIN, -3.0, 1.0) # it ran out, or was knocked from your hand
		# A hit, by how hard it was. hit_count goes up on every hit, so the second and third of a
		# multi-hit are heard too. Only a rise counts (a byte in a room, so across its wrap): in an
		# online duel a guessed hit that is taken back makes it fall, which is not a hit.
		var rose := (f.hit_count - s.hit_count) & 0xFF
		if rose > 0 and rose < 128 and same_life:
			if state.frame - s.hit_at >= 3:
				s.hit_at = state.frame
				_hit(f, s, is_you, near, pan)
				loud = true
			s.launch = true
			if f.last_hit_sweet and ArenaView._crowd_row(f.last_hit_weapon):
				_crowd += 1
			if s.bucket > 0 and f.bucket_frames == 0:
				_emit("clang", Pool.MAIN, near + 1.0, randf_range(0.95, 1.05), pan) # kicked off the head
			if f.last_hit_weapon == WeaponTable.PLANK:
				# Wood on a body; louder and lower when that swing was the plank's last (it snaps).
				var by := f.last_hit_by - 1
				var snapped := by >= 0 and by < state.fighters.size() and state.fighters[by].weapon == WeaponTable.PLANK \
					and state.fighters[by].weapon_supply <= 0
				_emit("crack", Pool.MAIN, near + (2.0 if snapped else -1.0), 0.8 if snapped else randf_range(0.92, 1.08), pan)
		elif rose == 0 and f.josh > s.josh and same_life and state.frame - s.tick_at >= 20 and (is_you or absf(dx) < 8.0):
			# Josh rising with no hit: poison, burn or the ring.
			s.tick_at = state.frame
			_emit("tick", Pool.LOW, -6.0 if is_you else -12.0 + falloff(dx), 1.0, pan)
		# Sent flying: a whoosh as the hit-stop lets go, lower the faster they go.
		if s.launch and not f.frozen_by_hit:
			if f.action != Fighter.Action.HITSTUN:
				s.launch = false
			elif f.pos_x != s.x or f.pos_y != s.y: # the first frame they move
				s.launch = false
				var speed := Vector2(Fx.to_float(f.pos_x - s.x), Fx.to_float(f.pos_y - s.y)).length() / gap
				if speed > LAUNCH_SPEED:
					var fast := clampf((speed - LAUNCH_SPEED) / 0.4, 0.0, 1.0)
					_emit("launch", Pool.MAIN, near - 4.0 + 4.0 * fast, lerpf(1.15, 0.75, fast), pan)
		_watch_power(f, s, who, is_you, near, pan, state.frame)
		if f.action == Fighter.Action.STUNNED and s.action != Fighter.Action.STUNNED:
			if f.stun_weapon == 0 and s.holding > 0:
				pass # their catch broke free: _watch_power's pop, not a parry's ring
			elif f.stun_weapon == 0:
				_emit("parry", Pool.MAIN, near + 2.0, 1.0, pan)
				_emit("ting", Pool.MAIN, near - 3.0, 1.2, pan)
			elif FighterPainter.is_flat(f):
				_emit("sub_drop", Pool.MAIN, near - 2.0, 1.2, pan) # flattened by a hammer
			else:
				_emit("zap", Pool.MAIN, near - 2.0, 0.7, pan) # held by a weapon
			loud = true
		if f.armor_frames > 0 and s.armor == 0:
			_emit("guts", Pool.MAIN, near, 1.0, pan)
		# A bucket going on over the head (a hollow bonk), and a pancake let up (a boing).
		if f.bucket_frames > 0 and s.bucket == 0:
			_emit("clang", Pool.MAIN, near - 3.0, 0.7, pan)
		if s.flat and not FighterPainter.is_flat(f) and f.action != Fighter.Action.HITSTUN:
			_emit("boing", Pool.MAIN, near - 2.0, randf_range(0.95, 1.08), pan)
		if f.action == Fighter.Action.DODGE and s.action != Fighter.Action.DODGE:
			_emit("whoosh", Pool.MAIN if is_you else Pool.LOW, near - 3.0, randf_range(0.95, 1.1), pan)
		# Statuses taking hold.
		if is_you or absf(dx) < 8.0:
			var quiet := near if is_you else near - 6.0
			if f.root_frames > 0 and s.root == 0:
				_emit("freeze", Pool.MAIN, quiet - 2.0, 1.0, pan)
			if f.dot_frames > 0 and s.dot == 0:
				_emit("sizzle", Pool.MAIN, quiet - 4.0, 1.0, pan)
			if f.slow_frames > 0 and s.slow == 0:
				_emit("hit", Pool.MAIN, quiet - 8.0, 0.6, pan)
		if close:
			if not f.grounded and s.grounded and vy > 0:
				_emit("jump", Pool.LOW, near - 4.0, 1.0, pan)
				s.jump_at = state.frame
			elif not f.grounded and not s.grounded and f.action == Fighter.Action.IDLE and state.frame - s.jump_at > 8 \
					and (f.air_jumps_left < s.air_jumps or (gap == 1 and s.action == Fighter.Action.IDLE and vy > 0 and vy - s.vy > Fx.ratio(1, 10))):
				# A jump in the air: higher, lighter. (A room is not sent air_jumps_left: there it is
				# told by the sudden rise.)
				_emit("jump", Pool.LOW, near - 5.0, 1.35, pan)
				s.jump_at = state.frame
			if f.grounded and not s.grounded:
				_emit("land", Pool.LOW, near - 6.0, 1.0, pan)
		var vx := absi(f.pos_x - s.x)
		if gap == 1 and f.grounded and f.action == Fighter.Action.IDLE and vx > Fx.ratio(3, 100):
			s.steps += 1
			if s.steps % STEP_FRAMES == 1 and (is_you or (close and (state.fighters.size() <= 4 or absf(dx) <= CROWD_STEP_METRES))):
				_foley_at(who, "step", Pool.LOW, near - 8.0, randf_range(0.94, 1.06), pan)
		elif gap == 1:
			s.steps = 0
		if loud and not is_you:
			_others_loud += 1
	else:
		s.launch = false
	# Back in after a KO.
	if s.action == Fighter.Action.RESPAWNING and f.is_active() and same_life:
		_emit("spawn", Pool.MAIN, -2.0 if is_you else -8.0 + falloff(dx), 1.0, pan)
	var fell := f.falls > s.heard_falls
	if fell:
		if is_you:
			_emit("ko", Pool.STING, 0.0, 1.0)
			_emit("sub_drop", Pool.STING, -2.0, 1.0)
			# Your last life (a match with lives; a room is not sent them, so they are counted).
			if rules != null and rules.time_limit_frames <= 0 and rules.stocks > 1 and rules.stocks - f.falls == 1:
				_emit("last_life", Pool.STING, -3.0, 1.0)
		else:
			_emit("ko", Pool.STING, -3.0 + falloff(dx) * 0.4, randf_range(0.94, 1.06))
	# Out of the match for good (not at its very end: the result sting says that).
	if f.action == Fighter.Action.ELIMINATED and s.action != Fighter.Action.ELIMINATED and not state.match_over:
		_emit("out", Pool.STING, -3.0 if is_you else -9.0, 1.0)
	s.take(f)
	s.vy = vy
	return fell


## A hit's sounds: the sample pitched and levelled by strength, a body under a middling one, the
## big hit and a low drop under a heavy one, an edge for a shot, a ring for a sweet spot.
## The special power's sounds (special powers v1, section 4), from sounds the game already has:
## the reach is a low swish; the catch a clap of hands (the pick-up) on a thud; the lift a low
## whoosh; each carried step a soft footfall; the throw a heavy swish (its launch whoosh comes with
## the hit, as for any launch); breaking free a pop and a boing; and each mash that counted a tick
## for the one who is held. Read from the grab's stage and who holds whom, which a room is sent.
func _watch_power(f: Fighter, s: Seen, who: String, is_you: bool, near: float, pan: float, frame: int) -> void:
	if f.grab_phase != s.grab_phase:
		match f.grab_phase:
			Powers.PHASE_REACH:
				_foley_at(who, "swish", Pool.MAIN, near - 1.0, randf_range(0.6, 0.66), pan)
			Powers.PHASE_LIFT:
				_emit("pickup", Pool.MAIN, near, 0.8, pan)
				_emit("thud", Pool.MAIN, near - 2.0, 1.1, pan)
				_emit("whoosh", Pool.MAIN, near - 5.0, 0.7, pan)
			Powers.PHASE_THROW:
				_foley_at(who, "swish", Pool.MAIN, near + 1.0, randf_range(0.52, 0.58), pan)
	elif f.grab_phase == Powers.PHASE_CARRY and f.grounded and f.pos_x != s.x and frame % CARRY_STEP == 0:
		_emit("land", Pool.LOW, near - 8.0, randf_range(0.7, 0.8), pan)
	if s.holding > 0 and f.holding == 0 and f.action == Fighter.Action.STUNNED and f.stun_weapon == 0:
		_emit("pop", Pool.MAIN, near, 0.9, pan)
		_emit("boing", Pool.MAIN, near - 3.0, 1.2, pan)
	# Each press that counted takes Powers.MASH_FRAMES off the grip, over the one a frame it loses anyway.
	if is_you and f.held_by != 0 and s.held_by == f.held_by and s.grip - f.grip_frames >= Powers.MASH_FRAMES / 2:
		_emit("tick", Pool.LOW, -5.0, randf_range(1.3, 1.5))


const CARRY_STEP := 20 # frames between a carrier's footfalls


func _hit(f: Fighter, s: Seen, is_you: bool, near: float, pan: float) -> void:
	var strength := hit_strength(f.hit_stop, f.josh - s.josh)
	var level := near - 4.0 + 6.0 * strength
	_emit("hit", Pool.MAIN, level, hit_pitch(strength) * randf_range(0.95, 1.05), pan)
	var by := f.last_hit_weapon
	var use: int = WeaponTable.ROWS[by][WeaponTable.C_USE] if by > 0 and by < WeaponTable.COUNT else WeaponTable.USE_NONE
	if use == WeaponTable.USE_SHOOT or use == WeaponTable.USE_SPRAY:
		_emit("zap", Pool.MAIN, level - 6.0, randf_range(0.9, 1.15), pan)
	if f.hit_stop >= 8 or strength >= 0.8:
		_emit("big_hit", Pool.MAIN, near - 2.0, 1.0, pan)
		_emit("sub_drop", Pool.MAIN, near - 3.0, 1.0, pan)
		if is_you:
			_emit("hurt", Pool.MAIN, -2.0, 1.0) # a big one landed on you
		if near > -6.0:
			_hit_near = true
	elif strength >= 0.34:
		_emit("thud", Pool.MAIN, level - 2.0, randf_range(0.92, 1.08), pan)
	if f.last_hit_sweet:
		_emit("ting", Pool.MAIN, near - 1.0, 1.0, pan)


func _weapon_sound(weapon: int) -> String:
	if _weapon_names.is_empty():
		for id in WeaponTable.COUNT:
			_weapon_names.append("weapon_%d" % id)
	return _weapon_names[weapon] if weapon >= 0 and weapon < _weapon_names.size() else "weapon_0"


## A boom for every burst (two on one frame are one louder boom); one that only opens is a soft
## pop. Over skipped frames a shot has moved on, so there only one whose kind is gone counts.
func _watch_bursts(state: GameState, gap: int) -> void:
	var booms := 0
	var pops := 0
	var at := 0.0
	if gap == 1:
		for b: Array in BurstWatch.bursts(_bursting, state, arena_half):
			if bool(b[4]) or bool(b[5]) or bool(b[6]): # a cloud opening, the Chicken popping in feathers, or a black hole put out
				pops += 1
			else:
				booms += 1
			at += float(b[0])
		_bursting = BurstWatch.snapshot(state)
	else:
		var now := BurstWatch.snapshot(state)
		for was: Array in _bursting:
			var still := false
			for b: Array in now:
				if int(b[2]) == int(was[2]) and int(b[3]) == int(was[3]) and int(b[4]) == int(was[4]):
					still = true
					break
			# A decoy is left out: whether it went off or sprang can't be told after the frame. A
			# quenching shot (Dark Energy) never bursts.
			if still or absf(float(was[0])) >= arena_half or int(was[2]) == Weapons.SHOT_DECOY or bool(was[8]):
				continue
			if bool(was[6]):
				pops += 1
			else:
				booms += 1
			at += float(was[0])
		_bursting = now
	if booms + pops == 0:
		return
	var dx := at / (booms + pops) - _listener_x
	var away := falloff(dx) * 0.5 # a blast carries
	if booms > 0:
		_emit("boom", Pool.MAIN, 2.0 + minf(4.0, booms - 1.0) + away, randf_range(0.95, 1.05), dx / PAN_METRES)
		if away > -3.0:
			_hit_near = true
	else:
		_emit("boom", Pool.MAIN, -8.0 + away, 1.6, dx / PAN_METRES)


## A black hole starting to pull: a rising whoosh.
func _watch_holes(state: GameState) -> void:
	var pulling := 0
	var at := 0.0
	for p in state.props:
		if p.kind == Weapons.PROP_SHOT and p.shot == Weapons.SHOT_HOLE and p.timer <= WeaponTable.ROWS[Weapons.shot_row(p)][WeaponTable.C_PULL_FRAMES]:
			pulling += 1
			at = Fx.to_float(p.pos_x)
	if pulling > _holes:
		var dx := at - _listener_x
		_emit("suck", Pool.MAIN, -1.0 + falloff(dx) * 0.4, 1.0, dx / PAN_METRES)
	_holes = pulling


func _count_props(state: GameState) -> void:
	_landed = 0
	_all_boxes = 0
	for p in state.props:
		if p.kind == Weapons.PROP_BOX:
			_all_boxes += 1
			if p.grounded:
				_landed += 1
			else:
				_box_x = Fx.to_float(p.pos_x)


## A crate whistles down, thumps as it lands and pops open when someone takes it.
func _watch_crates(state: GameState) -> void:
	_count_props(state)
	if _all_boxes > _boxes and _all_boxes > _landed:
		var dx := _box_x - _listener_x
		_emit("drop_whistle", Pool.LOW, -10.0 + falloff(dx) * 0.5, randf_range(0.95, 1.05), dx / PAN_METRES)
	if _landed > _crates:
		_emit("land", Pool.MAIN, -8.0, 0.7)
		_emit("thud", Pool.MAIN, -8.0, 0.8)
	if _all_boxes < _boxes and _picked:
		_emit("crate_pop", Pool.MAIN, -7.0, randf_range(0.96, 1.04)) # someone took one: it pops open
	_crates = _landed
	_boxes = _all_boxes


## The last ten seconds tick, each a little higher, and twice a second for the last three.
func _watch_clock(state: GameState, frames_left: int) -> void:
	if frames_left < 0 or frames_left > WARN_FRAMES or state.match_over:
		return
	var second := frames_left / 60
	var tick := frames_left / 30 if second < 3 else second * 2
	if tick != _last_warn_tick:
		_last_warn_tick = tick
		_emit("warning", Pool.STING, -8.0 if second < 3 and tick % 2 == 0 else -4.0, 1.0 + (10 - second) * 0.03)


## The ring (battle royale): five warning beats before it starts to close, each higher, then a
## siren as it moves.
func _watch_ring(state: GameState, before: int, rules: MatchRules) -> void:
	if rules == null or rules.ring_close_frames <= 0 or state.match_over:
		return
	var hold := rules.ring_hold_frames
	if before >= hold or state.frame < hold - 300:
		return
	if state.frame >= hold:
		_emit("siren", Pool.STING, -4.0, 1.0)
		return
	for k in range(4, -1, -1):
		var beat := hold - 300 + k * 60
		if before < beat and state.frame >= beat:
			_emit("warning", Pool.STING, -5.0, 1.0 + k * 0.05)
			return


## Your heartbeat when your health is low (a match with health): faster when it is nearly gone.
func _watch_health(state: GameState, before: int, you: int, rules: MatchRules) -> void:
	if you < 0 or rules == null or rules.health <= 0 or state.match_over or state.frame < START_FRAME:
		return
	var f := state.fighters[you]
	if not f.is_active():
		return
	var left := (rules.health - f.josh) * 100 / rules.health
	if left > 30:
		return
	var period := 32 if left <= 15 else 48
	if state.frame / period != before / period:
		_emit("heartbeat", Pool.MAIN, -5.0, 1.0)


## What this screen hears when the match ends: "win" if `you` (or a teammate of yours) won, or you
## are watching (-1) and someone did; "lose" if the other side won; "" for a draw. Static for tests.
static func result_sting(state: GameState, rules: MatchRules, you: int) -> String:
	var winner := state.winner_index
	if winner < 0:
		return ""
	if you < 0 or you >= state.fighters.size():
		return "win"
	var allied := winner == you if rules == null else Simulation.allies(rules, you, winner)
	return "win" if allied else "lose"
