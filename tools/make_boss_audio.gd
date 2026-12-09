extends SceneTree
## Synthesises the boss sound effects and boss music as chiptune WAVs into
## assets/audio. Run from the project folder:
##   Godot_console.exe --headless --path . -s tools/make_boss_audio.gd
## Then run --import once, so Godot picks them up (the music loops through its
## .import settings: loop_mode 2, loop_end -1).

const RATE := 22050

var _noise_state := 0x1234


func _init() -> void:
	_save(_slime_squelch(), "sfx/slime_squelch")
	_save(_slime_split(), "sfx/slime_split")
	_save(_slime_bounce(), "sfx/slime_bounce")
	_save(_summon_cast(), "sfx/summon_cast")
	_save(_minion_pop(), "sfx/minion_pop")
	_save(_ward_up(), "sfx/ward_up")
	_save(_ward_break(), "sfx/ward_break")
	_save(_vanish(), "sfx/vanish")
	_save(_appear(), "sfx/appear")
	_save(_slime_music(), "boss_slime_loop")
	_save(_summoner_music(), "boss_summoner_loop")
	quit()


# ---------------------------------------------------------------- output ----

func _save(buf: PackedFloat32Array, name: String) -> void:
	# keep a little headroom, then 16-bit little endian
	var peak := 0.0001
	for s in buf:
		peak = maxf(peak, absf(s))
	var gain := minf(0.9 / peak, 1.0)
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i] * gain, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	var path := "res://assets/audio/%s.wav" % name
	var err := wav.save_to_wav(ProjectSettings.globalize_path(path))
	print("%s %.2fs %s" % [path, buf.size() / float(RATE), "ok" if err == OK else "FAILED"])


# ------------------------------------------------------------ oscillators ----

func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


func _square(phase: float, duty := 0.5) -> float:
	return 1.0 if fposmod(phase, 1.0) < duty else -1.0


func _tri(phase: float) -> float:
	return 2.0 * absf(2.0 * fposmod(phase, 1.0) - 1.0) - 1.0


# 15-bit LFSR noise like the old consoles
func _noise() -> float:
	var bit := (_noise_state ^ (_noise_state >> 1)) & 1
	_noise_state = (_noise_state >> 1) | (bit << 14)
	return 1.0 if _noise_state & 1 else -1.0


func _hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


## adds a note: wave "sq" (duty), "tri" or "noise", pitch slides from f0 to f1,
## simple attack/decay envelope, optional vibrato
func _note(buf: PackedFloat32Array, start: float, length: float, f0: float, f1: float,
		vol: float, wave := "sq", duty := 0.5, attack := 0.004, release := 0.05,
		vib_hz := 0.0, vib_depth := 0.0) -> void:
	var a := int(start * RATE)
	var n := int(length * RATE)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var j := a + i
		if j >= buf.size():
			break
		var t := float(i) / RATE
		var k := t / length
		var f := lerpf(f0, f1, k)
		if vib_hz > 0.0:
			f *= 1.0 + vib_depth * sin(TAU * vib_hz * t)
		phase += f / RATE
		var env := 1.0
		if t < attack:
			env = t / attack
		elif t > length - release:
			env = maxf((length - t) / release, 0.0)
		var s: float
		match wave:
			"tri": s = _tri(phase)
			"noise":
				# noise re-rolls at the note's "pitch", smoothed a bit
				if fposmod(phase, 1.0) < f / RATE:
					lp = _noise()
				s = lp
			_: s = _square(phase, duty)
		buf[j] += s * vol * env


# a quick drum: kick (pitch drop), snare (noise), hat (short high noise)
func _drum(buf: PackedFloat32Array, start: float, kind: String, vol := 1.0) -> void:
	match kind:
		"kick": _note(buf, start, 0.14, 140.0, 40.0, 0.55 * vol, "tri", 0.5, 0.002, 0.08)
		"snare": _note(buf, start, 0.12, 3000.0, 1800.0, 0.22 * vol, "noise", 0.5, 0.002, 0.09)
		"hat": _note(buf, start, 0.035, 9000.0, 9000.0, 0.09 * vol, "noise", 0.5, 0.001, 0.025)


# ------------------------------------------------------------------- sfx ----

# wet blop that sags in pitch, wobbling
func _slime_squelch() -> PackedFloat32Array:
	var b := _buf(0.26)
	_note(b, 0.0, 0.24, 420.0, 110.0, 0.5, "sq", 0.25, 0.003, 0.1, 28.0, 0.12)
	_note(b, 0.0, 0.08, 1400.0, 600.0, 0.12, "noise", 0.5, 0.001, 0.05)
	return b


# two squelches tearing apart, and a splat
func _slime_split() -> PackedFloat32Array:
	var b := _buf(0.5)
	_note(b, 0.0, 0.22, 300.0, 600.0, 0.4, "sq", 0.25, 0.003, 0.08, 24.0, 0.1)
	_note(b, 0.12, 0.3, 520.0, 90.0, 0.45, "sq", 0.125, 0.003, 0.15, 30.0, 0.15)
	_note(b, 0.1, 0.25, 2200.0, 500.0, 0.2, "noise", 0.5, 0.001, 0.2)
	return b


# short rubbery boing for a ball off a slime piece
func _slime_bounce() -> PackedFloat32Array:
	var b := _buf(0.12)
	_note(b, 0.0, 0.11, 260.0, 520.0, 0.45, "tri", 0.5, 0.002, 0.05, 40.0, 0.06)
	return b


# shimmering rising arpeggio, D minor, with a breathy noise bed
func _summon_cast() -> PackedFloat32Array:
	var b := _buf(1.1)
	var notes := [62, 65, 69, 74, 77, 81]
	for i in notes.size():
		_note(b, i * 0.12, 0.35, _hz(notes[i]), _hz(notes[i]), 0.22, "sq", 0.25, 0.005, 0.25, 7.0, 0.01)
	_note(b, 0.0, 1.0, 6000.0, 9000.0, 0.05, "noise", 0.5, 0.4, 0.4)
	return b


# a minion pops out of the ground
func _minion_pop() -> PackedFloat32Array:
	var b := _buf(0.16)
	_note(b, 0.0, 0.12, 200.0, 900.0, 0.4, "sq", 0.5, 0.002, 0.06)
	_note(b, 0.0, 0.05, 4000.0, 2000.0, 0.15, "noise", 0.5, 0.001, 0.04)
	return b


# low creaking swell as the roots knot together
func _ward_up() -> PackedFloat32Array:
	var b := _buf(0.7)
	_note(b, 0.0, 0.65, 73.0, 82.0, 0.35, "sq", 0.25, 0.25, 0.3, 5.0, 0.03)
	_note(b, 0.0, 0.65, 110.0, 123.0, 0.2, "tri", 0.5, 0.2, 0.3)
	_note(b, 0.05, 0.5, 300.0, 200.0, 0.06, "noise", 0.5, 0.1, 0.3)
	return b


# the ward splinters: crunchy noise falling away, plus a bright crack
func _ward_break() -> PackedFloat32Array:
	var b := _buf(0.6)
	_note(b, 0.0, 0.55, 5000.0, 300.0, 0.35, "noise", 0.5, 0.001, 0.4)
	_note(b, 0.0, 0.1, 900.0, 300.0, 0.3, "sq", 0.5, 0.001, 0.08)
	_note(b, 0.05, 0.25, 600.0, 150.0, 0.2, "sq", 0.125, 0.001, 0.2)
	return b


# whoosh down into nothing
func _vanish() -> PackedFloat32Array:
	var b := _buf(0.45)
	_note(b, 0.0, 0.42, 1100.0, 140.0, 0.25, "sq", 0.125, 0.01, 0.3, 12.0, 0.04)
	_note(b, 0.0, 0.4, 7000.0, 1500.0, 0.12, "noise", 0.5, 0.05, 0.3)
	return b


# whoosh back up
func _appear() -> PackedFloat32Array:
	var b := _buf(0.4)
	_note(b, 0.0, 0.36, 160.0, 1000.0, 0.25, "sq", 0.125, 0.05, 0.15, 12.0, 0.04)
	_note(b, 0.0, 0.35, 1500.0, 7000.0, 0.1, "noise", 0.5, 0.1, 0.2)
	return b


# ----------------------------------------------------------------- music ----

## Slime king: bouncy, a bit goofy, A minor, 140 bpm, 16 bars (A A' B A'')
func _slime_music() -> PackedFloat32Array:
	var bpm := 140.0
	var beat := 60.0 / bpm
	var bars := 16
	var b := _buf(bars * 4 * beat)
	# chord roots per bar (midi), bass bounces root / octave in eighths
	var roots := [45, 45, 41, 43, 45, 45, 41, 40, 38, 38, 41, 43, 45, 41, 43, 40]
	for bar in bars:
		var root: int = roots[bar]
		for e in 8:
			var t := (bar * 4 + e * 0.5) * beat
			var n := root + (12 if e % 2 == 1 else 0)
			_note(b, t, beat * 0.4, _hz(n - 12), _hz(n - 12), 0.32, "tri", 0.5, 0.003, 0.05)
		# drums: kick on 1 and 3, snare on 2 and 4, hats on the eighths
		for q in 4:
			var t := (bar * 4 + q) * beat
			_drum(b, t, "kick" if q % 2 == 0 else "snare")
			_drum(b, t + beat * 0.5, "hat")
			_drum(b, t, "hat", 0.6)
	# lead: a squelchy hook, two phrases, staccato with vibrato
	var hook := [[69, 0.5], [72, 0.5], [71, 0.5], [69, 0.5], [76, 1.0], [74, 0.5], [72, 0.5],
		[71, 0.5], [72, 0.5], [74, 0.5], [71, 0.5], [69, 2.0]]
	var bridge := [[74, 1.0], [72, 0.5], [74, 0.5], [77, 1.0], [76, 1.0],
		[74, 0.5], [72, 0.5], [71, 0.5], [72, 0.5], [74, 2.0]]
	var sections := [[0, hook], [4, hook], [8, bridge], [12, hook]]
	for sec: Array in sections:
		var t: float = sec[0] * 4 * beat
		for rep in 2:
			for pair: Array in sec[1]:
				var len: float = pair[1] * beat
				_note(b, t, len * 0.8, _hz(pair[0]), _hz(pair[0]), 0.16, "sq", 0.25, 0.004, 0.04, 6.0, 0.012)
				t += len
	return b


## The summoner: slow, eerie, D minor with a flat second, 100 bpm, 16 bars.
## Drone, echoing arpeggios, soft drums, a sparse ghostly melody
func _summoner_music() -> PackedFloat32Array:
	var bpm := 100.0
	var beat := 60.0 / bpm
	var bars := 16
	var b := _buf(bars * 4 * beat)
	# chords (arpeggio notes) per 2 bars: Dm, Bb, Gm, Eb(flat 2 colour), Dm, Bb, A, Dm
	var chords := [[62, 65, 69, 74], [58, 62, 65, 70], [55, 58, 62, 67], [63, 67, 70, 75],
		[62, 65, 69, 74], [58, 62, 65, 70], [57, 61, 64, 69], [62, 65, 69, 74]]
	for c in chords.size():
		var notes: Array = chords[c]
		var t0 := c * 8 * beat
		# drone: the chord root low, held for the 2 bars
		_note(b, t0, 8 * beat, _hz(notes[0] - 24), _hz(notes[0] - 24), 0.22, "tri", 0.5, 0.3, 0.4)
		_note(b, t0, 8 * beat, _hz(notes[0] - 12), _hz(notes[0] - 12), 0.07, "sq", 0.125, 0.5, 0.5, 4.0, 0.006)
		# arpeggio in eighths, up and down, with a quieter echo a dotted eighth later
		var pattern := [0, 1, 2, 3, 2, 1, 2, 3]
		for e in 16:
			var n: int = notes[pattern[e % 8]]
			var t := t0 + e * 0.5 * beat
			_note(b, t, beat * 0.45, _hz(n), _hz(n), 0.12, "sq", 0.25, 0.004, 0.12)
			_note(b, t + beat * 0.75, beat * 0.45, _hz(n), _hz(n), 0.045, "sq", 0.25, 0.004, 0.12)
		# soft heartbeat drums
		for bar in 2:
			var tb := t0 + bar * 4 * beat
			_drum(b, tb, "kick", 0.8)
			_drum(b, tb + beat * 0.5, "kick", 0.5)
			_drum(b, tb + 2 * beat, "snare", 0.5)
			for q in 4:
				_drum(b, tb + q * beat + beat * 0.5, "hat", 0.5)
	# ghost melody in the second half, slow and wavering
	var melody := [[74, 2.0], [73, 1.0], [70, 1.0], [69, 4.0], [70, 2.0], [74, 2.0], [72, 4.0],
		[74, 2.0], [77, 2.0], [76, 2.0], [73, 2.0], [74, 8.0]]
	var t := 8 * 4 * beat
	for pair: Array in melody:
		var len: float = pair[1] * beat
		_note(b, t, len * 0.95, _hz(pair[0]), _hz(pair[0]), 0.1, "tri", 0.5, 0.05, 0.3, 5.0, 0.015)
		t += len
	return b
