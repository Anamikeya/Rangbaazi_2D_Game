class_name SynthSounds
extends RefCounted
## Small sounds made from sums of tones and noise when the game starts, so a cue that the art
## packs have no recording for needs no new file (SoundDirector plays them by name, like the wavs
## in client/audio/sfx). Every one is original: a recipe of sweeps, bursts and short note runs.
##
## bytes(name) is a pure function (its noise is seeded by the name), safe to call from a worker
## thread; stream(name) wraps it for the main thread and keeps the result. Each recipe is a plain
## loop over the samples (no Callable per sample): the whole set is about 8 s of sound.

const RATE := 22050
const PEAK := 0.8 # every sound is scaled to this peak; SoundDirector sets the levels

enum { SINE, SOFT_SQUARE, SAW, TRIANGLE, SQUARE }

## Every sound there is, the ones a match's first second needs first.
const NAMES: Array[String] = [
	"ui_click", "ui_back", "ui_tick", "ui_toggle", "ui_error", "ui_confirm", "pop", "whoosh",
	"ready", "beep", "go", "thud", "sub_drop", "tick", "ting", "zap", "slice", "launch",
	"spawn", "empty", "ko_reward", "out", "last_life", "heartbeat", "siren", "freeze", "sizzle",
	"drop_whistle", "crate_pop", "join", "leave", "start", "final_ko", "victory", "defeat", "result",
	"last_few", "final_duel", "clang", "boing", "roar", "suck", "crack",
]

static var _streams: Dictionary = {} # name -> AudioStreamWAV (main thread only)


static func has(name: String) -> bool:
	return NAMES.has(name)


## The sound as a stream, made on the spot the first time (a few ms).
static func stream(name: String) -> AudioStreamWAV:
	if not _streams.has(name):
		_streams[name] = to_wav(bytes(name)) if has(name) else null
	return _streams[name]


static func is_ready(name: String) -> bool:
	return _streams.has(name)


## Hands over bytes made elsewhere (SoundDirector's worker thread).
static func adopt(name: String, data: PackedByteArray) -> void:
	if not _streams.has(name) and not data.is_empty():
		_streams[name] = to_wav(data)


static func to_wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav


## The sound as 16-bit mono samples at RATE.
static func bytes(name: String) -> PackedByteArray:
	var b := samples(name)
	var out := PackedByteArray()
	out.resize(b.size() * 2)
	for i in b.size():
		out.encode_s16(i * 2, int(b[i] * 32767.0))
	return out


## The sound as floats in -PEAK..PEAK (empty for a name there is no recipe for).
static func samples(name: String) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	var b := PackedFloat32Array()
	match name:
		"ui_click":
			b = _buffer(0.04)
			_tone(b, 0.0, 0.04, 1400.0, 900.0, 1.0, 90.0)
		"ui_back":
			b = _buffer(0.055)
			_tone(b, 0.0, 0.055, 700.0, 450.0, 1.0, 70.0)
		"ui_tick":
			b = _buffer(0.02)
			_noise(b, rng, 0.0, 0.002, 0.5, 0.0)
			_tone(b, 0.0, 0.02, 2000.0, 2000.0, 0.8, 200.0)
		"ui_toggle":
			b = _buffer(0.075)
			_tone(b, 0.0, 0.03, 900.0, 900.0, 0.9, 80.0)
			_tone(b, 0.035, 0.04, 1350.0, 1350.0, 1.0, 70.0)
		"ui_error":
			b = _buffer(0.18)
			_tone(b, 0.0, 0.08, 220.0, 220.0, 1.0, 14.0, SOFT_SQUARE)
			_tone(b, 0.09, 0.09, 165.0, 165.0, 1.0, 14.0, SOFT_SQUARE)
		"ui_confirm":
			b = _buffer(0.24)
			_tone(b, 0.0, 0.06, 659.0, 659.0, 0.8, 18.0)
			_tone(b, 0.055, 0.06, 988.0, 988.0, 0.8, 18.0)
			_tone(b, 0.11, 0.13, 1319.0, 1319.0, 1.0, 16.0)
		"pop":
			b = _buffer(0.05)
			_tone(b, 0.0, 0.05, 600.0, 1200.0, 1.0, 0.0, SINE, 0.02)
			_swell(b, 0.0, 0.05)
		"whoosh":
			b = _buffer(0.18)
			_wind(b, rng, 0.05, 0.6, 0.1)
		"launch":
			b = _buffer(0.3)
			_wind(b, rng, 0.35, 0.12, 0.03)
			_tone(b, 0.0, 0.3, 420.0, 180.0, 0.25, 9.0)
		"ready":
			b = _buffer(0.26)
			_tone(b, 0.0, 0.11, 392.0, 392.0, 0.7, 8.0)
			_tone(b, 0.0, 0.11, 392.0, 392.0, 0.3, 8.0, TRIANGLE)
			_tone(b, 0.11, 0.15, 523.0, 523.0, 0.7, 8.0)
			_tone(b, 0.11, 0.15, 523.0, 523.0, 0.3, 8.0, TRIANGLE)
		"beep":
			b = _buffer(0.08)
			_tone(b, 0.0, 0.08, 660.0, 660.0, 1.0, 25.0)
		"go":
			b = _buffer(0.5)
			for hz: float in [523.0, 659.0, 784.0, 1047.0]:
				_tone(b, 0.0, 0.5, hz, hz, 0.25, 5.0, SAW, 0.005)
			_noise(b, rng, 0.0, 0.2, 0.5, 30.0)
			_tone(b, 0.0, 0.3, 90.0, 40.0, 0.6, 9.0)
		"thud":
			b = _buffer(0.14)
			_tone(b, 0.0, 0.14, 140.0, 50.0, 1.0, 28.0)
			_noise(b, rng, 0.0, 0.02, 0.4, 90.0)
		"sub_drop":
			b = _buffer(0.32)
			_tone(b, 0.0, 0.32, 90.0, 35.0, 1.0, 9.0)
			_drive(b, 2.5)
		"tick":
			b = _buffer(0.03)
			_tone(b, 0.0, 0.03, 880.0, 880.0, 1.0, 120.0, SQUARE)
		"ting":
			b = _buffer(0.25)
			_tone(b, 0.0, 0.25, 1976.0, 1976.0, 0.6, 14.0)
			_tone(b, 0.0, 0.25, 2960.0, 2960.0, 0.4, 14.0)
		"zap":
			b = _buffer(0.09)
			_tone(b, 0.0, 0.09, 1800.0, 300.0, 0.7, 30.0, SOFT_SQUARE)
			_noise(b, rng, 0.0, 0.03, 0.5, 70.0, true)
		"slice":
			b = _buffer(0.09)
			_noise(b, rng, 0.0, 0.09, 1.0, 45.0, true)
			_ring(b, 3000.0, 6000.0)
		"spawn":
			b = _buffer(0.43)
			var at := 0.0
			for hz: float in [523.0, 659.0, 784.0, 1047.0]:
				_tone(b, at, 0.045, hz, hz, 0.8, 20.0)
				at += 0.045
			_tone(b, 0.18, 0.25, 1047.0, 1047.0, 0.4, 12.0)
		"empty":
			b = _buffer(0.075)
			_tone(b, 0.0, 0.012, 1200.0, 1200.0, 1.0, 200.0, SQUARE)
			_tone(b, 0.062, 0.012, 1200.0, 1200.0, 1.0, 200.0, SQUARE)
		"ko_reward":
			b = _buffer(0.3)
			_tone(b, 0.0, 0.06, 784.0, 784.0, 0.8, 6.0, SOFT_SQUARE)
			_tone(b, 0.06, 0.06, 1175.0, 1175.0, 0.8, 6.0, SOFT_SQUARE)
			_tone(b, 0.12, 0.18, 1568.0, 1568.0, 0.9, 10.0, SOFT_SQUARE)
		"out":
			b = _buffer(0.45)
			_tone(b, 0.0, 0.45, 440.0, 110.0, 1.0, 0.0, SAW)
			_tremolo(b, 6.0, 0.2)
			_fade_out(b, 0.0, 0.45)
		"last_life":
			b = _buffer(0.24)
			_tone(b, 0.0, 0.09, 1040.0, 1040.0, 1.0, 22.0, SOFT_SQUARE)
			_tone(b, 0.13, 0.11, 1040.0, 1040.0, 1.0, 20.0, SOFT_SQUARE)
		"heartbeat":
			b = _buffer(0.22)
			_tone(b, 0.0, 0.07, 60.0, 60.0, 1.0, 40.0)
			_tone(b, 0.13, 0.07, 60.0, 60.0, 0.7, 40.0)
			_tone(b, 0.0, 0.07, 120.0, 120.0, 0.35, 50.0)
			_tone(b, 0.13, 0.07, 120.0, 120.0, 0.25, 50.0)
		"siren":
			b = _buffer(0.6)
			for k in 4:
				var hz := 660.0 if k % 2 == 0 else 880.0
				_tone(b, k * 0.15, 0.15, hz, hz, 1.0, 0.0, SINE, 0.01)
			_fade_out(b, 0.5, 0.1)
		"freeze":
			b = _buffer(0.43)
			var at := 0.0
			for hz: float in [2093.0, 2637.0, 3136.0, 3951.0]:
				_tone(b, at, 0.35, hz, hz, 0.4, 18.0)
				at += 0.025
			_noise(b, rng, 0.0, 0.06, 0.2, 80.0, true)
		"sizzle":
			b = _buffer(0.3)
			_noise(b, rng, 0.0, 0.3, 1.0, 8.0, true)
			_gate(b, 40.0)
		"drop_whistle":
			b = _buffer(0.5)
			_tone(b, 0.0, 0.5, 1400.0, 500.0, 1.0, 0.0, SINE, 0.05)
			_tremolo(b, 12.0, 0.15)
			_fade_out(b, 0.4, 0.1)
		"crate_pop":
			b = _buffer(0.3)
			_noise(b, rng, 0.0, 0.06, 0.9, 60.0)
			var at := 0.03
			for hz: float in [659.0, 880.0, 1175.0]:
				_tone(b, at, 0.05, hz, hz, 0.5, 20.0)
				at += 0.045
			_tone(b, 0.165, 0.13, 1175.0, 1175.0, 0.3, 14.0)
		"join":
			b = _buffer(0.16)
			_tone(b, 0.0, 0.07, 659.0, 659.0, 1.0, 18.0)
			_tone(b, 0.07, 0.09, 988.0, 988.0, 1.0, 18.0)
		"leave":
			b = _buffer(0.16)
			_tone(b, 0.0, 0.07, 988.0, 988.0, 1.0, 18.0)
			_tone(b, 0.07, 0.09, 659.0, 659.0, 1.0, 18.0)
		"start":
			b = _buffer(0.42)
			_wind(b, rng, 0.03, 0.5, 0.5)
			_scale(b, 0.35)
			_tone(b, 0.0, 0.3, 262.0, 784.0, 0.6, 0.0, TRIANGLE, 0.2)
			_tone(b, 0.3, 0.12, 1047.0, 1047.0, 0.9, 14.0)
		"final_ko":
			b = _buffer(0.7)
			_tone(b, 0.0, 0.7, 110.0, 30.0, 1.0, 5.0)
			_drive(b, 3.0)
			_noise(b, rng, 0.0, 0.25, 0.5, 14.0)
			_tone(b, 0.0, 0.5, 1568.0, 1568.0, 0.2, 7.0)
			_tone(b, 0.0, 0.5, 2349.0, 2349.0, 0.12, 7.0)
		"victory":
			b = _buffer(0.95)
			var at := 0.0
			for hz: float in [523.0, 659.0, 784.0]:
				_tone(b, at, 0.1, hz, hz, 0.6, 9.0, SOFT_SQUARE)
				at += 0.09
			for hz: float in [523.0, 784.0, 1047.0, 1319.0]:
				_tone(b, 0.27, 0.68, hz, hz, 0.3, 3.5, SOFT_SQUARE, 0.005)
			_noise(b, rng, 0.27, 0.2, 0.25, 18.0, true)
		"defeat":
			b = _buffer(0.85)
			_tone(b, 0.0, 0.2, 392.0, 392.0, 0.7, 5.0, TRIANGLE)
			_tone(b, 0.2, 0.2, 311.0, 311.0, 0.7, 5.0, TRIANGLE)
			_tone(b, 0.4, 0.45, 262.0, 233.0, 0.8, 4.0, TRIANGLE)
			_tone(b, 0.4, 0.45, 131.0, 116.5, 0.5, 4.0)
			_tremolo(b, 5.0, 0.15)
		"result":
			b = _buffer(0.45)
			_tone(b, 0.0, 0.2, 784.0, 784.0, 0.7, 10.0)
			_tone(b, 0.12, 0.33, 1175.0, 1175.0, 0.8, 8.0)
			_tone(b, 0.12, 0.33, 2350.0, 2350.0, 0.15, 12.0)
		"last_few": # two taps and a rising call: "5 LEFT", "FINAL 3"
			b = _buffer(0.62)
			_tone(b, 0.0, 0.09, 110.0, 70.0, 0.9, 22.0)
			_tone(b, 0.12, 0.09, 110.0, 70.0, 0.9, 22.0)
			_tone(b, 0.24, 0.38, 440.0, 440.0, 0.5, 6.0, SOFT_SQUARE, 0.006)
			_tone(b, 0.24, 0.38, 659.0, 659.0, 0.45, 6.0, SOFT_SQUARE, 0.006)
		"final_duel": # a low gong under two clashing calls
			b = _buffer(0.95)
			_tone(b, 0.0, 0.95, 98.0, 92.0, 1.0, 3.5)
			_tone(b, 0.0, 0.95, 233.0, 231.0, 0.35, 4.5)
			_noise(b, rng, 0.0, 0.12, 0.35, 34.0, true)
			_tone(b, 0.16, 0.16, 587.0, 587.0, 0.5, 9.0, SOFT_SQUARE, 0.004)
			_tone(b, 0.34, 0.6, 880.0, 880.0, 0.5, 5.0, SOFT_SQUARE, 0.004)
		"clang": # a tin bucket rung like a bell: clashing partials and a rattle
			b = _buffer(0.42)
			for hz: float in [523.0, 1287.0, 2093.0, 3311.0]:
				_tone(b, 0.0, 0.42, hz, hz * 0.985, 0.3, 9.0 + hz / 600.0, TRIANGLE, 0.001)
			_noise(b, rng, 0.0, 0.03, 0.8, 90.0, true)
			_tremolo(b, 23.0, 0.25)
		"boing": # an accordion spring: a wobbling sweep up
			b = _buffer(0.36)
			_tone(b, 0.0, 0.36, 150.0, 620.0, 1.0, 5.0, SINE, 0.004)
			_tremolo(b, 16.0, 0.45)
		"roar": # a crowd going up: many voices of noise swelling, with a rising horn
			b = _buffer(0.85)
			_wind(b, rng, 0.08, 0.35, 0.12)
			_tone(b, 0.1, 0.6, 330.0, 392.0, 0.25, 2.5, SOFT_SQUARE, 0.08)
			_tone(b, 0.1, 0.6, 494.0, 587.0, 0.18, 2.5, SOFT_SQUARE, 0.08)
			_tremolo(b, 7.0, 0.2)
		"crack": # wood splitting (the Plank): a sharp snap, a hollow knock and a few splinter ticks
			b = _buffer(0.3)
			_noise(b, rng, 0.0, 0.05, 1.0, 70.0, true)
			_tone(b, 0.0, 0.16, 240.0, 150.0, 0.8, 18.0, TRIANGLE, 0.001)
			_tone(b, 0.0, 0.12, 620.0, 410.0, 0.35, 26.0, SOFT_SQUARE, 0.001)
			for k in 4:
				_noise(b, rng, 0.05 + 0.045 * k, 0.015, 0.5 - 0.1 * k, 120.0, true)
		"suck": # a black hole drawing in: a rising whoosh
			b = _buffer(0.9)
			_wind(b, rng, 0.02, 0.1, 0.45)
			_tone(b, 0.0, 0.9, 60.0, 240.0, 0.5, 0.0, SINE, 0.3)
			_fade_out(b, 0.82, 0.08)
		_:
			return b
	_finish(b)
	return b


static func _buffer(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


## Adds a tone sweeping f0 -> f1 (exponentially) from `at` for `dur` seconds, fading as
## exp(-decay * t) after a short linear attack.
static func _tone(b: PackedFloat32Array, at: float, dur: float, f0: float, f1: float, amp: float, decay: float, shape := SINE, attack := 0.002) -> void:
	var from := int(at * RATE)
	var n := mini(int(dur * RATE), b.size() - from)
	if n <= 0:
		return
	var step := TAU * f0 / RATE
	var bend := pow(f1 / f0, 1.0 / n)
	var fall := exp(-decay / RATE)
	var rise := maxi(1, int(attack * RATE))
	var tail := mini(n, int(0.003 * RATE)) # no click where the note stops
	var phase := 0.0
	var env := amp
	for i in n:
		var v := 0.0
		match shape:
			SINE:
				v = sin(phase)
			SOFT_SQUARE:
				v = sin(phase) + 0.3 * sin(phase * 3.0)
			SAW:
				v = fposmod(phase / TAU, 1.0) * 2.0 - 1.0
			TRIANGLE:
				v = absf(fposmod(phase / TAU, 1.0) * 4.0 - 2.0) - 1.0
			SQUARE:
				v = 1.0 if fposmod(phase, TAU) < PI else -1.0
		var e := env
		if i < rise:
			e *= float(i) / rise
		if i >= n - tail:
			e *= float(n - i) / tail
		b[from + i] += v * e
		phase += step
		step *= bend
		env *= fall


## Adds white noise (or, high_pass, its difference: a hiss) fading as exp(-decay * t).
static func _noise(b: PackedFloat32Array, rng: RandomNumberGenerator, at: float, dur: float, amp: float, decay: float, high_pass := false) -> void:
	var from := int(at * RATE)
	var n := mini(int(dur * RATE), b.size() - from)
	var fall := exp(-decay / RATE)
	var env := amp
	var last := 0.0
	for i in n:
		var x := rng.randf() * 2.0 - 1.0
		b[from + i] += ((x - last) * 0.5 if high_pass else x) * env
		last = x
		env *= fall


## Fills the buffer with wind: noise through a low-pass whose cutoff goes c0 -> c1 -> c2, swelling
## and dying away (sin squared).
static func _wind(b: PackedFloat32Array, rng: RandomNumberGenerator, c0: float, c1: float, c2: float) -> void:
	var n := b.size()
	var y := 0.0
	for i in n:
		var t := float(i) / n
		var c := lerpf(c0, c1, t * 2.0) if t < 0.5 else lerpf(c1, c2, t * 2.0 - 1.0)
		y += c * ((rng.randf() * 2.0 - 1.0) - y)
		var e := sin(PI * t)
		b[i] += y * e * e


static func _swell(b: PackedFloat32Array, at: float, dur: float) -> void:
	var from := int(at * RATE)
	var n := mini(int(dur * RATE), b.size() - from)
	for i in n:
		b[from + i] *= sin(PI * float(i) / n)


## Multiplies by a sine sweeping f0 -> f1: a metallic edge.
static func _ring(b: PackedFloat32Array, f0: float, f1: float) -> void:
	var n := b.size()
	var phase := 0.0
	for i in n:
		b[i] *= 0.6 + 0.4 * sin(phase)
		phase += TAU * lerpf(f0, f1, float(i) / n) / RATE


static func _tremolo(b: PackedFloat32Array, hz: float, depth: float) -> void:
	for i in b.size():
		b[i] *= 1.0 - depth * (0.5 + 0.5 * sin(TAU * hz * i / RATE))


static func _gate(b: PackedFloat32Array, hz: float) -> void:
	for i in b.size():
		if fposmod(hz * i / RATE, 1.0) >= 0.5:
			b[i] *= 0.25


static func _fade_out(b: PackedFloat32Array, at: float, dur: float) -> void:
	var from := int(at * RATE)
	var n := mini(int(dur * RATE), b.size() - from)
	for i in n:
		b[from + i] *= 1.0 - float(i) / n
	for i in range(from + maxi(n, 0), b.size()):
		b[i] = 0.0


static func _drive(b: PackedFloat32Array, gain: float) -> void:
	for i in b.size():
		b[i] = tanh(b[i] * gain)


static func _scale(b: PackedFloat32Array, by: float) -> void:
	for i in b.size():
		b[i] *= by


## A 3 ms fade at both ends (no click), then scaled so the loudest sample is PEAK.
static func _finish(b: PackedFloat32Array) -> void:
	var n := b.size()
	var edge := mini(int(0.003 * RATE), n / 2)
	for i in edge:
		var k := float(i) / edge
		b[i] *= k
		b[n - 1 - i] *= k
	var peak := 0.0
	for v in b:
		peak = maxf(peak, absf(v))
	if peak > 0.0001:
		_scale(b, PEAK / peak)
