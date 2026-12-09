extends AudioStreamPlayer
## The level's music. Made by tools/make_music.gd: an 8-bit loop for the
## dungeon, a dreamier one for the mossy caves and a fallback for the boss
## (each boss brings its own music, see boss_level.gd), all in A minor so the
## notes the ball plays (Sfx.play_tune) fit over them.
## In normal levels this node doesn't play itself: it hands its track to
## LevelMusic (level_music.gd), which keeps playing between levels so the
## music only changes when the theme does. The boss room plays here as before.
## The old track, background_loop.wav, is still in assets/audio but not used
## for now.
## Looping is set in each WAV's import settings (Loop Mode: Forward). Setting
## loop_mode here instead leaves loop_end at 0 and the track plays silence.

const LEVEL_MUSIC := preload("res://assets/audio/music/dungeon_loop.wav")
const MOSS_MUSIC := preload("res://assets/audio/music/moss_loop.wav")
const BOSS_MUSIC := preload("res://assets/audio/music/boss_loop.wav")
const LevelMusic := preload("res://scripts/level_music.gd")

## how loud the music plays, in dB
@export var music_volume_db: float = -9.0


func _ready() -> void:
	var boss := owner != null and owner.scene_file_path.contains("boss")
	volume_db = music_volume_db
	if boss:
		# the boss room plays its own music right here (boss_level.gd swaps
		# in the boss's track), so the level music steps aside
		LevelMusic.fade_out(get_tree())
		stream = BOSS_MUSIC
		if not playing:
			play()
		return
	# autoplay started this node; the shared level music plays instead
	stop()
	var track := MOSS_MUSIC if LevelTheme.zone_index(LevelManager.level_number) == 1 else LEVEL_MUSIC
	LevelMusic.play_track(get_tree(), track, music_volume_db)
