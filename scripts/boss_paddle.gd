class_name BossPaddle
extends StaticBody2D
## One AI paddle belonging to a boss (boss.gd). It slides along the boss's
## lane at the top of the court after whichever ball its boss tells it to
## chase, and wanders about on its own when it has nothing to chase. A boss
## can have several of these (the slime splits into more and more).
## Built in code, no scene: the boss gives it its art and size.

## px per s it slides when chasing a ball
var speed: float = 70.0
## it lines up this many px (at most) off the ball's centre, rerolled for each
## new ball, so its returns come back at an angle and it sometimes whiffs
var aim_error: float = 20.0
## seconds it takes to notice a new ball heading its way before it moves
var reaction_time: float = 0.18
## fraction of speed it uses while wandering with nothing to chase
var wander_speed: float = 0.45
## seconds between picking new spots to wander to (rolled between these)
var wander_gap := Vector2(0.6, 1.5)

## the ball the boss wants this paddle to go after, or null
var target: Ball
## the stretch of lane (global x) it wanders in when there's nothing to
## chase. the boss shares the lane out so its paddles spread apart
var wander_min := -INF
var wander_max := INF
## half the hitbox width, for the ball's bounce maths
var half_width: float
## true while freeze ball has it stuck in place
var frozen := false

var sprite := Sprite2D.new()
var collision := CollisionShape2D.new()

# the x range its centre can slide over
var _min_x := -INF
var _max_x := INF
var _offset := 0.0
var _chasing: Ball
var _react_left := 0.0
var _wander_x := 0.0
var _wander_left := 0.0
# counts freezes so an old thaw timer can't end a newer freeze
var _freeze_count := 0
# what the sprite rests at, so flashes fade back to it
var _tint := Color.WHITE


func _init() -> void:
	collision_layer = 1
	collision_mask = 0
	collision.shape = RectangleShape2D.new()
	add_child(collision)
	add_child(sprite)


## size of the hitbox (the art is set separately by the boss)
func set_size(size: Vector2) -> void:
	collision.shape.size = size
	half_width = size.x / 2


## keeps its centre between min_x and max_x (global x)
func set_lane(min_x: float, max_x: float) -> void:
	_min_x = min_x + half_width
	_max_x = max_x - half_width
	_wander_x = clampf(global_position.x, _min_x, _max_x)


func lane_min() -> float:
	return _min_x


func lane_max() -> float:
	return _max_x


func _physics_process(delta: float) -> void:
	if frozen:
		return

	if target != _chasing:
		_chasing = target
		_offset = randf_range(-aim_error, aim_error)
		_react_left = reaction_time if target else 0.0

	var goal_x: float
	var pace := speed
	if _chasing and is_instance_valid(_chasing):
		if _react_left > 0.0:
			_react_left -= delta
			return
		goal_x = _chasing.global_position.x + _offset
	else:
		# nothing to chase: amble to a new spot every so often, like a slime
		_wander_left -= delta
		if _wander_left <= 0.0:
			_wander_left = randf_range(wander_gap.x, wander_gap.y)
			var lo := clampf(wander_min, _min_x, _max_x)
			var hi := clampf(wander_max, _min_x, _max_x)
			_wander_x = randf_range(minf(lo, hi), maxf(lo, hi))
		goal_x = _wander_x
		pace = speed * wander_speed

	goal_x = clampf(goal_x, _min_x, _max_x)
	global_position.x = move_toward(global_position.x, goal_x, pace * delta)


## Same rule as the player's paddle, facing down: straight back in the
## middle, out at max_angle (radians) at the ends.
func bounce_direction(point: Vector2, max_angle: float) -> Vector2:
	var offset := clampf((point.x - global_position.x) / half_width, -1.0, 1.0)
	var angle := max_angle * offset
	return Vector2(sin(angle), cos(angle))


## the ball calls this after bouncing off us, so the boss can apply the
## special balls (freeze, fire, poison, split)
func on_ball_hit(ball: Ball) -> void:
	var boss := get_parent()
	if boss and boss.has_method("on_paddle_hit"):
		boss.on_paddle_hit(self, ball)


## Stops dead for time seconds, tinted icy (or not, for a plain stun)
func freeze(time: float, icy := true) -> void:
	_freeze_count += 1
	frozen = true
	if icy:
		sprite.self_modulate = Color(0.65, 0.9, 1.4)
	get_tree().create_timer(time, false).timeout.connect(_thaw.bind(_freeze_count))


func _thaw(count: int) -> void:
	if count != _freeze_count:
		return
	frozen = false
	sprite.self_modulate = _tint


## flash white and shudder, for a hit. the art lines up through sprite.offset,
## so the shudder always settles back to position zero
func flash() -> void:
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	var tween := create_tween()
	_flash_tween = tween
	sprite.modulate = Color(3, 3, 3)
	tween.tween_property(sprite, "modulate", Color.WHITE, 0.2)
	for i in 4:
		tween.parallel().tween_property(sprite, "position",
			Vector2(randf_range(-2, 2), randf_range(-1, 1)).round(), 0.03).set_delay(i * 0.03)
	tween.tween_property(sprite, "position", Vector2.ZERO, 0.03)


var _flash_tween: Tween


## the tint the sprite rests at (freeze tints over it, then puts it back)
func set_tint(c: Color) -> void:
	_tint = c
	if not frozen:
		sprite.self_modulate = c
