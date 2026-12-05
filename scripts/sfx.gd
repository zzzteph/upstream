## ============================================================================
##  SFX - every sound is synthesised at startup (no audio files).
## ============================================================================
class_name Sfx
extends Node

const RATE := 22050

var streams := {}
var players: Array[AudioStreamPlayer] = []
var muted := false
var _next := 0


func _ready() -> void:
	_build_all()
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)


func play(sound: String, pitch := 1.0, vol_db := 0.0) -> void:
	if muted or not streams.has(sound) or players.is_empty():
		return
	var p := players[_next]
	_next = (_next + 1) % players.size()
	p.stream = streams[sound]
	p.pitch_scale = pitch
	p.volume_db = vol_db
	p.play()


func set_muted(m: bool) -> void:
	muted = m
	AudioServer.set_bus_mute(0, m)


# --- synthesis ---------------------------------------------------------------

## Mix one voice into `buf`. Frequencies glide exponentially from f0 to f1;
## the volume rises over `attack` seconds and falls away as (1 - t)^curve.
## (This runs for every sample of every sound at startup, so the inner loops
## are kept bare: one loop per waveform, the glide a multiplication, and the
## falling envelope worked out every ENV_STEP samples and interpolated.)
func _tone(buf: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, wave: String,
		vol: float, attack := 0.004, curve := 2.0) -> void:
	var s0 := int(start * RATE)
	var n := mini(int(dur * RATE), buf.size() - s0)
	if n <= 0:
		return
	var env := _envelope(n, attack, curve, vol * HEADROOM)
	var step := f0 / RATE                                       # Cycles per sample...
	var glide := pow(f1 / f0, 1.0 / n) if f0 > 0.0 and f1 > 0.0 else 1.0  # ...times this each sample.
	var phase := 0.0
	match wave:
		"sine":
			for i in n:
				phase += step
				step *= glide
				buf[s0 + i] += sin(phase * TAU) * env[i]
		"tri":
			for i in n:
				phase += step
				step *= glide
				if phase >= 1.0:
					phase -= 1.0
				buf[s0 + i] += (1.0 - 4.0 * absf(phase - 0.5)) * env[i]
		"square":
			for i in n:
				phase += step
				step *= glide
				if phase >= 1.0:
					phase -= 1.0
				buf[s0 + i] += env[i] if phase < 0.5 else -env[i]
		"saw":
			for i in n:
				phase += step
				step *= glide
				if phase >= 1.0:
					phase -= 1.0
				buf[s0 + i] += (2.0 * phase - 1.0) * env[i]
		"noise":
			var lp := 0.0
			var k := clampf(f0 / RATE * 6.0, 0.02, 1.0)
			for i in n:
				lp += (randf() * 2.0 - 1.0 - lp) * k
				buf[s0 + i] += lp * 1.8 * env[i]


const ENV_STEP := 32
## Headroom: 1.0 in the mix plays at 32000 of 32767.
const HEADROOM := 32000.0 / 32767.0


## The envelope of an n-sample voice, volume included: a linear rise over
## `attack` seconds times (1 - t)^curve.
func _envelope(n: int, attack: float, curve: float, vol: float) -> PackedFloat32Array:
	var env := PackedFloat32Array()
	env.resize(n)
	var rise := 1.0 / maxf(1.0, attack * RATE)
	var i := 0
	var a := vol
	while i < n:
		var j := mini(i + ENV_STEP, n)
		var b := vol * pow(1.0 - float(j) / n, curve)
		var d := (b - a) / (j - i)
		var v := a
		for m in range(i, j):
			env[m] = v * minf(1.0, m * rise)
			v += d
		a = b
		i = j
	return env


func _buffer(dur: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(dur * RATE))
	b.fill(0.0)
	return b


## The mix as a sound: wrapped in a 32-bit float WAV header, so the engine
## converts it to 16 bits (and clamps it) natively instead of a script loop.
func _to_stream(buf: PackedFloat32Array) -> AudioStreamWAV:
	var pcm := buf.to_byte_array()
	var h := PackedByteArray()
	h.resize(44)
	h.encode_u32(0, 0x46464952)   # "RIFF"
	h.encode_u32(4, 36 + pcm.size())
	h.encode_u32(8, 0x45564157)   # "WAVE"
	h.encode_u32(12, 0x20746d66)  # "fmt "
	h.encode_u32(16, 16)
	h.encode_u16(20, 3)           # IEEE float
	h.encode_u16(22, 1)           # mono
	h.encode_u32(24, RATE)
	h.encode_u32(28, RATE * 4)
	h.encode_u16(32, 4)
	h.encode_u16(34, 32)
	h.encode_u32(36, 0x61746164)  # "data"
	h.encode_u32(40, pcm.size())
	return AudioStreamWAV.load_from_buffer(h + pcm)


func _build_all() -> void:
	var b: PackedFloat32Array

	b = _buffer(0.11)
	_tone(b, 0.0, 0.10, 420.0, 900.0, "tri", 0.55, 0.002, 2.5)
	_tone(b, 0.0, 0.025, 3000.0, 3000.0, "noise", 0.18, 0.001, 1.0)
	streams["place"] = _to_stream(b)

	b = _buffer(0.2)
	_tone(b, 0.0, 0.18, 320.0, 130.0, "square", 0.2, 0.002, 1.5)
	_tone(b, 0.0, 0.09, 1800.0, 1800.0, "noise", 0.25, 0.001, 1.0)
	streams["replace"] = _to_stream(b)

	b = _buffer(0.18)
	_tone(b, 0.0, 0.07, 170.0, 160.0, "square", 0.22, 0.002, 0.8)
	_tone(b, 0.09, 0.08, 135.0, 125.0, "square", 0.22, 0.002, 0.8)
	streams["deny"] = _to_stream(b)

	b = _buffer(0.05)
	_tone(b, 0.0, 0.045, 1500.0, 1050.0, "sine", 0.28, 0.001, 3.0)
	streams["tick"] = _to_stream(b)

	b = _buffer(0.42)
	_tone(b, 0.0, 0.4, 300.0, 1500.0, "sine", 0.4, 0.01, 1.0)
	_tone(b, 0.05, 0.35, 600.0, 2400.0, "tri", 0.15, 0.01, 1.5)
	streams["powerup"] = _to_stream(b)

	b = _buffer(1.0)
	_tone(b, 0.0, 0.95, 330.0, 55.0, "saw", 0.22, 0.004, 1.1)
	_tone(b, 0.0, 0.95, 220.0, 40.0, "square", 0.1, 0.004, 1.3)
	_tone(b, 0.0, 0.35, 700.0, 700.0, "noise", 0.35, 0.001, 1.5)
	streams["gameover"] = _to_stream(b)

	b = _buffer(0.14)
	_tone(b, 0.0, 0.13, 880.0, 880.0, "sine", 0.4, 0.003, 1.5)
	streams["beep"] = _to_stream(b)

	b = _buffer(0.4)
	_tone(b, 0.0, 0.38, 1320.0, 1320.0, "sine", 0.35, 0.003, 1.3)
	_tone(b, 0.0, 0.38, 660.0, 660.0, "tri", 0.25, 0.003, 1.3)
	streams["go"] = _to_stream(b)

	b = _buffer(0.8)
	var notes: Array = [392.0, 523.0, 659.0, 784.0]
	for i in notes.size():
		_tone(b, i * 0.1, 0.4 if i == 3 else 0.16, notes[i], notes[i], "tri", 0.34, 0.004, 1.3)
		_tone(b, i * 0.1, 0.4 if i == 3 else 0.16, notes[i] * 1.5, notes[i] * 1.5, "sine", 0.1, 0.004, 1.5)
	streams["zone"] = _to_stream(b)

	b = _buffer(0.35)
	_tone(b, 0.0, 0.33, 180.0, 900.0, "saw", 0.13, 0.01, 0.8)
	_tone(b, 0.0, 0.33, 2500.0, 2500.0, "noise", 0.15, 0.05, 1.0)
	streams["ff"] = _to_stream(b)

	b = _buffer(0.04)
	_tone(b, 0.0, 0.035, 1000.0, 900.0, "sine", 0.25, 0.001, 2.0)
	streams["click"] = _to_stream(b)

	# Unlock: a mechanical clack as the plate flips over.
	b = _buffer(0.16)
	_tone(b, 0.0, 0.03, 2400.0, 2400.0, "noise", 0.45, 0.001, 2.0)
	_tone(b, 0.0, 0.08, 520.0, 260.0, "square", 0.12, 0.001, 2.0)
	_tone(b, 0.07, 0.05, 1800.0, 1800.0, "noise", 0.3, 0.001, 2.0)
	streams["flip"] = _to_stream(b)

	b = _buffer(0.1)
	_tone(b, 0.0, 0.09, 500.0, 950.0, "tri", 0.35, 0.002, 1.5)
	streams["pick"] = _to_stream(b)

	# Flow-freeze: a crackle and a cold, glassy chime.
	b = _buffer(1.1)
	_tone(b, 0.0, 0.35, 5000.0, 5000.0, "noise", 0.35, 0.001, 2.5)
	notes = [2093.0, 2637.0, 3136.0, 4186.0]
	for i in notes.size():
		_tone(b, 0.05 + i * 0.07, 0.9, notes[i], notes[i] * 0.995, "sine", 0.16, 0.002, 2.2)
	streams["freeze"] = _to_stream(b)

	# Thaw: soft drips.
	b = _buffer(0.6)
	for i in 4:
		_tone(b, i * 0.13, 0.09, 1300.0 - i * 120.0, 700.0 - i * 60.0, "sine", 0.25, 0.002, 2.0)
	streams["thaw"] = _to_stream(b)

	# Reveal: a rising shimmer.
	b = _buffer(0.7)
	_tone(b, 0.0, 0.6, 300.0, 1800.0, "tri", 0.22, 0.02, 1.2)
	_tone(b, 0.1, 0.55, 600.0, 3600.0, "sine", 0.12, 0.02, 1.5)
	streams["reveal"] = _to_stream(b)

