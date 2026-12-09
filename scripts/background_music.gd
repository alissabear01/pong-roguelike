extends AudioStreamPlayer
## The level's music. Made by tools/make_music.gd: a calm loop for the
## dungeon, an airier one for the mossy caves and a faster one for the boss,
## all in A minor so the notes the ball plays (Sfx.play_tune) fit over them.
## The old track, background_loop.wav, is still in assets/audio but not used
## for now.
## Looping is set in each WAV's import settings (Loop Mode: Forward). Setting
## loop_mode here instead leaves loop_end at 0 and the track plays silence.

const LEVEL_MUSIC := preload("res://assets/audio/music/dungeon_loop.wav")
const MOSS_MUSIC := preload("res://assets/audio/music/moss_loop.wav")
const BOSS_MUSIC := preload("res://assets/audio/music/boss_loop.wav")

## how loud the music plays, in dB
@export var music_volume_db: float = -9.0


func _ready() -> void:
	var boss := owner != null and owner.scene_file_path.contains("boss")
	if boss:
		stream = BOSS_MUSIC
	elif LevelTheme.zone_index(LevelManager.level_number) == 1:
		stream = MOSS_MUSIC
	else:
		stream = LEVEL_MUSIC
	volume_db = music_volume_db
	if not playing:
		play()
