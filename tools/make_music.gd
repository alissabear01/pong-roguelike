extends SceneTree
## Writes the game's music and the balls' spell notes as WAV files:
##   assets/audio/music/dungeon_loop.wav  calm loop for the normal levels
##   assets/audio/music/boss_loop.wav     faster, darker loop for the boss
##   assets/audio/music/moss_loop.wav     airy loop for the mossy caves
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
	_render_song(92.0, ["Am", "F", "C", "G", "Am", "F", "G", "Em"], false)
	_save("res://assets/audio/music/dungeon_loop.wav", true)
	_render_song(116.0, ["Am", "Am", "F", "G", "Am", "Am", "Dm", "Em"], true)
	_save("res://assets/audio/music/boss_loop.wav", true)
	_render_moss(84.0, ["Am", "D", "Am", "D", "F", "C", "G", "Am"])
	_save("res://assets/audio/music/moss_loop.wav", true)
	for kind: String in SPELLS:
		_render_spell(kind)
		_save("res://assets/audio/sfx/spell_%s.wav" % kind.trim_suffix("_ball"), false)
	_render_death()
	_save("res://assets/audio/sfx/spell_death.wav", false)
	for kind: String in ["bones", "shield", "slime", "bug", "bat"]:
		_render_hit(kind)
		_save("res://assets/audio/sfx/hit_%s.wav" % kind, false)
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
			_tone(t, beat * 1.5, _freq(root), 0.22, 0.0, 0.01, 0.15, 0.6, [1.0, 0.3, 0.1])
			_tone(t + beat * 2.5, beat * 1.0, _freq(root), 0.16, 0.0, 0.01, 0.15, 0.45, [1.0, 0.3, 0.1])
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
		var kicks := [0, 2] if boss else [0]
		for k: int in kicks:
			_kick(t + k * beat, 0.3 if boss else 0.24)
		if boss:
			for k in [1, 3]:
				_noise(t + k * beat, 0.09, 0.05, 0.0)
		for i in 8:
			if i % 2 == 1:
				_noise(t + i * beat * 0.5, 0.025, 0.02 if boss else 0.014, 0.3)
	_reverb(0.3 if not boss else 0.22)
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


# ---- spell notes: one per ball, all pitched at A4 so Sfx.play_tune can play
# the melody with any of them ----

const SPELLS := ["arcane", "fire_ball", "freeze_ball", "poison_ball", "homing_ball", "split_ball"]


func _render_spell(kind: String) -> void:
	_len = int(1.4 * RATE)
	_l = PackedFloat32Array()
	_l.resize(_len)
	_r = PackedFloat32Array()
	_r.resize(_len)
	var a4 := 440.0
	match kind:
		"arcane":
			# the plain ball: a bell that slides up into the note, with a twin a
			# hair sharp that makes it shimmer
			_voice(a4, 0.5, 0.003, 0.4, [[1, 1.0], [2, 0.25], [3, 0.06]], -1.5, 0.04, 0.0, 0.0)
			_voice(a4 * 1.004, 0.25, 0.01, 0.4, [[1, 1.0], [2, 0.15]], -1.5, 0.04, 0.0, 0.0)
		"fire_ball":
			# a soft note with a fizz of sizzle riding on it, pulsing in time
			# with the note so it blends in rather than sitting on top
			_voice(a4, 0.45, 0.003, 0.32, [[1, 1.0], [2, 0.2]], 0.0, 0.0, 0.0, 0.0)
			_fizz(a4, 0.09, 0.2)
		"freeze_ball":
			# struck glass: the partials aren't quite in tune with each other,
			# which gives it a cold ring
			_voice(a4, 0.5, 0.002, 0.55, [[1, 1.0], [2.76, 0.22], [5.4, 0.08]], 0.0, 0.0, 0.0, 0.0)
		"poison_ball":
			# hollow and woody (only the odd harmonics, like a clarinet), with
			# the faintest slow waver. stays right on the note
			_voice(a4, 0.55, 0.004, 0.35, [[1, 1.0], [3, 0.3], [5, 0.1]], 0.0, 0.0, 4.5, 0.05)
		"homing_ball":
			# soft and floaty: slower start, gentle vibrato, a wide chorus
			_voice(a4 * 0.997, 0.35, 0.02, 0.45, [[1, 1.0], [2, 0.3]], 0.0, 0.0, 5.5, 0.12)
			_voice(a4 * 1.003, 0.35, 0.02, 0.45, [[1, 1.0], [2, 0.3]], 0.0, 0.0, 5.0, 0.12)
		"split_ball":
			# the note with a quiet fifth above it, a fuller, doubled sound
			_voice(a4, 0.5, 0.003, 0.35, [[1, 1.0], [2, 0.2]], -1.0, 0.03, 0.0, 0.0)
			_voice(a4 * 1.5, 0.16, 0.003, 0.3, [[1, 1.0]], -1.0, 0.03, 0.0, 0.0)
	_normalize(0.8)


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


# hissy noise shaped by the note's own wave, so it fizzes at that pitch and
# fades with it, like a sizzling spark
func _fizz(freq: float, amp: float, tau: float) -> void:
	var prev := 0.0
	var phase := 0.0
	for i in _len:
		var t := float(i) / RATE
		var w := _rng.randf_range(-1.0, 1.0)
		var hiss := w - prev
		prev = w
		phase += TAU * freq / RATE
		var shape := 0.5 + 0.5 * sin(phase)
		var env := minf(t / 0.004, 1.0) * exp(-t / tau) * minf((_len - i) / 800.0, 1.0)
		_l[i] += hiss * shape * env * amp
		_r[i] += hiss * shape * env * amp


# the mossy caves: slower and airier. no drums, a woody plucked arpeggio
# instead of bells, a soft bass, and water dripping somewhere in the dark
func _render_moss(bpm: float, bars: Array) -> void:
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
		# breathy pad, slower to swell in than the dungeon's
		for note: int in chord:
			for side in [-1.0, 1.0]:
				_tone(t, bar, _freq(note + side * 0.08), 0.04, side * 0.6, 1.0, 1.2, 0.0, [1.0, 0.1])
		_tone(t, beat * 3.0, _freq(root), 0.18, 0.0, 0.03, 0.4, 0.9, [1.0, 0.2])
		# woody plucks, like a marimba: short, round, an odd overtone
		var tones := [chord[0] + 12, chord[1] + 12, chord[2] + 12, chord[1] + 24]
		var pattern := [0, 2, 1, 3, 1, 2, 0, 2]
		for i in 8:
			if i == 7 and b % 2 == 1:
				continue
			var pan := -0.45 if i % 2 == 0 else 0.45
			_tone(t + i * beat * 0.5, 0.03, _freq(tones[pattern[i]]), 0.05, pan, 0.002, 0.3, 0.14, [1.0, 0.0, 0.0, 0.12])
		# a drip or two per bar at random spots: a short wet plop, no ringing tail
		for d in _rng.randi_range(1, 2):
			_drip(t + _rng.randf_range(0.0, bar), _rng.randf_range(900.0, 1700.0), _rng.randf_range(-0.7, 0.7))
	_reverb(0.45)
	_normalize(0.85)



# a water drop, the way real ones sound: a tiny tap as it lands, then the
# little air bubble it traps rings with a quick upward "plink" and is gone
# in a couple of hundredths of a second
func _drip(t0: float, freq: float, pan: float) -> void:
	var start := int(t0 * RATE)
	var phase := 0.0
	var prev := 0.0
	var gl := cos((pan + 1.0) * PI / 4.0) * 0.08
	var gr := sin((pan + 1.0) * PI / 4.0) * 0.08
	var ring := int(0.004 * RATE)  # the plink starts just after the tap
	for i in int(0.07 * RATE):
		var t := float(i) / RATE
		var w := _rng.randf_range(-1.0, 1.0)
		var tap := (w - prev) * 0.35 * exp(-t / 0.0015)
		prev = w
		var s := tap
		if i >= ring:
			var tb := float(i - ring) / RATE
			phase += TAU * freq * (1.0 + tb / 0.012) / RATE
			s += sin(phase) * minf(tb / 0.0005, 1.0) * exp(-tb / 0.012)
		var j := (start + i) % _len
		_l[j] += s * gl
		_r[j] += s * gr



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
