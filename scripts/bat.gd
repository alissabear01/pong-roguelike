extends "res://scripts/enemy.gd"
## Flies about the room instead of staying by where it spawned: every so often
## it picks a new spot anywhere in move_bounds and swoops over to it, bobbing
## up and down as it flaps. Only takes one hit, but it's hard to pin down.

## seconds each swoop takes, and the pause between swoops (rolled between these)
@export var swoop_time: float = 1.4
@export var rest_time := Vector2(0.3, 1.0)
## farthest a single swoop goes, in px, so it doesn't zip across the whole room
@export var max_swoop: float = 80.0
## px it bobs up and down, and bobs per second
@export var bob_height: float = 2.0
@export var bob_speed: float = 3.0
## wing flaps per second (frames of bat-Sheet.png shown per second)
@export var flap_fps: float = 10.0

const SHEET := preload("res://assets/sprites/bat-Sheet.png")
const FRAMES := 6

var _clock := 0.0


func _ready() -> void:
	super._ready()
	hurt_sound = &"hit_bat"
	# Alissa's bat art, in place of the old purple placeholder
	sprite.texture = SHEET
	sprite.hframes = FRAMES
	sprite.vframes = 1
	sprite.frame = 0
	sprite.self_modulate = Color.WHITE
	sprite.scale = Vector2.ONE
	_clock = randf() * TAU
	if move_bounds.has_area():
		_swoop.call_deferred()


func _process(delta: float) -> void:
	# the bob is only on the sprite, so the hitbox follows the real path
	_clock += delta
	sprite.position.y = roundf(sin(_clock * bob_speed * TAU / 2.0) * bob_height)
	sprite.frame = int(_clock * flap_fps) % FRAMES


func _swoop() -> void:
	if not is_inside_tree():
		return
	var target := _pick_spot()
	sprite.flip_h = target.x > position.x
	var tween := create_tween()
	# move with the physics step so the ball sees where we really are
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(self, "position", target, swoop_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_interval(randf_range(rest_time.x, rest_time.y))
	tween.tween_callback(_swoop)


# somewhere in move_bounds the whole body fits, within max_swoop of here
func _pick_spot() -> Vector2:
	for attempt in 12:
		var spot := position + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(max_swoop * 0.4, max_swoop)
		if _fits_at(spot):
			return spot
	return home


## a puff of purple bits instead of a particle scene of its own (for now)
func die() -> void:
	Fx.burst(get_parent(), global_position, Color(0.8, 0.45, 1.0), 14, 90.0)
	super.die()
