extends TestCase
## The sound (SoundDirector, SynthSounds): the made sounds, which cue a change in the state asks
## for (read from the director's trace, so nothing needs to be heard), that skipped frames don't
## lose cues, the voice pools, and the named cues for menus, rooms and big moments. Presentation
## only: none of this reaches the sim.

const CAST: Array[String] = ["shahn", "shahn", "shahn", "shahn"]


func _director() -> SoundDirector:
	var sound := SoundDirector.new() # not in the tree: it notes its cues and plays nothing
	sound.trace_on = true
	return sound


func _count(sound: SoundDirector, name: String) -> int:
	var n := 0
	for cue in sound.trace:
		if cue == name:
			n += 1
	return n


## Two fighters standing 0.8 m apart, facing each other, with the director having seen frame 0.
func _pair(rules: MatchRules, sound: SoundDirector, you := 0) -> GameState:
	var state := Simulation.create_initial_state(rules, 2, 1)
	state.fighters[1].pos_x = state.fighters[0].pos_x + Fx.ratio(8, 10)
	state.fighters[1].pos_y = state.fighters[0].pos_y
	state.fighters[0].facing = 1
	sound.observe(state, PackedStringArray(CAST), you, -1, rules)
	return state


func _step(state: GameState, rules: MatchRules, sound: SoundDirector, buttons: int, you := 0, hear := true) -> void:
	Simulation.advance(state, rules, PackedInt32Array([buttons, 0]))
	if hear:
		sound.observe(state, PackedStringArray(CAST), you, -1, rules)


func test_every_made_sound_is_short_clean_and_the_same_each_time() -> void:
	check(SynthSounds.NAMES.size() >= 30, "the set is there (%d)" % SynthSounds.NAMES.size())
	var total := 0.0
	for name in SynthSounds.NAMES:
		var b := SynthSounds.samples(name)
		if not check(b.size() > 200, "%s has samples" % name):
			continue
		total += float(b.size()) / SynthSounds.RATE
		check(b.size() <= SynthSounds.RATE, "%s is at most a second (%d samples)" % [name, b.size()])
		var peak := 0.0
		for v in b:
			peak = maxf(peak, absf(v))
		check(peak <= SynthSounds.PEAK + 0.001 and peak > 0.5, "%s peaks at %.2f" % [name, peak])
		check(absf(b[0]) < 0.02 and absf(b[b.size() - 1]) < 0.02, "%s starts and ends at rest (no click)" % name)
	check(total < 15.0, "the whole set is under 15 s of sound (%.1f)" % total)
	check(SynthSounds.bytes("thud") == SynthSounds.bytes("thud"), "a sound with noise in it is the same every time")
	check(SynthSounds.bytes("thud") != SynthSounds.bytes("whoosh"), "and two sounds differ")
	check(SynthSounds.samples("no_such_sound").is_empty() and SynthSounds.stream("no_such_sound") == null, "an unknown name is no sound")
	var wav := SynthSounds.stream("ui_click")
	check(wav != null and wav.mix_rate == SynthSounds.RATE and not wav.stereo and wav.format == AudioStreamWAV.FORMAT_16_BITS, "a made sound is a 16-bit mono stream")
	check(wav.data.size() == SynthSounds.samples("ui_click").size() * 2, "with two bytes a sample")
	check(SynthSounds.stream("ui_click") == wav, "and is made once")


func test_a_hit_sounds_by_how_hard_it_was_and_distance_makes_it_quieter() -> void:
	check(SoundDirector.hit_strength(4, 6) < 0.34, "a jab is light")
	check(SoundDirector.hit_strength(10, 0) == 1.0 and SoundDirector.hit_strength(0, 30) == 1.0, "the longest hit-stop, or 24 damage, is the heaviest")
	check(SoundDirector.hit_strength(0, 0) == 0.0, "a soft hit is the lightest")
	var last := 9.0
	for k in 11:
		var pitch := SoundDirector.hit_pitch(k / 10.0)
		check(pitch < last, "the harder the hit, the lower it sounds (%d)" % k)
		last = pitch
	check(SoundDirector.hit_pitch(0.0) > 1.1 and SoundDirector.hit_pitch(1.0) < 0.85, "a jab is bright and a heavy blow low")
	check(SoundDirector.falloff(0.0) == 0.0 and SoundDirector.falloff(-5.0) < SoundDirector.falloff(2.0), "further is quieter, either side")
	check(SoundDirector.falloff(100.0) == -SoundDirector.FALLOFF_MAX, "but only so much")
	var sum := 0
	for size in SoundDirector.POOL_SIZES:
		sum += size
	check_eq(sum, SoundDirector.VOICES, "the pools add up to the voices")


func test_the_countdown_a_swing_and_a_hit_are_heard() -> void:
	var rules := MatchRules.new()
	var sound := _director()
	var state := _pair(rules, sound)
	check_eq(_count(sound, "ready"), 1, "READY as the match is first seen")
	while state.frame < SoundDirector.START_FRAME + 2:
		_step(state, rules, sound, 0)
	check_eq(_count(sound, "ready"), 1, "READY only once")
	check_eq(_count(sound, "beep"), 2, "two beats")
	check_eq(_count(sound, "go"), 1, "and FIGHT!")
	for k in 60:
		_step(state, rules, sound, Buttons.LIGHT if k % 20 == 0 else 0)
	check(_count(sound, "swish") >= 2, "each swing is heard (%d)" % _count(sound, "swish"))
	check(state.fighters[1].hit_count > 0, "the jabs landed")
	check_eq(_count(sound, "hit"), state.fighters[1].hit_count, "every hit is heard")
	sound.free()


func test_skipped_frames_still_play_the_hit_the_ko_and_the_result() -> void:
	var rules := MatchRules.new()
	var sound := _director()
	var state := _pair(rules, sound)
	# A room catching up: only every fourth frame is shown.
	for k in 140:
		_step(state, rules, sound, Buttons.LIGHT if k >= 60 and k % 20 == 0 else 0, 0, k % 4 == 3)
	check_eq(_count(sound, "ready"), 1, "READY is not said again after a skip")
	check_eq(_count(sound, "go"), 1, "FIGHT! is heard across the skip")
	check(state.fighters[1].hit_count > 0 and _count(sound, "hit") > 0, "a hit inside the skipped frames is heard (%d)" % _count(sound, "hit"))
	# A KO, the KO credit and the end of the match all inside one skip.
	sound.trace.clear()
	state.frame += 6
	state.fighters[1].falls += 1
	state.fighters[1].action = Fighter.Action.ELIMINATED
	state.fighters[0].kos += 1
	state.match_over = true
	state.winner_index = 0
	sound.observe(state, PackedStringArray(CAST), 0, -1, rules)
	check_eq(_count(sound, "ko"), 1, "the KO")
	check_eq(_count(sound, "ko_reward"), 1, "your KO's reward")
	check_eq(_count(sound, "final_ko"), 1, "the blow that ended it")
	check_eq(_count(sound, "cheer"), 1, "the winner's jingle")
	check_eq(_count(sound, "out"), 0, "no elimination cue under the result")
	# A long gap is a new match: nothing is replayed from it.
	sound.trace.clear()
	state.frame += 500
	state.fighters[0].falls += 1
	sound.observe(state, PackedStringArray(CAST), 0, -1, rules)
	check(sound.trace.is_empty(), "a long gap starts from nothing (%s)" % ", ".join(sound.trace))
	sound.free()


func test_jumps_the_air_jump_and_the_dodge_are_heard() -> void:
	var rules := MatchRules.new()
	var sound := _director()
	var state := _pair(rules, sound)
	while state.frame < SoundDirector.START_FRAME + 2:
		_step(state, rules, sound, 0)
	sound.trace.clear()
	_step(state, rules, sound, Buttons.JUMP)
	for k in 12:
		_step(state, rules, sound, 0)
	check(not state.fighters[0].grounded, "in the air")
	check_eq(_count(sound, "jump"), 1, "the jump off the ground")
	_step(state, rules, sound, Buttons.JUMP)
	for k in 4:
		_step(state, rules, sound, 0)
	check_eq(_count(sound, "jump"), 2, "the jump in the air")
	for k in 120:
		_step(state, rules, sound, 0)
	check(state.fighters[0].grounded and _count(sound, "land") >= 1, "the landing")
	check_eq(_count(sound, "jump"), 2, "falling is not a jump")
	_step(state, rules, sound, Buttons.DODGE)
	_step(state, rules, sound, 0)
	check(state.fighters[0].action == Fighter.Action.DODGE or _count(sound, "whoosh") == 1, "the dodge started")
	check_eq(_count(sound, "whoosh"), 1, "the dodge is heard")
	sound.free()


func test_knock_outs_lives_and_coming_back() -> void:
	var rules := MatchRules.new() # three lives
	var sound := _director()
	var state := _pair(rules, sound)
	var cast := PackedStringArray(CAST)
	state.frame = 200
	sound.observe(state, cast, 0, -1, rules) # a long gap: a fresh look
	sound.trace.clear()
	# You fall: your KO, with weight; not yet the last life.
	state.frame += 1
	state.fighters[0].falls = 1
	state.fighters[0].action = Fighter.Action.RESPAWNING
	sound.observe(state, cast, 0, -1, rules)
	check(_count(sound, "ko") == 1 and _count(sound, "sub_drop") == 1, "your fall")
	check_eq(_count(sound, "last_life"), 0, "two lives left")
	state.frame += 1
	state.fighters[0].action = Fighter.Action.IDLE
	sound.observe(state, cast, 0, -1, rules)
	check_eq(_count(sound, "spawn"), 1, "you are back in")
	state.frame += 1
	state.fighters[0].falls = 2
	state.fighters[0].action = Fighter.Action.RESPAWNING
	sound.observe(state, cast, 0, -1, rules)
	check_eq(_count(sound, "last_life"), 1, "your last life is called")
	# Two KOs of yours close together: the second reward is higher (a streak); watched, none.
	sound.trace.clear()
	state.frame += 1
	state.fighters[1].falls += 1
	state.fighters[0].kos += 1
	sound.observe(state, cast, 0, -1, rules)
	check(_count(sound, "ko") == 1 and _count(sound, "ko_reward") == 1, "their fall, your reward")
	check_eq(sound._streak, 0, "the first of a streak")
	state.frame += 20
	state.fighters[1].falls += 1
	state.fighters[0].kos += 1
	sound.observe(state, cast, 0, -1, rules)
	check_eq(sound._streak, 1, "a second soon after is a step up")
	# The other fighter is out for good while the match goes on (three in it).
	var three := Simulation.create_initial_state(rules, 3, 1)
	three.frame = 300
	var watcher := _director()
	var loser := _director()
	watcher.observe(three, cast, -1, -1, rules)
	loser.observe(three, cast, 0, -1, rules)
	three.frame += 1
	three.fighters[2].falls += 1
	three.fighters[2].action = Fighter.Action.ELIMINATED
	three.fighters[1].kos += 1
	watcher.observe(three, cast, -1, -1, rules)
	loser.observe(three, cast, 0, -1, rules)
	check(_count(watcher, "out") == 1 and _count(watcher, "ko") == 1, "an elimination is heard")
	check_eq(_count(watcher, "ko_reward"), 0, "nobody is you: no reward")
	check_eq(_count(loser, "ko_reward"), 0, "someone else's KO is not your reward")
	# The match ends without you: the lose sting; watching, the winner's jingle.
	three.frame += 1
	three.match_over = true
	three.winner_index = 1
	watcher.observe(three, cast, -1, -1, rules)
	loser.observe(three, cast, 0, -1, rules)
	check(_count(loser, "defeat") == 1 and _count(loser, "cheer") == 0, "the lose sting for the other side")
	check(_count(watcher, "cheer") == 1 and _count(watcher, "defeat") == 0, "the jingle for someone watching")
	sound.free()
	watcher.free()
	loser.free()


func test_low_health_beats_and_the_ring_warns() -> void:
	var rules := MatchRules.battle_royale(StageDefinition.by_id("rooftops", StageDefinition.SIZE_BIG), 1)
	var sound := _director()
	var cast := PackedStringArray(CAST)
	var state := Simulation.create_initial_state(rules, 4, 1)
	state.frame = rules.ring_hold_frames - 320
	sound.observe(state, cast, 0, -1, rules)
	sound.trace.clear()
	# The five seconds before the ring closes, shown in jumps of 7 frames (a skip never loses a beat).
	while state.frame < rules.ring_hold_frames + 20:
		state.frame += 7
		sound.observe(state, cast, 0, -1, rules)
	check_eq(_count(sound, "warning"), 5, "five beats before the ring moves")
	check_eq(_count(sound, "siren"), 1, "and a siren as it does")
	check_eq(_count(sound, "heartbeat"), 0, "no heartbeat at full health")
	# Your health low: a heartbeat, faster when nearly gone. Someone else's: nothing.
	sound.trace.clear()
	state.fighters[1].josh = rules.health - 5
	for k in 96:
		state.frame += 1
		sound.observe(state, cast, 0, -1, rules)
	check_eq(_count(sound, "heartbeat"), 0, "another fighter's low health is not your heartbeat")
	state.fighters[0].josh = rules.health * 3 / 4
	sound.observe(state, cast, 0, -1, rules) # (the rise itself is a tick, not a hit)
	sound.trace.clear()
	for k in 96:
		state.frame += 1
		sound.observe(state, cast, 0, -1, rules)
	check_eq(_count(sound, "heartbeat"), 2, "a beat every 48 frames at a quarter health")
	state.fighters[0].josh = rules.health * 9 / 10
	sound.trace.clear()
	for k in 96:
		state.frame += 1
		sound.observe(state, cast, 0, -1, rules)
	check_eq(_count(sound, "heartbeat"), 3, "every 32 frames when nearly gone")
	# Poison: a status taking hold, and Josh rising with no hit ticks (not on every frame).
	sound.trace.clear()
	state.fighters[0].dot_frames = 60
	for k in 30:
		state.frame += 1
		state.fighters[0].josh += 1 if k % 6 == 0 and state.fighters[0].josh < rules.health - 2 else 0
		sound.observe(state, cast, 0, -1, rules)
	check_eq(_count(sound, "sizzle"), 1, "the burn starts")
	check(_count(sound, "tick") >= 1 and _count(sound, "tick") <= 2, "its damage ticks now and then (%d)" % _count(sound, "tick"))
	check_eq(_count(sound, "hit"), 0, "and is not a hit")
	sound.free()


func test_the_clock_ticks_faster_at_the_end() -> void:
	var rules := MatchRules.room(StageDefinition.by_id("rooftops", StageDefinition.SIZE_BIG), 3)
	var sound := _director()
	var cast := PackedStringArray(CAST)
	var state := Simulation.create_initial_state(rules, 2, 1)
	state.frame = 1000
	sound.observe(state, cast, 0, 700, rules)
	sound.trace.clear()
	for left in range(660, 180, -1):
		state.frame += 1
		sound.observe(state, cast, 0, left, rules)
	check_eq(_count(sound, "warning"), 8, "one tick a second from ten to three")
	sound.trace.clear()
	for left in range(180, 0, -1):
		state.frame += 1
		sound.observe(state, cast, 0, left, rules)
	check_eq(_count(sound, "warning"), 6, "two a second for the last three")
	sound.free()


func test_menus_rooms_and_big_moments_are_asked_for_by_name() -> void:
	var sound := _director()
	var wants := {
		"click": "ui_click", "back": "ui_back", "toggle": "ui_toggle", "slide": "ui_tick", "error": "ui_error",
		"confirm": "ui_confirm", "tick": "ui_tick", "whoosh": "whoosh", "pop": "pop",
	}
	for kind: String in wants:
		sound.trace.clear()
		sound.ui(kind)
		check(sound.trace == PackedStringArray([wants[kind]]), "ui(%s) is %s" % [kind, wants[kind]])
		check(SynthSounds.has(wants[kind]), "%s is a made sound" % wants[kind])
	sound.trace.clear()
	for k in 10:
		sound.ui("slide")
	check_eq(sound.trace.size(), 0, "a slider dragged is not a buzz (one tick every 50 ms)")
	sound.ui("no_such_kind")
	check_eq(sound.trace.size(), 0, "an unknown kind is silence, not an error")
	sound.play("click", -6.0)
	check(sound.trace == PackedStringArray(["ui_click"]), "the old click is the new tap, not the parry sound")
	var room := {"join": "join", "leave": "leave", "chat": "pop", "start": "start"}
	for kind: String in room:
		sound.trace.clear()
		sound.room_event(kind)
		check(sound.trace == PackedStringArray([room[kind]]), "room_event(%s) is %s" % [kind, room[kind]])
	sound.room_event("chat")
	check_eq(_count(sound, "pop"), 0, "chat in a burst pops once")
	var stings := {"match_start": "ready", "final_ko": "final_ko", "victory": "victory", "defeat": "defeat", "result": "result"}
	for kind: String in stings:
		sound.trace.clear()
		sound.sting(kind)
		check(sound.trace.has(stings[kind]), "sting(%s) is %s" % [kind, stings[kind]])
		sound.trace.clear()
		sound.sting(kind)
		check(sound.trace.is_empty(), "sting(%s) asked for twice is heard once" % kind)
	# The lobby's old confirmations still work.
	sound.trace.clear()
	sound.team_joined()
	sound.copied()
	sound.lose_sting()
	sound.cheer("shahn")
	sound.foley("shahn", "step")
	check(sound.trace.size() >= 5, "the older calls still make their sounds (%s)" % ", ".join(sound.trace))
	sound.free()


func test_footsteps_never_take_a_sting_or_a_fight_voice() -> void:
	var sound := SoundDirector.new()
	Engine.get_main_loop().root.add_child(sound)
	if sound._voices.is_empty():
		sound._ready() # the test runner's tree has not started: nodes added to it are not readied
	check_eq(sound._voices.size(), SoundDirector.VOICES, "the voices are made")
	var sting_from: int = sound._pool_from[SoundDirector.Pool.STING]
	var main_from: int = sound._pool_from[SoundDirector.Pool.MAIN]
	sound._emit("ko", SoundDirector.Pool.STING, 0.0, 1.0)
	sound._emit("boom", SoundDirector.Pool.MAIN, 0.0, 1.0)
	var ko: AudioStream = sound._named["ko"]
	var boom: AudioStream = sound._named["boom"]
	check(ko != null and sound._voice_stream[sting_from] == ko, "the KO is on a sting voice")
	check(sound._voice_stream[main_from] == boom, "the boom on a fight voice")
	# A crowd's worth of low sounds: more than the low pool holds.
	for name: String in ["jump", "land", "whoosh", "tick", "thud", "pickup", "guts", "hurt", "warning", "parry"]:
		sound._emit(name, SoundDirector.Pool.LOW, -6.0, 1.0)
	check(sound._voice_stream[sting_from] == ko and sound._voice_stream[main_from] == boom, "low sounds cut only low sounds")
	for k in range(main_from, sound._voices.size()):
		check(k == main_from or k == sting_from or sound._voice_stream[k] == null, "voice %d was left alone" % k)
	# The same sound twice at once is one voice, not two.
	sound._emit("hit", SoundDirector.Pool.MAIN, 0.0, 1.0)
	sound._emit("hit", SoundDirector.Pool.MAIN, 0.0, 1.0)
	var holding := 0
	for k in range(main_from, sting_from):
		if sound._voice_stream[k] == sound._named["hit"]:
			holding += 1
	check_eq(holding, 1, "a doubled sound takes one voice")
	# In the background nothing new plays and the match is not listened to.
	sound.set_suspended(true)
	sound._emit("guts", SoundDirector.Pool.STING, 0.0, 1.0)
	check(sound._voice_stream[sting_from + 1] == null, "suspended: no new sound")
	var rules := MatchRules.new()
	var state := Simulation.create_initial_state(rules, 2, 1)
	sound.observe(state, PackedStringArray(CAST), 0, -1, rules)
	check_eq(sound._seen.size(), 0, "suspended: the match is not watched")
	sound.set_suspended(false)
	sound.observe(state, PackedStringArray(CAST), 0, -1, rules)
	check_eq(sound._seen.size(), 2, "and is again once back")
	sound.queue_free()


## An online duel shows the guessed state: a KO, a hit or the match's end can be taken back by a
## rollback and then happen. Each is heard once.
func test_what_rollback_takes_back_is_not_heard_twice() -> void:
	var rules := MatchRules.new()
	var sound := _director()
	var state := _pair(rules, sound)
	var cast := PackedStringArray(CAST)
	state.frame = 200
	sound.observe(state, cast, 0, -1, rules)
	sound.trace.clear()
	# A guessed KO, taken back four frames later, then real.
	for step: int in [1, -1, 1]:
		state.frame += 4
		state.fighters[1].falls += step
		state.fighters[0].kos += step
		sound.observe(state, cast, 0, -1, rules)
	check_eq(_count(sound, "ko"), 1, "one KO for one fall (%s)" % ", ".join(sound.trace))
	check_eq(_count(sound, "ko_reward"), 1, "one reward")
	# The next fall is heard.
	state.frame += 4
	state.fighters[1].falls += 1
	state.fighters[0].kos += 1
	sound.observe(state, cast, 0, -1, rules)
	check(_count(sound, "ko") == 2 and _count(sound, "ko_reward") == 2, "the next KO is heard")
	# A guessed hit, taken back: no second hit; the real one after it is heard.
	sound.trace.clear()
	for step: int in [1, -1, 1]:
		state.frame += 4
		state.fighters[1].hit_count += step
		state.fighters[1].josh += 8 * step
		sound.observe(state, cast, 0, -1, rules)
	check_eq(_count(sound, "hit"), 2, "the guess and the real hit, nothing for the take-back (%s)" % ", ".join(sound.trace))
	# A room's byte wraps: still a hit.
	sound.trace.clear()
	state.fighters[1].hit_count = 255
	state.frame += 4
	sound.observe(state, cast, 0, -1, rules)
	sound.trace.clear()
	state.fighters[1].hit_count = 0
	state.frame += 4
	sound.observe(state, cast, 0, -1, rules)
	check_eq(_count(sound, "hit"), 1, "a hit across the byte's wrap")
	# The match's end, guessed, taken back, then real: one result.
	sound.trace.clear()
	for over: bool in [true, false, true]:
		state.frame += 4
		state.match_over = over
		state.winner_index = 0 if over else -1
		sound.observe(state, cast, 0, -1, rules)
	check_eq(_count(sound, "cheer"), 1, "one jingle for one result (%s)" % ", ".join(sound.trace))
	sound.free()


func test_ready_is_said_again_when_the_match_is_played_again() -> void:
	var rules := MatchRules.new()
	var sound := _director()
	var state := _pair(rules, sound)
	for k in 60:
		_step(state, rules, sound, 0)
	# Play again: a new state from frame 0, with no menu or lobby in between.
	sound._ready_ms = -100000 # (the two matches of this test are milliseconds apart)
	sound.trace.clear()
	state = _pair(rules, sound)
	for k in 60:
		_step(state, rules, sound, 0)
	check_eq(_count(sound, "ready"), 1, "READY for the second match")
	check_eq(_count(sound, "beep"), 2, "its two beats")
	check_eq(_count(sound, "go"), 1, "and FIGHT!")
	sound.free()


func test_a_quieter_copy_never_turns_the_playing_sound_down() -> void:
	var sound := SoundDirector.new()
	Engine.get_main_loop().root.add_child(sound)
	if sound._voices.is_empty():
		sound._ready()
	sound._emit("hit", SoundDirector.Pool.MAIN, 0.0, 1.0)
	var k: int = sound._last_voice[sound._named["hit"]]
	var loud: float = sound._voices[k].volume_db
	sound._emit("hit", SoundDirector.Pool.MAIN, -12.0, 1.0)
	check(sound._voices[k].volume_db >= loud, "a far copy leaves it as loud (%.1f, was %.1f)" % [sound._voices[k].volume_db, loud])
	sound._emit("hit", SoundDirector.Pool.MAIN, 0.0, 1.0)
	check(sound._voices[k].volume_db > loud, "an equal copy makes it a little louder")
	for n in 8:
		sound._emit("hit", SoundDirector.Pool.MAIN, 0.0, 1.0)
	check(sound._voices[k].volume_db <= loud + 4.5 + 0.01, "but never more than 4.5 dB louder")
	sound.queue_free()


func test_without_threads_sounds_are_warmed_whenever_nobody_is_playing() -> void:
	var rules := MatchRules.new()
	var sound := _director()
	sound._synth_left.assign(["ui_click", "ui_back", "ui_tick"])
	# A lobby reached from a link: the scene is not idle, but no match is watched.
	sound._pump_unthreaded(false)
	check(sound._synth_left.size() < 3, "warmed in a lobby")
	# The countdown.
	sound._synth_left.assign(["ui_click"])
	var state := _pair(rules, sound)
	sound._pump_unthreaded(false)
	check_eq(sound._synth_left.size(), 0, "warmed in the READY countdown")
	# The fight: nothing is made unless the scene says it is idle.
	for k in 60:
		_step(state, rules, sound, 0)
	sound._synth_left.assign(["ui_click"])
	sound._pump_unthreaded(false)
	check_eq(sound._synth_left.size(), 1, "nothing is made in the fight")
	# The result.
	state.match_over = true
	state.winner_index = 0
	state.frame += 1
	sound.observe(state, PackedStringArray(CAST), 0, -1, rules)
	sound._pump_unthreaded(false)
	check_eq(sound._synth_left.size(), 0, "warmed under the result")
	sound.free()
