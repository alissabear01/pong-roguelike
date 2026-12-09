extends SceneTree
## Writes the game's music and the balls' spell notes as WAV files:
##   assets/audio/music/dungeon_loop.wav  8-bit loop for the dungeon levels
##   assets/audio/music/boss_loop.wav     fallback boss loop (the bosses bring their own)
##   assets/audio/music/moss_loop.wav     dreamier 8-bit loop for the mossy caves
##   assets/audio/sfx/spell_*.wav        one spell note per ball, all A4.
##                                        Sfx.play_tune pitches them to play
##                                        the ball's melody
##   assets/audio/sfx/spell_death.wav      losing a life: the spell collapsing
##   assets/audio/sfx/hit_*.wav           the ball hitting each kind of enemy
## Everything is in A minor, so the ball's notes always fit the music.
## Run from the project folder, then let Godot import the new files:
##   godot --headless --path . -s tools/make_music.gd
##   godot --headless --path . --import

const RATE := 32000

# chord voicings (MIDI note numbers) and the bass note under each
const CHORDS := {
	"Am": [[57, 60, 64], 45],
	"F": [[57, 60, 65], 41],
	"C": [[55, 60, 64], 48],
	"G": [[55, 59, 62], 43],
	"Dm": [[57, 62, 65], 50],
	"Em": [[55, 59, 64], 40],
	"D": [[57, 62, 66], 50],
}

var _l := PackedFloat32Array()
var _r := PackedFloat32Array()
var _len := 0
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_rng.seed = 7
	_render_chip_dungeon()
	_save("res://assets/audio/music/dungeon_loop.wav", true)
	_render_song(116.0, ["Am", "Am", "F", "G", "Am", "Am", "Dm", "Em"], true)
	_save("res://assets/audio/music/boss_loop.wav", true)
	_render_chip_moss()
	_save("res://assets/audio/music/moss_loop.wav", true)
	for kind: String in SPELLS:
		_render_chip_spell(kind)
		_save("res://assets/audio/sfx/spell_%s.wav" % kind.trim_suffix("_ball"), false)
	_render_death()
	_save("res://assets/audio/sfx/spell_death.wav", false)
	for kind: String in ["bones", "shield", "slime", "bug", "bat"]:
		_render_hit(kind)
		_save("res://assets/audio/sfx/hit_%s.wav" % kind, false)
	_render_chest()
	_save("res://assets/audio/sfx/chest_unlock.wav", false)
	quit()


func _freq(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


# one bar per chord. everything wraps round the end of the buffer, so tails
# of the last bar ring on into the first and the loop has no seam
func _render_song(bpm: float, bars: Array, boss: bool) -> void:
	var beat := 60.0 / bpm
	var bar := beat * 4.0
	_len = int(bar * bars.size() * RATE)
	_l = PackedFloat32Array()
	_l.resize(_len)
	_r = PackedFloat32Array()
	_r.resize(_len)
	for b in bars.size():
		var t := b * bar
		var chord: Array = CHORDS[bars[b]][0]
		var root: int = CHORDS[bars[b]][1]
		# warm pad: each chord note twice, a hair out of tune left and right
		for note: int in chord:
			for side in [-1.0, 1.0]:
				_tone(t, bar, _freq(note + side * 0.06), 0.05, side * 0.5, 0.5, 0.9, 0.0, [1.0, 0.2, 0.06])
		if boss:
			# driving eighth-note bass, root and octave
			for i in 8:
				var n := root + (12 if i % 4 == 3 else 0)
				_tone(t + i * beat * 0.5, beat * 0.4, _freq(n), 0.17, 0.0, 0.005, 0.06, 0.16, [1.0, 0.45, 0.2])
		else:
			# a round bass that keeps things moving: root, root, octave, root...
			for i in 8:
				var n := root + (12 if i % 4 == 2 else 0)
				_tone(t + i * beat * 0.5, beat * 0.42, _freq(n), 0.15, 0.0, 0.006, 0.08, 0.22, [1.0, 0.3, 0.1])
		# soft bell arpeggio over the chord, with an echo on the other side
		var tones := [chord[0] + 12, chord[1] + 12, chord[2] + 12, chord[0] + 24]
		var pattern := [0, 1, 2, 3, 2, 1, 2, 1] if not boss else [0, 2, 1, 3, 0, 2, 1, 2]
		var steps := 8
		for i in steps:
			if not boss and b % 2 == 0 and i < 2:
				continue  # leave a little breathing room at the top of the phrase
			var at := t + i * beat * 0.5
			var f := _freq(tones[pattern[i]])
			var pan := -0.35 if i % 2 == 0 else 0.35
			var amp := 0.045 if not boss else 0.035
			_tone(at, 0.05, f, amp, pan, 0.004, 0.6, 0.28, [1.0, 0.15, 0.05])
			_tone(at + beat * 0.75, 0.05, f, amp * 0.4, -pan, 0.004, 0.6, 0.28, [1.0, 0.1])
		# percussion: a soft low thump and a quiet shaker
		for k in [0, 2]:
			_kick(t + k * beat, 0.3 if boss else 0.26)
		for k in [1, 3]:
			_noise(t + k * beat, 0.09, 0.05 if boss else 0.035, 0.0)
		for i in 8:
			_noise(t + i * beat * 0.5, 0.025, (0.02 if boss else 0.016) * (1.0 if i % 2 == 1 else 0.6), 0.3)
	# the tune on top: a soft, round lead, so the level has something to hum
	if not boss:
		_melody(beat, [[69, 1], [72, 1], [76, 1.5], [74, 0.5], [72, 2], [69, 1], [72, 1],
			[76, 1], [79, 1], [76, 1], [72, 1], [74, 3], [0, 1],
			[69, 1], [72, 1], [76, 1.5], [79, 0.5], [77, 2], [76, 1], [72, 1],
			[74, 1], [76, 1], [74, 1], [71, 1], [71, 2], [67, 2]], 0.075)
	_reverb(0.22)
	_normalize(0.85)


# a note: attack ramp, optional exponential decay (tau, 0 = holds), then a
# release fade after dur. harm = loudness of the 1st, 2nd, 3rd... harmonic
func _tone(t0: float, dur: float, freq: float, amp: float, pan: float,
		attack: float, release: float, tau: float, harm: Array) -> void:
	var start := int(t0 * RATE)
	var hold := int(dur * RATE)
	var n := hold + int(release * RATE)
	var gl := cos((pan + 1.0) * PI / 4.0) * amp
	var gr := sin((pan + 1.0) * PI / 4.0) * amp
	var att := maxf(attack * RATE, 1.0)
	var rel := maxf(release * RATE, 1.0)
	var w := TAU * freq / RATE
	var decay := exp(-1.0 / (tau * RATE)) if tau > 0.0 else 1.0
	var d := 1.0
	for i in n:
		var env := minf(i / att, 1.0) * d
		if i > hold:
			env *= 1.0 - (i - hold) / rel
		d *= decay
		var s := 0.0
		for k in harm.size():
			s += harm[k] * sin(w * (k + 1) * i)
		var j := (start + i) % _len
		_l[j] += s * env * gl
		_r[j] += s * env * gr


func _kick(t0: float, amp: float) -> void:
	var start := int(t0 * RATE)
	var phase := 0.0
	for i in int(0.35 * RATE):
		var x := float(i) / RATE
		phase += TAU * (45.0 + 70.0 * exp(-x * 30.0)) / RATE
		var s := sin(phase) * exp(-x * 9.0) * minf(i / 40.0, 1.0) * amp
		var j := (start + i) % _len
		_l[j] += s
		_r[j] += s


# a short burst of hissy noise: a shaker when short, a soft snare when longer
func _noise(t0: float, len_s: float, amp: float, pan: float) -> void:
	var start := int(t0 * RATE)
	var prev := 0.0
	var gl := cos((pan + 1.0) * PI / 4.0) * amp
	var gr := sin((pan + 1.0) * PI / 4.0) * amp
	var n := int(len_s * RATE)
	for i in n:
		var w := _rng.randf_range(-1.0, 1.0)
		var s := w - prev
		prev = w
		var env := minf(i / 30.0, 1.0) * exp(-float(i) / (n * 0.3))
		var j := (start + i) % _len
		_l[j] += s * env * gl
		_r[j] += s * env * gr


# a small Schroeder reverb. runs over the loop twice and keeps the second
# pass, so the reverb tail from the end carries into the start
func _reverb(mix: float) -> void:
	_l = _reverb_channel(_l, 0, mix)
	_r = _reverb_channel(_r, 23, mix)


func _reverb_channel(dry: PackedFloat32Array, spread: int, mix: float) -> PackedFloat32Array:
	# all the delay lines live in one array (sizes / starts / read heads per
	# line), since editing a PackedFloat32Array held in an Array copies it
	var sizes: Array[int] = []
	for d: int in [1116, 1188, 1277, 1356, 556, 441]:
		sizes.append(int((d + spread) * RATE / 44100.0))
	var starts: Array[int] = []
	var total := 0
	for s in sizes:
		starts.append(total)
		total += s
	var lines := PackedFloat32Array()
	lines.resize(total)
	var heads: Array[int] = [0, 0, 0, 0, 0, 0]
	var lows: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var out := PackedFloat32Array()
	out.resize(_len)
	for pass_i in 2:
		for i in _len:
			var x := dry[i] * 0.3
			var y := 0.0
			for c in 4:
				var p := starts[c] + heads[c]
				var v := lines[p]
				lows[c] = v * 0.7 + lows[c] * 0.3
				lines[p] = x + lows[c] * 0.8
				heads[c] = (heads[c] + 1) % sizes[c]
				y += v
			for a in [4, 5]:
				var p := starts[a] + heads[a]
				var v := lines[p]
				lines[p] = y + v * 0.5
				heads[a] = (heads[a] + 1) % sizes[a]
				y = v - y * 0.5
			if pass_i == 1:
				out[i] = dry[i] + y * mix
	return out


func _normalize(peak: float) -> void:
	var top := 0.0001
	for i in _len:
		top = maxf(top, maxf(absf(_l[i]), absf(_r[i])))
	var g := peak / top
	for i in _len:
		_l[i] *= g
		_r[i] *= g


# ---- the balls' spell notes (see _render_chip_spell), all pitched at A4
# so Sfx.play_tune can play the melody with any of them ----

const SPELLS := ["arcane", "fire_ball", "freeze_ball", "poison_ball", "homing_ball", "split_ball"]


# one voice of a spell note. partials = [[ratio, loudness], ...]. glide starts
# that many semitones off and slides onto the note over glide_t. vibrato in Hz
# and semitones. drive above 1 adds a soft growl. delay starts it later
func _voice(freq: float, amp: float, attack: float, tau: float, partials: Array,
		glide: float, glide_t: float, vib_rate: float, vib_depth: float,
		drive: float = 1.0, delay: float = 0.0) -> void:
	var phases := PackedFloat32Array()
	phases.resize(partials.size())
	var start := int(delay * RATE)
	for i in _len - start:
		var t := float(i) / RATE
		var semis := 0.0
		if glide_t > 0.0:
			semis += glide * exp(-t / glide_t)
		if vib_rate > 0.0:
			semis += vib_depth * sin(TAU * vib_rate * t) * minf(t / 0.1, 1.0)
		var f := freq * pow(2.0, semis / 12.0)
		var s := 0.0
		for k in partials.size():
			phases[k] += TAU * f * partials[k][0] / RATE
			s += partials[k][1] * sin(phases[k])
		if drive > 1.0:
			s = tanh(s * drive) / drive * 1.5
		var env := minf(t / attack, 1.0) * exp(-t / tau)
		# fade the very end so nothing clicks
		env *= minf((_len - start - i) / 800.0, 1.0)
		_l[start + i] += s * env * amp
		_r[start + i] += s * env * amp



func _save(path: String, stereo: bool) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var bytes := PackedByteArray()
	bytes.resize(_len * (4 if stereo else 2))
	for i in _len:
		if stereo:
			bytes.encode_s16(i * 4, int(clampf(_l[i], -1.0, 1.0) * 32767.0))
			bytes.encode_s16(i * 4 + 2, int(clampf(_r[i], -1.0, 1.0) * 32767.0))
		else:
			bytes.encode_s16(i * 2, int(clampf((_l[i] + _r[i]) * 0.5, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = stereo
	wav.data = bytes
	wav.save_to_wav(path)
	print("wrote ", path, " ", snappedf(float(_len) / RATE, 0.01), " s")


# losing a life: the spell collapses. its note plunges two octaves with a
# growl while a dull poof and a low thud go off under it
func _render_death() -> void:
	_len = int(1.6 * RATE)
	_l = PackedFloat32Array()
	_l.resize(_len)
	_r = PackedFloat32Array()
	_r.resize(_len)
	_voice(110.0, 0.5, 0.003, 0.45, [[1, 1.0], [2, 0.4], [3, 0.15]], 24.0, 0.12, 0.0, 0.0, 1.5)
	_voice(110.0 * 1.03, 0.3, 0.003, 0.4, [[1, 1.0], [2, 0.3]], 24.0, 0.12, 0.0, 0.0, 1.5)
	_poof(0.35, 0.35)
	_kick(0.0, 0.6)
	_normalize(0.85)


# a dull, muffled burst of air
func _poof(amp: float, tau: float) -> void:
	var low := 0.0
	for i in _len:
		var t := float(i) / RATE
		low += (_rng.randf_range(-1.0, 1.0) - low) * 0.06
		var env := minf(t / 0.005, 1.0) * exp(-t / tau)
		_l[i] += low * env * amp * 4.0
		_r[i] += low * env * amp * 4.0


# ---- enemy hits: what the ball hitting each kind of enemy sounds like ----

func _render_hit(kind: String) -> void:
	_len = int(0.5 * RATE)
	_l = PackedFloat32Array()
	_l.resize(_len)
	_r = PackedFloat32Array()
	_r.resize(_len)
	match kind:
		"bones":
			# a hollow knock, then the bones rattle: quick dry clacks that get
			# quieter as they settle
			_knock(0.0, [[420.0, 0.5, 0.03], [1150.0, 0.25, 0.015]], 0.2, 0.4)
			var at := 0.0
			for c in 6:
				var f := _rng.randf_range(1700.0, 2300.0)
				_knock(at, [[f, 1.0, 0.009], [f * 1.55, 0.6, 0.006], [f * 2.3, 0.3, 0.004]], 0.25, 0.4)
				at += _rng.randf_range(0.018, 0.032)
		"shield":
			# a wooden shield: a low, round thunk that dies fast
			_knock(0.0, [[190.0, 1.0, 0.07], [440.0, 0.5, 0.045], [760.0, 0.25, 0.03], [1250.0, 0.1, 0.02]], 0.3, 0.15)
		"slime":
			# a wet splat: a soft thud of a body and a squish of goo
			_squish(0.16, 1.0)
			_knock(0.0, [[90.0, 0.8, 0.06], [160.0, 0.3, 0.04]], 0.0, 0.1)
		"bug":
			# a crunchy shell: two crisp clicks and a crackle of grit
			_knock(0.0, [[3200.0, 1.0, 0.006], [5100.0, 0.5, 0.004]], 0.4, 0.6)
			_knock(0.022, [[2800.0, 0.8, 0.006], [4600.0, 0.4, 0.004]], 0.3, 0.6)
			for g in 10:
				_knock(_rng.randf_range(0.005, 0.07), [[_rng.randf_range(3000.0, 6000.0), 0.15, 0.003]], 0.12, 0.8)
		"bat":
			# a little squeak
			_chirp(0.0)
	_normalize(0.8)


# a struck object: damped sine "modes" [[freq, loudness, decay s], ...] and a
# tick of noise as it's hit. brightness 0-1 is how bright the tick is
func _knock(t0: float, modes: Array, click: float, brightness: float) -> void:
	var start := int(t0 * RATE)
	var low := 0.0
	for i in int(0.3 * RATE):
		if start + i >= _len:
			break
		var t := float(i) / RATE
		var s := 0.0
		for m: Array in modes:
			s += m[1] * sin(TAU * m[0] * t) * exp(-t / m[2])
		low += (_rng.randf_range(-1.0, 1.0) - low) * brightness
		s += low * click * exp(-t / 0.002)
		s *= minf(t / 0.0004, 1.0)
		_l[start + i] += s
		_r[start + i] += s


func _chirp(t0: float) -> void:
	var start := int(t0 * RATE)
	var phase := 0.0
	for i in int(0.09 * RATE):
		if start + i >= _len:
			break
		var t := float(i) / RATE
		var f := 1150.0 + 450.0 * sin(PI * minf(t / 0.045, 1.0))
		phase += TAU * f / RATE
		var s := (sin(phase) + 0.35 * sin(phase * 2.0) + 0.12 * sin(phase * 3.0)) * minf(t / 0.004, 1.0) * exp(-t / 0.025)
		_l[start + i] += s
		_r[start + i] += s


# wet goo: noise through a ringing filter that sweeps down, the "shlk" of
# something sinking into slime
func _squish(len_s: float, amp: float) -> void:
	var low := 0.0
	var band := 0.0
	var n := int(len_s * RATE)
	for i in n:
		var t := float(i) / RATE
		var cutoff := 250.0 + 800.0 * exp(-t / (len_s * 0.35))
		var f := 2.0 * sin(PI * cutoff / RATE)
		var x := _rng.randf_range(-1.0, 1.0)
		var high := x - low - 0.3 * band
		band += f * high
		low += f * band
		var env := minf(t / 0.006, 1.0) * (1.0 - float(i) / n)
		_l[i] += band * env * amp
		_r[i] += band * env * amp


# ---- chiptune: the same style as Marlon's boss music (tools/make_boss_audio.gd):
# pulse-wave leads, a triangle bass and noise drums ----

var _lfsr := 0x1234


func _chip_start(seconds: float) -> void:
	_len = int(seconds * RATE)
	_l = PackedFloat32Array()
	_l.resize(_len)
	_r = PackedFloat32Array()
	_r.resize(_len)


# 15-bit noise like the old consoles
func _chip_noise() -> float:
	var bit := (_lfsr ^ (_lfsr >> 1)) & 1
	_lfsr = (_lfsr >> 1) | (bit << 14)
	return 1.0 if _lfsr & 1 else -1.0


## one chip note, wrapping round the end of the buffer so loops are seamless.
## wave "sq" (with duty), "tri" or "noise". decay > 0 fades it out like a
## plucked note (seconds), else it holds. arp > 0 flips up an octave every
## arp seconds, the old shimmery trick
func _chip(start: float, length: float, freq: float, vol: float, wave := "sq",
		duty := 0.5, attack := 0.004, release := 0.05, vib_hz := 0.0,
		vib_depth := 0.0, pan := 0.0, decay := 0.0, arp := 0.0) -> void:
	var a := int(start * RATE)
	var n := int(length * RATE)
	var phase := 0.0
	var held := 0.0
	var gl := cos((pan + 1.0) * PI / 4.0) * 1.41
	var gr := sin((pan + 1.0) * PI / 4.0) * 1.41
	for i in n:
		var t := float(i) / RATE
		var f := freq
		if vib_hz > 0.0:
			f *= 1.0 + vib_depth * sin(TAU * vib_hz * t) * minf(t / 0.08, 1.0)
		if arp > 0.0 and int(t / arp) % 2 == 1:
			f *= 2.0
		phase += f / RATE
		var env := 1.0
		if t < attack:
			env = t / attack
		elif t > length - release:
			env = maxf((length - t) / release, 0.0)
		if decay > 0.0:
			env *= exp(-t / decay)
		var s: float
		match wave:
			"tri":
				s = 2.0 * absf(2.0 * fposmod(phase, 1.0) - 1.0) - 1.0
			"noise":
				if fposmod(phase, 1.0) < f / RATE:
					held = _chip_noise()
				s = held
			_:
				s = 1.0 if fposmod(phase, 1.0) < duty else -1.0
		var j := (a + i) % _len
		_l[j] += s * vol * env * gl
		_r[j] += s * vol * env * gr


func _chip_drum(start: float, kind: String, vol := 1.0) -> void:
	match kind:
		"kick":
			# a falling triangle thump
			var a := int(start * RATE)
			var phase := 0.0
			for i in int(0.14 * RATE):
				var t := float(i) / RATE
				phase += lerpf(140.0, 40.0, t / 0.14) / RATE
				var s := (2.0 * absf(2.0 * fposmod(phase, 1.0) - 1.0) - 1.0) * 0.5 * vol
				s *= minf(t / 0.002, 1.0) * minf((0.14 - t) / 0.08, 1.0)
				var j := (a + i) % _len
				_l[j] += s
				_r[j] += s
		"snare": _chip(start, 0.12, 2400.0, 0.2 * vol, "noise", 0.5, 0.002, 0.09)
		"hat": _chip(start, 0.035, 9000.0, 0.08 * vol, "noise", 0.5, 0.001, 0.025)


## plays [midi, beats] pairs from start, staccato
func _chip_line(start: float, beat: float, notes: Array, vol: float, wave: String,
		duty: float, gate := 0.8, vib := 0.012, pan := 0.0) -> void:
	var t := start
	for pair: Array in notes:
		var len: float = pair[1] * beat
		if pair[0] > 0:
			_chip(t, len * gate, _freq(pair[0]), vol, wave, duty, 0.004, 0.04, 6.0, vib, pan)
		t += len


## the dungeon, 8-bit: 116 bpm, 16 bars. a bouncing triangle bass, sparkly
## triangle arpeggios in sixteenths, noise drums, and our own tune on a
## hollow square lead with an echo. (the boss music uses thinner pulse leads
## and pulse arpeggios, so the levels sound related but not the same)
func _render_chip_dungeon() -> void:
	var bpm := 116.0
	var beat := 60.0 / bpm
	_chip_start(16 * 4 * beat)
	var chords := ["Am", "F", "C", "G", "Am", "F", "G", "Em",
		"Am", "F", "C", "G", "Am", "F", "G", "Am"]
	for bar in 16:
		var chord: Array = CHORDS[chords[bar]][0]
		var root: int = CHORDS[chords[bar]][1]
		var t0 := bar * 4 * beat
		for e in 8:
			var n := root + (12 if e % 4 == 2 else 0)
			_chip(t0 + e * 0.5 * beat, beat * 0.4, _freq(n - 12), 0.28, "tri", 0.5, 0.003, 0.05)
		var tones := [chord[0] + 12, chord[1] + 12, chord[2] + 12, chord[0] + 24]
		for s in 16:
			var pan := -0.35 if s % 2 == 0 else 0.35
			_chip(t0 + s * 0.25 * beat, beat * 0.2, _freq(tones[[0, 1, 2, 3, 2, 1, 2, 1][s % 8]]),
					0.09, "tri", 0.5, 0.002, 0.04, 0.0, 0.0, pan)
		for q in 4:
			var t := t0 + q * beat
			_chip_drum(t, "kick" if q % 2 == 0 else "snare", 0.65)
			_chip_drum(t + beat * 0.5, "hat", 0.6)
	var tune := [[69, 1], [72, 1], [76, 1.5], [74, 0.5], [72, 2], [69, 1], [72, 1],
		[76, 1], [79, 1], [76, 1], [72, 1], [74, 3], [0, 1],
		[69, 1], [72, 1], [76, 1.5], [79, 0.5], [77, 2], [76, 1], [72, 1],
		[74, 1], [76, 1], [74, 1], [71, 1], [71, 2], [67, 2]]
	var tune2 := tune.slice(0, tune.size() - 2) + [[71, 1], [72, 1], [69, 2]]
	var t := 0.0
	for phrase: Array in [tune, tune2]:
		_chip_line(t, beat, phrase, 0.085, "sq", 0.5, 0.85, 0.01)
		_chip_line(t + beat * 0.75, beat, phrase, 0.03, "sq", 0.5, 0.85, 0.01, 0.5)
		t += 32 * beat
	_normalize(0.85)


## the mossy caves, 8-bit: dreamier, 100 bpm, 16 bars. a low drone, an
## echoing arpeggio, a soft heartbeat, chip water drips, and a gentle
## triangle tune in the second half
func _render_chip_moss() -> void:
	var bpm := 100.0
	var beat := 60.0 / bpm
	_chip_start(16 * 4 * beat)
	var chords := ["Am", "D", "Am", "D", "F", "C", "G", "Am"]
	var pattern := [0, 1, 2, 3, 2, 1, 2, 3]
	for c in chords.size():
		var chord: Array = CHORDS[chords[c]][0]
		var root: int = CHORDS[chords[c]][1]
		var notes := [chord[0], chord[1], chord[2], chord[0] + 12]
		var t0 := c * 8 * beat
		_chip(t0, 8 * beat, _freq(root - 12), 0.24, "tri", 0.5, 0.3, 0.4)
		for e in 16:
			var n: int = notes[pattern[e % 8]] + 12
			var t := t0 + e * 0.5 * beat
			var pan := -0.3 if e % 2 == 0 else 0.3
			_chip(t, beat * 0.4, _freq(n), 0.07, "sq", 0.25, 0.004, 0.1, 0.0, 0.0, pan)
			_chip(t + beat * 0.75, beat * 0.4, _freq(n), 0.028, "sq", 0.25, 0.004, 0.1, 0.0, 0.0, -pan)
		for bar in 2:
			var tb := t0 + bar * 4 * beat
			_chip_drum(tb, "kick", 0.5)
			_chip_drum(tb + 2 * beat, "kick", 0.4)
			_chip_drum(tb + 3 * beat, "snare", 0.2)
			for q in 4:
				_chip_drum(tb + q * beat + beat * 0.5, "hat", 0.22)
			# a drip: a tiny triangle blip that jumps up, somewhere in the bar
			var td := tb + _rng.randf_range(0.0, 4.0) * beat
			var fd := _rng.randf_range(900.0, 1400.0)
			_chip(td, 0.03, fd, 0.07, "tri", 0.5, 0.001, 0.015, 0.0, 0.0, _rng.randf_range(-0.6, 0.6))
			_chip(td + 0.025, 0.04, fd * 1.6, 0.05, "tri", 0.5, 0.001, 0.03, 0.0, 0.0, _rng.randf_range(-0.6, 0.6))
	var tune := [[76, 2], [72, 2], [74, 4], [69, 2], [72, 2], [74, 2], [69, 2],
		[72, 2], [77, 2], [76, 4], [74, 2], [71, 2], [69, 4]]
	_chip_line(8 * 4 * beat, beat, tune, 0.09, "tri", 0.5, 0.95, 0.015)
	_normalize(0.85)


## the ball's spell notes, 8-bit, all A4, one per ball. kept gentle: mostly
## triangle and half-duty square (the softest chip waves), then rounded off
## with a low-pass so nothing is sharp on the ears
func _render_chip_spell(kind: String) -> void:
	_chip_start(0.6)
	var a4 := 440.0
	match kind:
		"arcane":
			# a soft "bling": a quick flick up an octave, then the note
			_chip(0.0, 0.03, a4 * 2.0, 0.14, "tri", 0.5, 0.002, 0.01)
			_chip(0.025, 0.5, a4, 0.35, "tri", 0.5, 0.003, 0.1, 6.0, 0.008, 0.0, 0.18)
			_chip(0.025, 0.5, a4, 0.08, "sq", 0.5, 0.003, 0.1, 6.0, 0.008, 0.0, 0.14)
		"fire_ball":
			# warm square with a light fizz of noise on it
			_chip(0.0, 0.5, a4, 0.3, "tri", 0.5, 0.002, 0.1, 0.0, 0.0, 0.0, 0.15)
			_chip(0.0, 0.5, a4, 0.1, "sq", 0.5, 0.002, 0.1, 0.0, 0.0, 0.0, 0.12)
			_chip(0.0, 0.22, 3500.0, 0.05, "noise", 0.5, 0.002, 0.1, 0.0, 0.0, 0.0, 0.07)
		"freeze_ball":
			# clear and icy: a clean triangle with a quiet ring an octave up that
			# fades first, like tapping glass
			_chip(0.0, 0.55, a4, 0.38, "tri", 0.5, 0.002, 0.12, 0.0, 0.0, 0.0, 0.22)
			_chip(0.0, 0.4, a4 * 2.0, 0.13, "tri", 0.5, 0.002, 0.1, 0.0, 0.0, 0.0, 0.09)
		"poison_ball":
			# a hollow square with a slow woozy wobble
			_chip(0.0, 0.5, a4, 0.3, "tri", 0.5, 0.004, 0.1, 5.0, 0.012, 0.0, 0.17)
			_chip(0.0, 0.5, a4, 0.12, "sq", 0.5, 0.004, 0.1, 5.0, 0.012, 0.0, 0.17)
		"homing_ball":
			# two soft triangles a hair apart, floaty, with vibrato
			_chip(0.0, 0.55, a4 * 0.997, 0.25, "tri", 0.5, 0.01, 0.12, 6.0, 0.01, 0.0, 0.2)
			_chip(0.0, 0.55, a4 * 1.003, 0.25, "tri", 0.5, 0.01, 0.12, 5.0, 0.01, 0.0, 0.2)
		"split_ball":
			# the note and its fifth together
			_chip(0.0, 0.5, a4, 0.3, "tri", 0.5, 0.002, 0.1, 0.0, 0.0, 0.0, 0.16)
			_chip(0.0, 0.5, a4 * 1.5, 0.16, "tri", 0.5, 0.002, 0.1, 0.0, 0.0, 0.0, 0.14)
			_chip(0.0, 0.5, a4, 0.06, "sq", 0.5, 0.002, 0.1, 0.0, 0.0, 0.0, 0.12)
	_soften(3000.0)
	_normalize(0.8)


# a gentle low-pass over the whole buffer, to take the edge off chip waves
func _soften(cutoff: float) -> void:
	var k := 1.0 - exp(-TAU * cutoff / RATE)
	var yl := 0.0
	var yr := 0.0
	for i in _len:
		yl += (_l[i] - yl) * k
		yr += (_r[i] - yr) * k
		_l[i] = yl
		_r[i] = yr


## a tune of [midi, beats] pairs (0 = rest) on a soft, round lead, a bit
## like a triangle wave but rounder, ringing a little as each note ends
func _melody(beat: float, notes: Array, amp: float) -> void:
	var t := 0.0
	for pair: Array in notes:
		var len: float = pair[1] * beat
		if pair[0] > 0:
			_tone(t, len * 0.85, _freq(pair[0]), amp, 0.0, 0.012, 0.25, len * 1.2, [1.0, 0.0, 0.11, 0.0, 0.04])
		t += len


## a chest bursting open: the wooden lid clunks and a little 8-bit treasure
## jingle runs up (A minor pentatonic, so it fits the music), ending on a
## shimmer. kept soft like the ball notes
func _render_chest() -> void:
	_chip_start(1.0)
	# the lid: a round wooden clunk, then a lighter clack as it lands open
	_knock(0.0, [[170.0, 1.0, 0.06], [400.0, 0.5, 0.04], [720.0, 0.25, 0.025]], 0.35, 0.2)
	_knock(0.07, [[260.0, 0.45, 0.035], [610.0, 0.25, 0.02]], 0.2, 0.25)
	# the jingle: quick notes up, the last one held with a sparkle
	var notes := [69, 72, 76, 81]
	for i in notes.size():
		var at := 0.09 + i * 0.065
		var last := i == notes.size() - 1
		var len := 0.45 if last else 0.09
		_chip(at, len, _freq(notes[i]), 0.16, "tri", 0.5, 0.002, 0.06, 6.0 if last else 0.0, 0.008, 0.0, 0.22 if last else 0.0)
		_chip(at, len, _freq(notes[i]), 0.05, "sq", 0.5, 0.002, 0.06, 0.0, 0.0, 0.0, 0.18 if last else 0.0)
	# shimmer on top of the last note: a soft octave flicker
	_chip(0.29, 0.4, _freq(88), 0.05, "tri", 0.5, 0.01, 0.1, 0.0, 0.0, 0.0, 0.15, 0.03)
	_soften(4000.0)
	_normalize(0.8)
