extends Node2D
## Base for every boss. A boss owns one or more BossPaddles guarding the top of
## the boss room and a pool of health. Getting a ball past the paddles costs it
## that ball's damage (so Power ball counts), and the special balls work on it
## too: freeze stops the paddle it hit, fire and poison hurt it over time,
## split splits the ball off its paddle, homing curves toward the open goal.
## Each boss (slime_boss.gd, summoner_boss.gd) extends this with its own art
## and tricks.

## fires whenever health changes, so the boss bar can redraw
signal health_changed(health: int, max_health: int)
## fires once, when the last of its health is gone
signal defeated

## name on the boss bar
@export var display_name: String = "Boss"
## total damage it takes to beat
@export var max_health: int = 9
## court interior (tiles) the boss room builds for this boss. the screen fits
## 30x16 walls included, so stay under 28x14
@export var court_size := Vector2i(16, 12)
## the boss room plays this instead of the normal level music
@export var music: AudioStream
## Sfx sound when a ball gets past it
@export var hurt_sound: StringName = &"boss_hurt"
## colour of the light inside the court (the normal levels' torchlight is warm)
@export var room_tint := Color(1.0, 0.8, 0.55)

@export_group("Paddle AI")
## px per s each paddle slides, and how much faster per point of damage taken
@export var paddle_speed: float = 70.0
@export var speed_per_damage: float = 4.0
## px off the ball's centre a paddle lines up on (rolled per ball)
@export var aim_error: float = 20.0
## s a paddle takes to react to a new ball coming its way
@export var reaction_time: float = 0.18

@export_group("Special balls")
## freeze ball: how long a paddle it hits stays frozen
@export var freeze_time: float = 1.5
## fire ball: a goal sets it alight. damage the burn does, the delay before it lands, and how long
## before the boss can be set alight again
@export var burn_damage: int = 1
@export var burn_delay: float = 0.8
@export var burn_cooldown: float = 4.0
## poison ball: a goal poisons it. ticks of 1 damage, the gap between them, and how long before
## it can be poisoned again (counted from when the poison went on)
@export var poison_ticks: int = 2
@export var poison_gap: float = 1.2
@export var poison_cooldown: float = 7.0
## split ball: a ball returned by a boss paddle splits only while fewer than
## this many balls are in play
@export var max_split_balls: int = 3

const BURN_COLOR := Color(1.0, 0.55, 0.15)
const POISON_COLOR := Color(0.55, 1.0, 0.45)
const ICE_COLOR := Color(0.6, 0.9, 1.0)

var health: int
## every paddle the boss has right now
var paddles: Array[BossPaddle] = []

## the court interior and the y its paddles slide along, set by setup()
var court: Rect2
var lane_y: float

var _burn_ready := 0.0
var _poison_ready := 0.0
var _clock := 0.0


## Called by the boss room once the court is built, before the fight starts.
## Bosses override _start() to make their paddles.
func setup(court_rect: Rect2, lane: float) -> void:
	court = court_rect
	lane_y = lane
	health = max_health
	_start()


func _start() -> void:
	pass


## Dresses the boss room: props (a Node2D drawn over the walls and floor but
## under the balls, paddles and enemies) gets the decorations. Bosses
## override this with their own theme
func decorate(_props: Node2D) -> void:
	pass


## Makes a paddle at x with a hitbox of size, using the boss's AI settings.
## The caller gives it its art.
func add_paddle(x: float, size: Vector2) -> BossPaddle:
	var paddle := BossPaddle.new()
	paddle.speed = paddle_speed + speed_per_damage * (max_health - health)
	paddle.aim_error = aim_error
	paddle.reaction_time = reaction_time
	add_child(paddle)
	paddle.global_position = Vector2(x, lane_y)
	paddle.set_size(size)
	paddle.set_lane(court.position.x, court.end.x)
	paddles.append(paddle)
	return paddle


func remove_paddle(paddle: BossPaddle) -> void:
	paddles.erase(paddle)
	paddle.queue_free()


func _physics_process(delta: float) -> void:
	_clock += delta
	_assign_targets()
	_keep_apart()


# Each ball heading up gets the nearest free paddle sent after it, soonest
# ball first. Paddles with no ball wander.
func _assign_targets() -> void:
	var incoming: Array = []
	for ball: Ball in get_tree().get_nodes_in_group("balls"):
		var gap := ball.global_position.y - lane_y
		if ball.velocity.y < 0.0 and gap > 0.0:
			incoming.append([gap / -ball.velocity.y, ball])
	incoming.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])

	var free: Array[BossPaddle] = []
	for p in paddles:
		p.target = null
		if not p.frozen:
			free.append(p)
	for pair: Array in incoming:
		if free.is_empty():
			break
		var ball: Ball = pair[1]
		var best: BossPaddle = free[0]
		for p in free:
			if absf(p.global_position.x - ball.global_position.x) \
					< absf(best.global_position.x - ball.global_position.x):
				best = p
		best.target = ball
		free.erase(best)


# paddles never overlap: neighbours push apart, staying in the lane. each
# also gets its own share of the lane to wander in, left to right
func _keep_apart() -> void:
	var sorted := paddles.duplicate()
	sorted.sort_custom(func(a: BossPaddle, b: BossPaddle) -> bool:
		return a.global_position.x < b.global_position.x)
	var share := court.size.x / maxi(sorted.size(), 1)
	for i in sorted.size():
		sorted[i].wander_min = court.position.x + share * i
		sorted[i].wander_max = court.position.x + share * (i + 1)
	for i in range(1, sorted.size()):
		var left: BossPaddle = sorted[i - 1]
		var right: BossPaddle = sorted[i]
		var overlap := (left.global_position.x + left.half_width + 1.0) \
			- (right.global_position.x - right.half_width)
		if overlap > 0.0:
			left.global_position.x = maxf(left.global_position.x - overlap / 2, left.lane_min())
			right.global_position.x = minf(right.global_position.x + overlap / 2, right.lane_max())


## called by the boss room when a ball gets past the paddles
func take_goal(ball: Ball) -> void:
	take_damage(ball.damage)
	if health > 0:
		_goal_status()


## Takes amount off the boss's health; every paddle flashes and speeds up.
## Bosses react to the new health in _on_damaged()
func take_damage(amount: int) -> void:
	if health <= 0:
		return
	health = maxi(health - amount, 0)
	health_changed.emit(health, max_health)
	for p in paddles:
		p.speed += speed_per_damage * amount
		p.flash()
	if health <= 0:
		set_physics_process(false)
		for p in paddles:
			p.target = null
			p.set_physics_process(false)
		_on_defeated_fx()
		defeated.emit()
	else:
		_on_damaged(amount)


## bosses react to losing health here (split, summon...)
func _on_damaged(_amount: int) -> void:
	pass


## bosses show their own death here, just before defeated fires
func _on_defeated_fx() -> void:
	pass


## A ball just bounced off one of our paddles: freeze ball stops that paddle,
## split ball splits off it
func on_paddle_hit(paddle: BossPaddle, ball: Ball) -> void:
	if health <= 0:
		return
	if RunState.has_special("freeze_ball"):
		Fx.burst(get_parent(), paddle.global_position, ICE_COLOR, 10, 50.0, Vector2(paddle.half_width, 3))
		paddle.freeze(freeze_time + 0.5 * RunState.level_of("deep_freeze"))
	# every return would split otherwise, so the boss lets fewer balls build up
	if RunState.has_special("split_ball") and get_tree().get_nodes_in_group("balls").size() < max_split_balls:
		ball.split_off()


# fire and poison go on with a goal rather than a paddle hit, so they add to
# what you score instead of wearing the boss down while you just rally
func _goal_status() -> void:
	if RunState.has_special("fire_ball") and _clock >= _burn_ready:
		_burn_ready = _clock + burn_cooldown
		_burn()
	if RunState.has_special("poison_ball") and _clock >= _poison_ready:
		_poison_ready = _clock + poison_cooldown
		_poison()


# timers are connected to methods rather than awaited, so a boss freed by a
# scene change mid-burn just never gets the callback
func _burn() -> void:
	_status_fx(BURN_COLOR)
	get_tree().create_timer(burn_delay, false).timeout.connect(_burn_tick)


func _burn_tick() -> void:
	if health <= 0:
		return
	_tick_fx(BURN_COLOR)
	take_damage(burn_damage + RunState.level_of("hotter_fire"))


func _poison() -> void:
	_status_fx(POISON_COLOR)
	get_tree().create_timer(poison_gap, false).timeout.connect(_poison_tick.bind(poison_ticks + RunState.level_of("stronger_poison")))


func _poison_tick(left: int) -> void:
	if health <= 0 or left <= 0:
		return
	_tick_fx(POISON_COLOR)
	take_damage(1)
	if left > 1:
		get_tree().create_timer(poison_gap, false).timeout.connect(_poison_tick.bind(left - 1))


# bits off every paddle as a burn or poison takes hold
func _status_fx(color: Color) -> void:
	for p in paddles:
		Fx.burst(get_parent(), p.global_position, color, 10, 50.0, Vector2(p.half_width, 3))


# bits off every paddle and a softer hurt sound, for damage over time
func _tick_fx(color: Color) -> void:
	Sfx.play(&"boss_hurt", 1.3, 0.05)
	for p in paddles:
		Fx.burst(get_parent(), p.global_position, color, 8, 40.0, Vector2(p.half_width, 3))


## Homing ball aims here: the middle of the widest gap between the paddles
## (or the walls) along the goal line
func homing_point() -> Vector2:
	var edges: Array = [[court.position.x, court.position.x]]
	var sorted := paddles.duplicate()
	sorted.sort_custom(func(a: BossPaddle, b: BossPaddle) -> bool:
		return a.global_position.x < b.global_position.x)
	for p: BossPaddle in sorted:
		edges.append([p.global_position.x - p.half_width, p.global_position.x + p.half_width])
	edges.append([court.end.x, court.end.x])
	var best_x := court.get_center().x
	var best_gap := -1.0
	for i in range(1, edges.size()):
		var gap: float = edges[i][0] - edges[i - 1][1]
		if gap > best_gap:
			best_gap = gap
			best_x = (edges[i][0] + edges[i - 1][1]) / 2
	return Vector2(best_x, lane_y - 12.0)
