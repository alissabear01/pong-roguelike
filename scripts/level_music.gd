extends AudioStreamPlayer
## The level music, kept playing from one level to the next. It lives on the
## tree's root rather than in a level, so changing level doesn't cut it off:
## when the next level has the same theme the track just carries on, and when
## the theme changes it fades across to the new one. Each level's
## BackgroundMusic node (background_music.gd) asks for its track with
## LevelMusic.play_track(). It fades itself out in any scene without a
## BackgroundMusic node (the menus) and in boss fights, which play the boss's
## own music instead.

const NODE_NAME := "LevelMusic"
## seconds to fade a track out, or across to a new one
const FADE := 0.6

var _volume := -9.0
var _fade: Tween


## plays track as the level music. carries on if it's already playing it
static func play_track(tree: SceneTree, track: AudioStream, volume: float) -> void:
	var player: AudioStreamPlayer = tree.root.get_node_or_null(NODE_NAME)
	if player == null:
		player = load("res://scripts/level_music.gd").new()
		player.name = NODE_NAME
		# the root is busy adding the new level right now, so join it after
		tree.root.add_child.call_deferred(player)
	player.call_deferred("_switch_to", track, volume)


## fades the level music out (the boss fight brings its own)
static func fade_out(tree: SceneTree) -> void:
	var player = tree.root.get_node_or_null(NODE_NAME)
	if player:
		player._fade_out()


func _ready() -> void:
	# keeps playing through the paused moment while levels swap
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	# a scene with no level music of its own (a menu): fade away
	var scene := get_tree().current_scene
	if playing and scene != null and scene.get_node_or_null("BackgroundMusic") == null:
		_fade_out()


func _switch_to(track: AudioStream, volume: float) -> void:
	_volume = volume
	if stream == track and playing:
		# same theme: carry on, and come back up if it was fading out
		_fade_to(volume)
		return
	if playing:
		# a new theme: fade the old one out, then start the new one
		await _fade_to(-40.0)
	stream = track
	volume_db = -40.0
	play()
	_fade_to(volume)


func _fade_out() -> void:
	if _fade and _fade.is_running() and volume_db < _volume:
		return
	await _fade_to(-40.0)
	if volume_db <= -39.0:
		stop()


func _fade_to(db: float) -> Signal:
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "volume_db", db, FADE)
	return _fade.finished
