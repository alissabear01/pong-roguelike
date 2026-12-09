extends Node2D
## The boss room: a pong court. Our paddle guards the bottom, the boss's paddle
## guards the top, walls down both sides. Get a ball past the boss to hurt it;
## a ball past us works like any level (only the last ball costs a life).
## Chests keep turning up in the middle and let out extra balls.

const TILE_SIZE := 16
const WALL_SOURCE := 0
const WALL_ATLAS := Vector2i(0, 0)

## the bosses in order: the first zone's boss (level 5), then the second's
## (level 10). the boss sets the court size
@export var boss_scenes: Array[PackedScene] = []
## longest any ball waits with its aim arrow out here (respawns, unsticks), s
@export var max_aim_time: float = 2.0
## each paddle hit (ours or the boss's) speeds the rally up this much (0.04 =
## 4%), up to rally_max times normal speed. resets when a ball gets past
@export var rally_step: float = 0.04
@export var rally_max: float = 1.6

## chest that turns up in the middle of the court; breaking it lets out a ball
@export var chest_scene: PackedScene
## coins the boss drops when it's beaten
@export var boss_coins: int = 10
## the ball scene, for the extra balls that come out of chests
@export var ball_scene: PackedScene
## seconds after the fight starts, or after the last chest broke, before a new
## chest turns up. only one at a time
@export var chest_interval: float = 5.0
## how far from dead centre (px) a chest can land
@export var chest_spread := Vector2(56, 20)

@onready var walls: TileMapLayer = $Walls
@onready var ball: Ball = $Ball
@onready var player: Player = $Player
@onready var death_zone: Area2D = $DeathZone
@onready var goal: Area2D = $BossGoal
@onready var camera: Camera2D = $Camera2D
@onready var bar_fill: ColorRect = $BossBar/Bar/Fill
@onready var bar_title: Label = $BossBar/Title
@onready var music: AudioStreamPlayer = $BackgroundMusic

## the boss of this fight (a boss.gd), made from boss_scenes
var boss: Node2D
var court_size := Vector2i(16, 12)
var _court: Rect2
# where every ball respawns, above our paddle
var _ball_start: Vector2
var _chest_timer := Timer.new()


func _ready() -> void:
	Hud.show()
	RunState.start_level()
	LevelTheme.apply(self)
	boss = _pick_boss().instantiate()
	court_size = boss.court_size
	_court = _build_walls()
	camera.position = _court.get_center()

	# our paddle slides along the open bottom row, the boss along the top
	var bottom_y := _court.end.y + TILE_SIZE / 2.0
	var top_y := _court.position.y - TILE_SIZE / 2.0
	var outs: Array[Vector2] = [Vector2.DOWN]
	player.set_track(PackedVector2Array([
		Vector2(_court.position.x, bottom_y), Vector2(_court.end.x, bottom_y)]), outs, 0)
	add_child(boss)
	boss.setup(_court, top_y)
	_dress_room()
	if boss.music:
		music.stream = boss.music
		music.play()
	bar_title.text = boss.display_name
	boss.health_changed.connect(_on_boss_health_changed)
	boss.defeated.connect(_on_boss_defeated)

	_ball_start = player.position + Vector2.UP * (TILE_SIZE / 2.0 + 56)
	# every ball here, now or later (chests, splits, twins), aims for 2s at most
	ball.aim_time = minf(ball.aim_time, max_aim_time)
	child_entered_tree.connect(_on_child_entered)
	# a ball past either end ends the rally
	death_zone.body_entered.connect(_end_rally)
	# the ball sits on our paddle and gets aimed up the court, same as a normal level
	ball.paddle = player
	ball.set_start(_ball_start, Vector2.UP)

	# a strip past each open end: ours costs balls, the boss's costs it health
	_place_strip(death_zone, bottom_y + TILE_SIZE / 2.0, 1.0)
	_place_strip(goal, top_y - TILE_SIZE / 2.0, -1.0)
	goal.body_entered.connect(_on_goal)

	_chest_timer.one_shot = true
	_chest_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_chest_timer.timeout.connect(_spawn_chest)
	add_child(_chest_timer)
	_chest_timer.start(chest_interval)
	_spawn_twin_balls()


## Walls down both sides of the court, plus one cell at each corner of the
## top and bottom rows so the paddles' lanes have ends. Returns the interior.
func _build_walls() -> Rect2:
	var origin := -court_size / 2
	for y in range(origin.y - 1, origin.y + court_size.y + 1):
		walls.set_cell(Vector2i(origin.x - 1, y), WALL_SOURCE, WALL_ATLAS)
		walls.set_cell(Vector2i(origin.x + court_size.x, y), WALL_SOURCE, WALL_ATLAS)
	return Rect2(Vector2(origin * TILE_SIZE), Vector2(court_size * TILE_SIZE))


# lays a wide strip on area just past edge_y, on the side side points to (1 below, -1 above)
func _place_strip(area: Area2D, edge_y: float, side: float) -> void:
	var collision: CollisionShape2D = area.get_node("CollisionShape2D")
	var shape := RectangleShape2D.new()
	shape.size = Vector2(4000, 200)
	collision.shape = shape
	collision.position = Vector2(_court.get_center().x, edge_y + side * shape.size.y / 2)


func _on_goal(body: Node2D) -> void:
	if not body is Ball:
		return
	Sfx.play(boss.hurt_sound)
	Fx.shake(get_tree(), 3.0, 0.3)
	# the ball's own damage, so Power ball hits the boss harder
	boss.take_goal(body)
	_end_rally(body)

	# like losing a ball on our side, minus the life: extra balls just vanish,
	# the last one comes back to our paddle
	body.remove_from_group("balls")
	if get_tree().get_nodes_in_group("balls").is_empty():
		body.add_to_group("balls")
		body.respawn()
	else:
		body.queue_free()


func _on_boss_health_changed(health: int, max_health: int) -> void:
	var tween := create_tween()
	tween.tween_property(bar_fill, "anchor_right", float(health) / max_health, 0.25) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _on_boss_defeated() -> void:
	Sfx.play(&"boss_defeated")
	Fx.shake(get_tree(), 6.0, 0.6)
	# from where its paddles were guarding, at the top of the court
	Hud.drop_coins(Vector2(_court.get_center().x, boss.lane_y + 12.0), boss_coins)
	LevelManager.level_cleared("Boss defeated")


## Puts a chest near the middle of the court, unless a ball is right there.
func _spawn_chest() -> void:
	if chest_scene == null:
		return
	for attempt in 16:
		var pos := _court.get_center() + Vector2(
			randf_range(-chest_spread.x, chest_spread.x),
			randf_range(-chest_spread.y, chest_spread.y))
		var clear := true
		# clear of balls, and of the summoner's minions
		for b: Node2D in get_tree().get_nodes_in_group("balls") + get_tree().get_nodes_in_group("enemies"):
			if pos.distance_to(b.global_position) < 24.0:
				clear = false
				break
		if not clear:
			continue
		var chest := chest_scene.instantiate()
		chest.position = pos
		# deferred: the chest breaks in the middle of a ball's physics step
		chest.ball_released.connect(_on_chest_broken, CONNECT_DEFERRED)
		add_child(chest)
		return
	# a ball is sitting in the middle, try again shortly
	_chest_timer.start(1.0)


func _on_chest_broken(pos: Vector2) -> void:
	# usually another ball, sometimes a short boost (see chest_rewards.gd)
	var reward := ChestRewards.roll()
	_popup(reward.text, pos)
	if reward.id != "extra_ball":
		ChestRewards.apply(reward.id, get_tree(), pos)
	elif ball_scene:
		var new_ball: Ball = ball_scene.instantiate()
		add_child(new_ball)
		# paddle set after it is in the tree so its own first launch cannot grab
		# it, and it never waits on the paddle. if it ends up the last ball it
		# comes back for an aimed shot like the first one
		new_ball.paddle = player
		new_ball.set_respawn(_ball_start, Vector2.UP)
		new_ball.release(pos)
		new_ball.flash_upgrade()
	_chest_timer.start(chest_interval)

## Twin ball upgrade: one extra ball per stack fires up the court alongside
## the first ball, once you've aimed and shot it
func _spawn_twin_balls() -> void:
	if RunState.extra_balls <= 0 or ball_scene == null:
		return
	# wait for the first shot, so the paddle is free to move when they come back
	await ball.fired
	for i in RunState.extra_balls:
		var new_ball: Ball = ball_scene.instantiate()
		add_child(new_ball)
		new_ball.paddle = player
		new_ball.set_respawn(_ball_start, Vector2.UP)
		new_ball.release(ball.global_position)
		var side := 1.0 if i % 2 == 0 else -1.0
		@warning_ignore("integer_division")
		var angle := side * (0.35 + 0.2 * (i / 2))
		new_ball.velocity = ball.velocity.normalized().rotated(angle) * new_ball.speed
		new_ball.flash_upgrade()



## Text that pops up where a chest broke, floats up and fades. a smaller
## version of the one in procedural_level.gd
func _popup(text: String, at: Vector2) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55))
	label.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.07))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.z_index = 50
	add_child(label)
	label.size = label.get_minimum_size()
	label.position = (at - global_position + Vector2(-label.size.x / 2, -label.size.y - 8)).round()
	var tween := create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y - 18.0, 1.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.55).set_delay(1.05)
	tween.chain().tween_callback(label.queue_free)


## Each zone has its own boss: levels 1-5 the first in boss_scenes, 6-10 the
## second. So the level 5 fight (or B in zone 1) is the slime, level 10 the
## summoner. Pressing B again in a boss fight moves LevelManager.boss_pick on
## to the next boss, round and round
func _pick_boss() -> PackedScene:
	var index: int
	if LevelManager.boss_pick >= 0:
		index = posmod(LevelManager.boss_pick, boss_scenes.size())
	else:
		@warning_ignore("integer_division")
		index = clampi((LevelManager.level_number - 1) / LevelManager.BOSS_EVERY, 0, boss_scenes.size() - 1)
	LevelManager.boss_pick = index
	return boss_scenes[index]


## Torch-lit shading like the normal levels, then the boss's own props, on a
## layer just above the walls: under the balls, paddles and minions
func _dress_room() -> void:
	var props := Node2D.new()
	props.name = "Props"
	add_child(props)
	move_child(props, walls.get_index() + 1)
	ArenaProps.room_light(props, _court, boss.room_tint)
	boss.decorate(props)


func _on_child_entered(node: Node) -> void:
	if node is Ball:
		node.aim_time = minf(node.aim_time, max_aim_time)


## a ball bounced off a paddle: the rally gets a bit faster
func on_volley(b: Ball) -> void:
	b.rally_speed_up(rally_step, rally_max)


# a ball got past someone: every ball goes back to normal speed
func _end_rally(body: Node2D) -> void:
	if body is Ball:
		body.reset_rally()
	for b: Ball in get_tree().get_nodes_in_group("balls"):
		b.reset_rally()


## Homing ball asks the level where to curve to when there are no enemies to
## chase: here, the widest gap in the boss's guard
func homing_point() -> Vector2:
	return boss.homing_point()
