class_name Ball

extends CharacterBody2D
## The ball, moves at a constant speed & reflects off any surface it hits
## uses CharacterBody2D rather than RigidBody2D so we control the exact velocity vector

## fires when the ball leaves the paddle after being aimed, so twin balls can go with it
signal fired

## ball speed in pixels per s, can tweak in inspector
@export var speed: float = 300.0

## how big the ball starts out (1 = sprite size). chest Big ball upgrades stack on top
@export var base_size: float = 1.0

## how much damage the ball deals to enemies
@export var damage: int = 1

## how far from straight-up (in degrees) the ball is sent when it hits the very edge of the paddle
@export var max_bounce_angle: float = 60.0

## seconds you get to aim the arrow before the ball fires on its own
@export var aim_time: float = 4.0

## how far either side of straight ahead the arrow can swing, in degrees
@export var max_aim_angle: float = 60.0

## how fast the arrow swings while a direction is held, in degrees per s
@export var aim_turn_speed: float = 120.0

## how far in front of the ball's centre the arrow sits, in px
@export var arrow_distance: float = 11.0
## how wide the aim arrow is, side to side (1 = the art's full width)
@export var arrow_width: float = 0.55

## how much bigger the ball's sprite swells when it gets a chest upgrade, and
## how long it takes to settle back (s)
@export var upgrade_pulse_size: float = 1.8
@export var upgrade_pulse_time: float = 0.45

## seconds the ball can spend stuck in a repeating bounce loop before it relaunches
@export var loop_timeout: float = 5.0

## aim assist: a ball bouncing off the paddle during play heads straight for
## an enemy or chest within this many degrees of its path. never touches the
## hand-aimed shot
@export var aim_assist_angle: float = 10.0

## straight ahead for the arrow: into the room, away from the paddle
var launch_direction := Vector2.UP

## the paddle, so it can hold still while you aim. the level sets it
var paddle: Player

# how far the arrow is swung away from launch_direction, in radians
var _aim_offset: float = 0.0

# where the level placed the ball, so we can put it back after a lost life
var _start_position: Vector2

# the velocity we'll take once the aim countdown runs out
var _launch_velocity := Vector2.ZERO

# seconds left before launch. 0 = already moving
var _aim_left: float = 0.0

# two bounces this close together (px) and this close in direction (dot) count as the same bounce
const LOOP_POS_TOLERANCE := 4.0
const LOOP_DIR_TOLERANCE := 0.995
# how many recent bounces we remember when looking for a repeat
const LOOP_HISTORY_SIZE := 32
# if everywhere the ball has been for loop_timeout fits in a strip this thin (px),
# it's ping-ponging between two walls or rattling in a corner
const LOOP_STRIP_WIDTH := 64.0
# how often (s) we sample the ball's position for the strip check
const TRACK_INTERVAL := 0.1
# seconds between the beeps while the aim arrow is showing
const BEEP_INTERVAL := 0.5

# seconds the ball has been moving since its last launch, used to timestamp bounces
var _move_time: float = 0.0
# recent non-paddle bounces as {pos, dir, time}. cleared whenever the paddle hits it
var _bounces: Array[Dictionary] = []
# when the current loop started (time of the first bounce it repeats), -1 = not looping
var _loop_start: float = -1.0
# where the ball was every TRACK_INTERVAL s, newest last, loop_timeout s worth
var _track := PackedVector2Array()
var _next_track_time: float = 0.0

@onready var _arrow: Sprite2D = $LaunchArrow

## runs when ball enters the scene
func _ready() -> void:
	# apply speed upgrades once, when the level spawns the ball
	speed *= RunState.ball_speed_mult
	scale *= RunState.ball_size_mult * base_size
	damage += RunState.ball_damage_bonus
	_apply_special_tint()
	# lets the death zone tell whether this was the last ball in play
	add_to_group("balls")
	_setup_trail()
	_arrow.scale.y = arrow_width
	_add_glow()
	_start_position = global_position
	launch()

## for levels that place the ball after it has spawned: moves it, remembers the
## spot for respawns and relaunches it toward the paddle
func set_start(pos: Vector2, direction: Vector2) -> void:
	_start_position = pos
	global_position = pos
	launch_direction = direction
	launch()

## like set_start but doesn't bring the ball to the paddle: just remembers
## where it should come back to if it's ever the last ball and gets lost.
## for extra balls out of chests
func set_respawn(pos: Vector2, direction: Vector2) -> void:
	_start_position = pos
	launch_direction = direction

## holds the ball still with the arrow showing so the player can aim it:
## the move keys swing the arrow and ui_accept (Space / Enter) fires. if
## nobody fires within aim_time it goes off on its own
func launch() -> void:
	# starts a little off straight ahead, so a shot nobody steers doesn't
	# just go straight out and straight back
	var side := 1.0 if randf() < 0.5 else -1.0
	_aim(deg_to_rad(randf_range(10.0, 30.0)) * side)

# stops the ball where it is and shows the arrow, swung offset radians away
# from launch_direction
func _aim(offset: float) -> void:
	_aim_offset = offset
	velocity = Vector2.ZERO
	_aim_left = aim_time
	_reset_loop_check()
	if paddle:
		# the move keys aim the arrow for now, so the paddle waits
		paddle.frozen = true
		# the ball sits on the paddle like an orb it's holding, wherever the
		# paddle is, and shoots straight out from it into the room
		var radius: float = $CollisionShape2D.shape.radius * scale.x
		var spot := paddle.hold_spot(radius)
		global_position = spot[0]
		launch_direction = spot[1]
	_arrow.show()
	_point_arrow()

# swings the arrow toward whichever move key is held
func _steer_arrow(delta: float) -> void:
	var input := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down"))
	# how much the keys push to the arrow's right. works whichever wall the
	# paddle is on: left/right aims on the top and bottom, up/down on the sides
	var turn := input.dot(launch_direction.rotated(PI / 2))
	var limit := deg_to_rad(max_aim_angle)
	_aim_offset = clampf(_aim_offset + turn * deg_to_rad(aim_turn_speed) * delta, -limit, limit)
	_point_arrow()

# lines the arrow (and the shot it shows) up with _aim_offset
func _point_arrow() -> void:
	var angle := launch_direction.angle() + _aim_offset
	_launch_velocity = Vector2.RIGHT.rotated(angle) * speed
	# the arrow art points right, so rotating it by the angle aims it
	_arrow.rotation = angle
	_update_arrow()

# sends the ball off the way the arrow points and lets the paddle move again
func _fire() -> void:
	_aim_left = 0.0
	_arrow.hide()
	velocity = _launch_velocity
	if paddle:
		paddle.frozen = false
	# higher beep: go!
	Sfx.play(&"aim_beep", 1.6)
	fired.emit()

## puts the ball back at its start and relaunches it (with the aim arrow first)
func respawn() -> void:
	global_position = _start_position
	_trail.clear_points()
	launch()

## sends the ball off from pos straight away in a random direction, no aim
## arrow. for balls breaking out of a chest. respawns still go wherever
## set_start put them
func release(pos: Vector2) -> void:
	global_position = pos
	_trail.clear_points()
	_aim_left = 0.0
	_arrow.hide()
	_reset_loop_check()
	velocity = Vector2.RIGHT.rotated(_random_angle()) * speed
	# chest balls never wait on the paddle, so make sure it isn't held up
	if paddle and not _anyone_aiming():
		paddle.frozen = false

# true if some ball (this one included) is sat on the paddle being aimed
func _anyone_aiming() -> bool:
	for ball: Ball in get_tree().get_nodes_in_group("balls"):
		if ball._aim_left > 0.0:
			return true
	return false

# runs 60x per s on physics clock. movement is here
func _physics_process(delta: float) -> void:
	# counting down on the physics clock means the pause menu freezes it too
	if _aim_left > 0.0:
		var before := _aim_left
		_aim_left -= delta
		_steer_arrow(delta)
		_trail.clear_points()
		# the first moment is skipped so the Enter that picked an upgrade or
		# pressed Play can't also fire the ball
		var fired := Input.is_action_just_pressed("ui_accept") and aim_time - _aim_left > 0.2
		if fired or _aim_left <= 0.0:
			_fire()
		# a beep as the arrow appears and every half second after
		elif before >= aim_time or floori(before / BEEP_INTERVAL) > floori(_aim_left / BEEP_INTERVAL):
			Sfx.play(&"aim_beep")
		return

	_move_time += delta
	_update_trail()
	if _is_stuck():
		_unstick()
		return
	if RunState.has_special("homing_ball"):
		_home(delta)

	# try to move. if hit something, return collision info null if not. delta converts px per s to px this frame
	var motion := velocity * delta
	# a few pierces a frame at most, so nothing odd can ever loop forever here
	for i in 4:
		var collision := move_and_collide(motion)
		if collision == null:
			return
		if not _hit(collision):
			return
		# smashed straight through it, so carry on with the rest of this frame's move
		motion = collision.get_remainder()

# Reacts to bumping into something. Returns true if the ball broke it and
# keeps going (pierce), false if it bounced.
func _hit(collision: KinematicCollision2D) -> bool:
	var collider := collision.get_collider()
	if collider is Player:
		# squeezed into the hole beside the paddle: pop it back into the room
		# first, so it can't get caught between the paddle and the wall
		global_position = collider.push_out(global_position, $CollisionShape2D.shape.radius * scale.x)
		velocity = _bounce_off_paddle(collider)
		# the player is steering it, so whatever it was doing isn't a loop
		_reset_loop_check()
		Sfx.play_tune(_spell)
		_volley()
		# a fresh shot: fire ball can burn through again
		_fire_pierces = 0
		return false

	# the boss's paddle aims its returns the same way ours does
	if collider.has_method("bounce_direction"):
		velocity = collider.bounce_direction(global_position, deg_to_rad(max_bounce_angle)) * speed
		Sfx.play_tune(_spell, -2.0)
		# lets the boss freeze, burn, poison or split off its paddle
		if collider.has_method("on_ball_hit"):
			collider.on_ball_hit(self)
		_volley()
		return false

	# take_damage returns true when that hit killed it (or broke a chest open).
	# then there's nothing left to bounce off, so fly on through
	if collider.has_method("take_damage"):
		var was_enemy: bool = collider.is_in_group("enemies")
		if collider.take_damage(damage):
			add_collision_exception_with(collider)
			if was_enemy and RunState.has_special("split_ball"):
				_split.call_deferred()
			return true
		if was_enemy:
			_apply_status(collider)
		# fire ball burns straight through enemies that survive the hit too,
		# FIRE_PIERCES of them per shot (1 more per Hotter fire level)
		if RunState.has_special("fire_ball") and was_enemy and _fire_pierces < FIRE_PIERCES + RunState.level_of("hotter_fire"):
			_fire_pierces += 1
			_pass_through(collider)
			return true

	# get_normal() is direction the suface faces. bounce() reflects our velocity off it
	velocity = velocity.bounce(collision.get_normal())
	_record_bounce()
	_special_wall(collider, collision)
	# enemies make their own hurt sound, so only play a note for plain bounces.
	# the skeleton's shield is wood, so it gets a thunk instead
	if collider.name == "Shield":
		Sfx.play(&"hit_shield", 1.0, 0.06)
	elif not collider.has_method("take_damage"):
		Sfx.play_tune(_spell, -5.0)
	return false

# The ball moves at a constant speed and reflects perfectly, so if it bounces
# off the same spot heading the same way as before, it's going to repeat that
# path forever. Also catches it rattling in a corner, where every bounce is in
# the same couple of spots.
func _record_bounce() -> void:
	var dir := velocity.normalized()
	var repeat_of := -1.0
	for b in _bounces:
		if b.pos.distance_to(global_position) <= LOOP_POS_TOLERANCE \
				and b.dir.dot(dir) >= LOOP_DIR_TOLERANCE:
			repeat_of = b.time
			break

	if repeat_of < 0.0:
		# a bounce we haven't seen before, so whatever loop we were in is broken
		_loop_start = -1.0
	elif _loop_start < 0.0:
		# the loop began back when the ball first made this bounce
		_loop_start = repeat_of

	_bounces.append({"pos": global_position, "dir": dir, "time": _move_time})
	if _bounces.size() > LOOP_HISTORY_SIZE:
		_bounces.pop_front()

# true once the ball has been looping, or going nowhere, for loop_timeout s
func _is_stuck() -> bool:
	if _loop_start >= 0.0 and _move_time - _loop_start >= loop_timeout:
		return true

	if _move_time < _next_track_time:
		return false
	_next_track_time += TRACK_INTERVAL
	_track.append(global_position)
	var samples := int(loop_timeout / TRACK_INTERVAL) + 1
	if _track.size() > samples:
		_track.remove_at(0)
	if _track.size() < samples:
		return false

	var area := Rect2(_track[0], Vector2.ZERO)
	for p in _track:
		area = area.expand(p)
	return minf(area.size.x, area.size.y) <= LOOP_STRIP_WIDTH

func _reset_loop_check() -> void:
	_bounces.clear()
	_loop_start = -1.0
	_move_time = 0.0
	_track.clear()
	_next_track_time = 0.0

# stuck in a loop too long. the only ball left comes back to the paddle for a
# fresh aimed shot (no life lost). an extra ball with others still in play
# just fires off somewhere new where it is
func _unstick() -> void:
	if get_tree().get_nodes_in_group("balls").size() > 1:
		_reset_loop_check()
		velocity = Vector2.RIGHT.rotated(_random_angle()) * speed
	else:
		respawn()

# any direction, but at least 10 degrees off horizontal and vertical:
# straight along an axis is the easiest way to end up in a loop
func _random_angle() -> float:
	var angle := randf() * TAU
	var off_axis := fposmod(angle, PI * 0.5)
	var margin := deg_to_rad(10.0)
	return angle + clampf(off_axis, margin, PI * 0.5 - margin) - off_axis

# nudges the arrow back and forth in whole pixels and blinks it just before launch
func _update_arrow() -> void:
	var dir := _launch_velocity.normalized()
	var bob := roundf(sin(_aim_left * TAU * 2.0))
	_arrow.position = (dir * (arrow_distance + bob)).round()
	# last half second: blink so the player knows it's about to go
	_arrow.visible = _aim_left > 0.5 or fmod(_aim_left, 0.16) > 0.08

# Breakout-style aiming: where the ball lands on the paddle picks the angle it leaves at.
# Centre sends it straight up, the edges send it out at max_bounce_angle.
func _bounce_off_paddle(hit_paddle: Player) -> Vector2:
	# the paddle can sit on any wall and bend round corners, so it works out
	# which way its face points where we hit it. it also adds a nudge the way
	# it's moving, then aim assist can pull it onto a target
	var dir := hit_paddle.bounce_direction(global_position, deg_to_rad(max_bounce_angle))
	return _assist_aim(dir) * speed

# Aim assist. Each pixel of paddle swings the shot about 3 degrees, finer than
# anyone can aim, so if a target is within aim_assist_angle of dir, head
# straight at the closest one (by angle) instead.
func _assist_aim(dir: Vector2) -> Vector2:
	var best := deg_to_rad(aim_assist_angle)
	var result := dir
	var targets := get_tree().get_nodes_in_group("enemies") \
		+ get_tree().get_nodes_in_group("upgrade_chests")
	for target: Node2D in targets:
		var to_target := target.global_position - global_position
		var off := absf(dir.angle_to(to_target))
		if off < best:
			best = off
			result = to_target.normalized()
	return result


## Chest boost: the ball grows by mult for duration seconds, then shrinks
## back. the hitbox grows with it
func boost_size(mult: float, duration: float) -> void:
	scale *= mult
	flash_upgrade()
	# false: the countdown stops while the game is paused
	await get_tree().create_timer(duration, false).timeout
	scale /= mult


## Chest boost: the ball moves at mult times its speed for duration seconds
func boost_speed(mult: float, duration: float) -> void:
	_scale_speed(mult)
	flash_upgrade()
	await get_tree().create_timer(duration, false).timeout
	_scale_speed(1.0 / mult)


# ---- rallies (boss room) ----

# how much faster than its normal speed the ball is from the current rally
var _rally := 1.0


# just bounced off a paddle (ours or a boss's): tell the level, which may
# speed the rally up
func _volley() -> void:
	var level := get_tree().current_scene
	if level and level.has_method("on_volley"):
		level.on_volley(self)


## speeds the ball up by step (0.05 = 5%) for this rally, never past cap
## times its normal speed
func rally_speed_up(step: float, cap: float) -> void:
	var next := minf(_rally * (1.0 + step), cap)
	if next > _rally:
		_scale_speed(next / _rally)
		_rally = next


## back to normal speed: someone got a ball past
func reset_rally() -> void:
	if _rally != 1.0:
		_scale_speed(1.0 / _rally)
		_rally = 1.0


# changes the speed, and whatever the ball is doing right now to match
func _scale_speed(mult: float) -> void:
	speed *= mult
	velocity *= mult
	_launch_velocity *= mult


## quick white flash and swell on the sprite, so it's clear something just
## happened to this ball (like popping out of a chest). only the sprite
## pulses, the hitbox stays put
func flash_upgrade() -> void:
	var sprite: Sprite2D = $Sprite2D
	sprite.scale = Vector2.ONE * upgrade_pulse_size
	sprite.modulate = Color(3.0, 3.0, 3.0)
	var tween := create_tween().set_parallel()
	tween.tween_property(sprite, "scale", Vector2.ONE, upgrade_pulse_time) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "modulate", _tint, upgrade_pulse_time)


# ---- special walls (mud and confusion tiles, see procedural_level.gd) ----

## while mud has slowed it, how much slower it goes and for how long (s)
const MUD_SLOW := 0.6
const MUD_TIME := 2.5

var _muddy := false


# just bounced off a wall: if it was a special one, do its thing
func _special_wall(collider: Object, collision: KinematicCollision2D) -> void:
	var level := get_tree().current_scene
	if not collider is TileMapLayer or not level.has_method("wall_type_at"):
		return
	var normal := collision.get_normal()
	match level.wall_type_at(collision.get_position() - normal * 4.0):
		"mud":
			Fx.burst(get_parent(), global_position, Color(0.55, 0.36, 0.18), 8, 50.0)
			Sfx.play(&"ball_hit", 0.6, 0.05)
			if not _muddy:
				_muddy = true
				await boost_speed(MUD_SLOW, MUD_TIME)
				_muddy = false
		"confusion":
			# any direction back into the room, at least 15 degrees off the wall
			var angle := randf_range(-75.0, 75.0)
			velocity = normal.rotated(deg_to_rad(angle)) * speed
			Fx.burst(get_parent(), global_position, Color(0.8, 0.45, 1.0), 10)
			flash_upgrade()
			Sfx.play(&"aim_beep", 0.7)


# ---- special balls (picked after a boss fight, see RunState.SPECIAL_BALLS) ----

## colour the ball takes for each special ball. the last one picked wins
const SPECIAL_TINTS := {
	"fire_ball": Color(1.0, 0.55, 0.3),
	"split_ball": Color(0.55, 0.9, 1.0),
	"homing_ball": Color(0.85, 0.6, 1.0),
	"poison_ball": Color(0.55, 1.0, 0.45),
	"freeze_ball": Color(0.6, 0.95, 1.0),
}
## special balls with their own sprite: which sheet and which 16x16 cell of it.
## the sprite brings its own colours, so it isn't tinted (the trail still is)
const SPECIAL_ART := {
	"fire_ball": [preload("res://assets/sprites/spritesheet_base.png"), 14],
	"homing_ball": [preload("res://assets/sprites/spritesheet_base2.png"), 0],
	"poison_ball": [preload("res://assets/sprites/spritesheet_base2.png"), 1],
	"freeze_ball": [preload("res://assets/sprites/spritesheet_base2.png"), 2],
}
## most balls split ball can make, so the screen doesn't flood (1 more per
## Bigger split level, since each split makes more)
const MAX_SPLIT_BALLS := 5
## homing: how fast it turns toward an enemy (degrees per s), and how far off
## its path (degrees) an enemy can be and still pull it. each Sharper homing
## level adds the _STEP amounts
const HOMING_TURN := 70.0
const HOMING_CONE := 75.0
const HOMING_TURN_STEP := 35.0
const HOMING_CONE_STEP := 15.0
## fire ball: how many enemies that survive the hit it burns through per shot
## (between paddle hits) before it bounces off one
const FIRE_PIERCES := 2

var _fire_pierces := 0

# what colour the sprite rests at, so flashes fade back to it
var _tint := Color.WHITE
# colour of the trail, the same as the tint unless the sprite brings its own colours
var _trail_tint := Color.WHITE
## which spell note the ball plays as it bounces (see Sfx.play_tune)
var _spell: StringName = &"spell_arcane"


func _apply_special_tint() -> void:
	for id: String in RunState.specials:
		_tint = SPECIAL_TINTS.get(id, _tint)
		# the last special picked is also the spell its bounces sound like
		if SPECIAL_TINTS.has(id):
			_spell = StringName("spell_" + id.trim_suffix("_ball"))
	_trail_tint = _tint
	# the last special picked that has its own sprite shows that sprite, untinted
	var sprite: Sprite2D = $Sprite2D
	for id: String in RunState.specials:
		if SPECIAL_ART.has(id):
			sprite.texture = SPECIAL_ART[id][0]
			sprite.frame = SPECIAL_ART[id][1]
			_tint = Color.WHITE
	sprite.modulate = _tint


# freeze ball, poison ball and fire ball: put their effect on an enemy the ball just hit
func _apply_status(enemy: Node) -> void:
	if RunState.has_special("freeze_ball") and enemy.has_method("freeze"):
		enemy.freeze()
	if RunState.has_special("poison_ball") and enemy.has_method("poison"):
		enemy.poison()
	if RunState.has_special("fire_ball") and enemy.has_method("burn"):
		enemy.burn()


# fire ball: ignore this enemy for a moment so the ball carries on through it,
# then it can be hit again on the next pass
func _pass_through(body: Node) -> void:
	add_collision_exception_with(body)
	await get_tree().create_timer(0.25, false).timeout
	if is_instance_valid(body):
		remove_collision_exception_with(body)


## split ball, from outside (the boss's paddles): split once this physics step is done
func split_off() -> void:
	_split.call_deferred()


# split ball: a kill sends a copy of this ball off at an angle
func _split() -> void:
	var level := RunState.level_of("bigger_split")
	# 1 copy, and 1 more per Bigger split level, fanned out either side
	var copies := 1 + level
	var angles := [35.0, -35.0, 60.0, -60.0]
	var side := 1.0 if randf() < 0.5 else -1.0
	for i in copies:
		if get_tree().get_nodes_in_group("balls").size() >= MAX_SPLIT_BALLS + level:
			return
		var copy: Ball = load(scene_file_path).instantiate()
		get_parent().add_child(copy)
		# paddle set after it's in the tree, so its own first launch can't grab it
		copy.paddle = paddle
		copy.set_respawn(_start_position, launch_direction)
		copy.release(global_position)
		copy.velocity = velocity.rotated(deg_to_rad(side * angles[i % angles.size()]))
		copy.flash_upgrade()
	velocity = velocity.rotated(deg_to_rad(-15.0))


# homing ball: bends the path a little toward the nearest enemy ahead of it
func _home(delta: float) -> void:
	# Sharper homing: turns harder and pulls from a wider angle each level
	var sharp := RunState.level_of("sharper_homing")
	var cone := HOMING_CONE + HOMING_CONE_STEP * sharp
	var best: Node2D = null
	var best_dist := INF
	for enemy: Node2D in get_tree().get_nodes_in_group("enemies"):
		var to_enemy := enemy.global_position - global_position
		if absf(rad_to_deg(velocity.angle_to(to_enemy))) > cone:
			continue
		if to_enemy.length() < best_dist:
			best_dist = to_enemy.length()
			best = enemy
	var goal: Vector2
	if best:
		goal = best.global_position
	else:
		# no enemy ahead: a boss room points it at the gap in the boss's guard
		var level := get_tree().current_scene
		if level == null or not level.has_method("homing_point"):
			return
		goal = level.homing_point()
		if absf(rad_to_deg(velocity.angle_to(goal - global_position))) > cone:
			return
	var turn := velocity.angle_to(goal - global_position)
	var step := deg_to_rad(HOMING_TURN + HOMING_TURN_STEP * sharp) * delta
	velocity = velocity.rotated(clampf(turn, -step, step))


# ---- trail ----

## how many frames of trail the ball leaves behind it
@export var trail_length: int = 9
## how see-through the trail is where it meets the ball (special balls glow more)
@export var trail_alpha: float = 0.35
@export var special_trail_alpha: float = 0.75

# lives in the level next to the ball, so it stays put while the ball moves
var _trail := Line2D.new()


func _setup_trail() -> void:
	var radius: float = $CollisionShape2D.shape.radius * scale.x
	_trail.width = radius * 2.0
	# thin at the tail, full width at the ball
	var taper := Curve.new()
	taper.add_point(Vector2(0, 0.1))
	taper.add_point(Vector2(1, 1))
	_trail.width_curve = taper
	_trail.joint_mode = Line2D.LINE_JOINT_ROUND
	_trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	var alpha := special_trail_alpha if not RunState.specials.is_empty() else trail_alpha
	var fade := Gradient.new()
	fade.set_color(0, Color(_trail_tint, 0.0))
	fade.set_color(1, Color(_trail_tint, alpha))
	_trail.gradient = fade
	_attach_trail.call_deferred()


func _attach_trail() -> void:
	if not is_inside_tree():
		return
	get_parent().add_child(_trail)
	# just before the ball so it draws underneath
	get_parent().move_child(_trail, get_index())


# one new point a frame where the ball is now, oldest dropped off the end
func _update_trail() -> void:
	if not _trail.is_inside_tree():
		return
	_trail.add_point(_trail.to_local(global_position))
	while _trail.get_point_count() > trail_length:
		_trail.remove_point(0)


func _exit_tree() -> void:
	# the trail isn't our child, so take it with us
	if is_instance_valid(_trail):
		_trail.queue_free()


# ---- glow: a soft light round the ball in its own colour, like a small torch ----

## how bright the glow round the ball is (0 = none)
@export var glow_strength: float = 0.22
## how wide the glow is, px across (the torches' are 48)
@export var glow_size: float = 22.0

static var _glow_tex: GradientTexture2D


func _add_glow() -> void:
	if glow_strength <= 0.0:
		return
	if _glow_tex == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color.WHITE)
		gradient.set_color(1, Color(1, 1, 1, 0))
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = gradient
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(0.5, 0.0)
		_glow_tex.width = 48
		_glow_tex.height = 48
	var glow := Sprite2D.new()
	glow.name = "Glow"
	glow.texture = _glow_tex
	glow.scale = Vector2.ONE * glow_size / 48.0
	# the same colour as the trail: warm white, or the special ball's colour
	var color := _trail_tint if _trail_tint != Color.WHITE else Color(1.0, 0.85, 0.6)
	glow.modulate = Color(color, glow_strength)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.show_behind_parent = true
	add_child(glow)
