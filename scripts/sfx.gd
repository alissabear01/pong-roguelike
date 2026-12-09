extends Node
## Plays one-shot sound effects from anywhere: Sfx.play(&"ball_hit").
## Autoloaded as `Sfx`. Keeps a small pool of players so sounds can overlap.
## Runs while the tree is paused, so a sound that starts just before a pause
## (losing the last life, clearing a level) still plays out.
## Sounds: assets/audio/sfx, CC0, see CREDITS.txt there.

const SOUNDS := {
	&"ball_hit": preload("res://assets/audio/sfx/ball_hit.wav"),
	&"enemy_hurt": preload("res://assets/audio/sfx/enemy_hurt.wav"),
	&"enemy_defeated": preload("res://assets/audio/sfx/enemy_defeated.wav"),
	&"life_lost": preload("res://assets/audio/sfx/life_lost.wav"),
	&"aim_beep": preload("res://assets/audio/sfx/aim_beep.wav"),
	&"chest_open": preload("res://assets/audio/sfx/chest_open.wav"),
	# the chest bursting open: lid clunk and a little treasure jingle (made by
	# tools/make_music.gd). chest_open is the old one, kept but not used for now
	&"chest_unlock": preload("res://assets/audio/sfx/chest_unlock.wav"),
	&"boss_hurt": preload("res://assets/audio/sfx/boss_hurt.wav"),
	&"boss_defeated": preload("res://assets/audio/sfx/boss_defeated.wav"),
	# the bosses' own sounds, made by tools/make_boss_audio.gd
	&"slime_squelch": preload("res://assets/audio/sfx/slime_squelch.wav"),
	&"slime_split": preload("res://assets/audio/sfx/slime_split.wav"),
	&"slime_bounce": preload("res://assets/audio/sfx/slime_bounce.wav"),
	&"summon_cast": preload("res://assets/audio/sfx/summon_cast.wav"),
	&"minion_pop": preload("res://assets/audio/sfx/minion_pop.wav"),
	&"ward_up": preload("res://assets/audio/sfx/ward_up.wav"),
	&"ward_break": preload("res://assets/audio/sfx/ward_break.wav"),
	&"vanish": preload("res://assets/audio/sfx/vanish.wav"),
	&"appear": preload("res://assets/audio/sfx/appear.wav"),
	# the balls' spell notes, one per ball. made by tools/make_music.gd
	&"spell_arcane": preload("res://assets/audio/sfx/spell_arcane.wav"),
	&"spell_fire": preload("res://assets/audio/sfx/spell_fire.wav"),
	&"spell_freeze": preload("res://assets/audio/sfx/spell_freeze.wav"),
	&"spell_poison": preload("res://assets/audio/sfx/spell_poison.wav"),
	&"spell_homing": preload("res://assets/audio/sfx/spell_homing.wav"),
	&"spell_split": preload("res://assets/audio/sfx/spell_split.wav"),
	&"spell_death": preload("res://assets/audio/sfx/spell_death.wav"),
	# the ball hitting each kind of enemy, and the skeleton's wooden shield
	&"hit_bones": preload("res://assets/audio/sfx/hit_bones.wav"),
	&"hit_shield": preload("res://assets/audio/sfx/hit_shield.wav"),
	&"hit_slime": preload("res://assets/audio/sfx/hit_slime.wav"),
	&"hit_bug": preload("res://assets/audio/sfx/hit_bug.wav"),
	&"hit_bat": preload("res://assets/audio/sfx/hit_bat.wav"),
}

## volume tweaks per sound in dB, for any that come out too loud or quiet
const VOLUME := {
	&"ball_hit": -8.0,
	&"aim_beep": -6.0,
	&"life_lost": -7.0,
	&"slime_bounce": -8.0,
	&"summon_cast": -6.0,
	&"minion_pop": -6.0,
	&"spell_arcane": -10.0,
	&"spell_fire": -10.0,
	&"spell_freeze": -10.0,
	&"spell_poison": -10.0,
	&"spell_homing": -10.0,
	&"spell_split": -10.0,
	&"spell_death": -6.0,
	&"hit_bones": -5.0,
	&"hit_shield": -4.0,
	&"hit_slime": -5.0,
	&"hit_bug": -6.0,
	&"hit_bat": -8.0,
	&"chest_unlock": -6.0,
}

## how many sounds can play at once. the oldest gets cut off past this
const VOICES := 12

var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)


## pitch above 1 is higher. a little pitch_jitter (like 0.05) stops a sound
## that repeats a lot, like the ball hitting walls, from sounding robotic
func play(sound: StringName, pitch: float = 1.0, pitch_jitter: float = 0.0, volume_offset: float = 0.0) -> void:
	if not SOUNDS.has(sound):
		push_warning("no sound called %s" % sound)
		return
	# a free player if there is one, otherwise cut off the oldest
	var player := _players[_next]
	for p in _players:
		if not p.playing:
			player = p
			break
	_next = (_players.find(player) + 1) % VOICES

	player.stream = SOUNDS[sound]
	player.volume_db = VOLUME.get(sound, 0.0) + volume_offset
	player.pitch_scale = pitch + randf_range(-pitch_jitter, pitch_jitter)
	player.play()


# ---- the ball's tune ----

## the melody the ball plays, one note per bounce, as semitones above A4.
## all from A minor pentatonic, so any note sounds right over the music
const TUNE := [
	0, 3, 7, 10, 7, 5, 3, 0,
	3, 7, 12, 10, 7, 10, 7, 5,
	0, 3, 5, 7, 10, 12, 15, 12,
	10, 7, 5, 3, 5, 3, -2, 0,
]

var _tune_step := 0


## plays the next note of the ball's tune with that ball's spell sound
## (spell_arcane, spell_fire...). volume_offset in dB, so quieter bounces
## (walls) can sit under the louder ones (paddles)
func play_tune(spell: StringName = &"spell_arcane", volume_offset: float = 0.0) -> void:
	var semitones: int = TUNE[_tune_step % TUNE.size()]
	_tune_step += 1
	play(spell, pow(2.0, semitones / 12.0), 0.0, volume_offset)


## starts the tune from its first note again, for a new run
func restart_tune() -> void:
	_tune_step = 0
