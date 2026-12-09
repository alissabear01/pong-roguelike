extends "res://scripts/level.gd"
## Builds a fresh room every time it loads: a wall border with one hole knocked
## out of it (sometimes wrapping round a corner), the paddle sitting in that
## hole, and enemies scattered inside. Once the room exists, level.gd counts
## the enemies like it would in a hand-made level.

const TILE_SIZE := 16
# the only tile in wall_tileset.tres that has collision
const WALL_SOURCE := 0
const WALL_ATLAS := Vector2i(0, 0)
# the sides the hole can go on, as the direction pointing out of the room
const SIDES: Array[Vector2i] = [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]

# cells of spritesheet_base.png (4x4 grid, counted left to right, top to bottom)
const SHEET := preload("res://assets/sprites/spritesheet_base.png")
# Alissa's mossy platform in the second sheet, for walking enemies to stand on.
# the walkable top is PLATFORM_TOP px down from the region's top, and runs
# between PLATFORM_WALK px in from the region's left and right
const SHEET_2 := preload("res://assets/sprites/spritesheet_base2.png")
const PLATFORM_REGION := Rect2(0, 36, 48, 9)
const PLATFORM_TOP := 2.0
const PLATFORM_WALK := Vector2(1, 46)
const MUSHROOM_FRAME := 9
const ROOTS_FRAME := 10
const TORCH_FRAMES: Array[int] = [12, 13]
const CONFUSION_FRAME := 15
# colour of the bits a broken mushroom or vine leaves
const MUSHROOM_BITS := Color(0.95, 0.5, 0.6)
const VINE_BITS := Color(0.45, 0.65, 0.25)
# lights the back wall by how far each pixel is outside the room: a faint warm
# glow inside, fading to dark shade further out
const ROOM_LIGHT_SHADER := """
shader_type canvas_item;
uniform vec2 room_position;
uniform vec2 room_size;
uniform float fade = 96.0;
uniform float darkest = 0.55;
// where the overlay itself sits, so UV can be turned back into level px
uniform vec2 area_position;
uniform vec2 area_size;
void fragment() {
	vec2 world = area_position + UV * area_size;
	vec2 centre = room_position + room_size * 0.5;
	vec2 d = abs(world - centre) - room_size * 0.5;
	// signed distance to the room's edge: negative inside
	float edge = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
	float t = smoothstep(-64.0, fade, edge);
	// a faint warm glow lifts the bricks inside, black shade takes over outside
	float glow = 0.09 * (1.0 - t);
	float shade = darkest * t;
	float alpha = glow + shade;
	COLOR = vec4(vec3(1.0, 0.8, 0.55) * glow / max(alpha, 0.001), alpha);
}
"""

## enemy scenes to spawn, one picked at random for each enemy
@export var enemy_scenes: Array[PackedScene] = []

## flying enemy that joins the mix from bat_from_level on
@export var bat_scene: PackedScene = preload("res://scenes/entities/bat.tscn")
@export var bat_from_level: int = 3
## shelled bug that scuttles side to side, from scuttlebug_from_level on
@export var scuttlebug_scene: PackedScene = preload("res://scenes/entities/scuttlebug.tscn")
@export var scuttlebug_from_level: int = 2
## how dark the mossy platforms under walking enemies are drawn (1 = the art as is)
@export var platform_shade: float = 0.6

## chest that turns up during the room; breaking it lets out another ball
@export var chest_scene: PackedScene

## seconds after the room starts, or after the last chest broke, before a
## new chest turns up. only one chest is ever out at a time
@export var chest_interval: float = 5.0

## the ball scene, for the extra balls that come out of chests
@export var ball_scene: PackedScene

## room interior size in tiles, rolled between these (inclusive).
## the screen fits 30x16 tiles, walls included, so stay under 28x14
@export var min_room_size := Vector2i(14, 8)
@export var max_room_size := Vector2i(20, 10)

## x is the shortest the hole can ever be, in tiles. the paddle slides inside
## the hole and the wall on either end stops it. holds for corner holes too,
## counting both arms and the corner tile. (y isn't used any more: straight
## holes are sized by hole_end_wall and corner ones by corner_arm_size)
@export var hole_size := Vector2i(6, 12)

## tiles of wall left at each end of a straight hole, rolled between these
## (inclusive) for each end. the hole takes up the rest of the side, so the
## ball nearly always comes back to the paddle and not to wall. at least 1
@export var hole_end_wall := Vector2i(1, 3)

## tiles of slack the hole always has beyond the paddle's length, so a
## big paddle upgrade can't leave it with nowhere to move
@export var min_paddle_room: int = 2

## chance the hole wraps round a corner, so the paddle can slide from one
## wall onto the next
@export_range(0.0, 1.0) var corner_hole_chance: float = 0.4

## for a corner hole, tiles the hole runs along each wall past the corner
## tile, rolled between these (inclusive). always enough for the whole paddle
@export var corner_arm_size := Vector2i(4, 7)

## enemies on level 1, and how many more each level after that
@export var base_enemy_count: int = 2
@export var enemies_per_level: int = 1
## most enemies a room can have, however far into the run you are
@export var max_enemy_count: int = 6

## distance between the spots enemies can spawn on, in px.
## big enough that a skeleton never overlaps its neighbour
@export var enemy_spacing := Vector2(32, 32)

## px of open floor kept clear on the hole's sides for the paddle and ball.
## enemies spawn and move only outside it
@export var paddle_clearance: float = 72.0

## the "Extra ball" text that pops up where a chest broke: text size, colour,
## how far it floats up (px) and how long until it's gone (s)
@export var popup_font_size: int = 16
@export var popup_color := Color(1.0, 0.92, 0.55)
@export var popup_rise: float = 18.0
@export var popup_time: float = 1.6

## px from a wall a spawn spot has to be to count as out in the open.
## enemies (and chests) tucked by a wall or in a corner are slow to hit, so
## spots by a wall are only used once the open ones run out, and corner
## spots last of all
@export var wall_margin: float = 40.0

## special wall tiles: mud slows the ball down for a bit, confusion sends it
## off at a random angle. none on level 1, then one more each level up to the max
@export var max_special_walls: int = 4
## colours painted over the special tiles
@export var mud_color := Color(0.5, 0.32, 0.15, 0.6)
@export var confusion_color := Color(0.8, 0.4, 1.0, 0.6)

## wall torches in each room, and vines and mushrooms in the mossy caves
@export var torches_per_room: int = 6
## how bright each torch's glow is (0 = none, 1 = full)
@export var torch_glow: float = 0.25
@export var vines_per_room: int = 3
@export var mushrooms_per_room: int = 5
## how far (px) outside the room the torch light takes to fade out, and how
## dark it gets out there (0 = not at all, 1 = black)
@export var room_light_fade: float = 96.0
@export var room_light_darkest: float = 0.55

## 0 rolls a new room every time, anything else always builds the same room
@export var room_seed: int = 0

@onready var walls: TileMapLayer = $Walls
@onready var enemies: Node2D = $Enemies
@onready var ball: Ball = $Ball
@onready var player: Player = $Player
@onready var death_zone: Area2D = $DeathZone
@onready var camera: Camera2D = $Camera2D

var _rng := RandomNumberGenerator.new()

# the sides the hole is cut into, pointing out of the room. two when it wraps a corner
var _hole_sides: Array[Vector2i] = []
# the line the paddle slides along, through the middle of the hole. one
# segment per side in _hole_sides, in the same order
var _track := PackedVector2Array()
# which segment of the track the paddle starts on
var _start_segment := 0
# where every ball respawns, and which way it launches from there
var _ball_start: Vector2
var _ball_direction: Vector2
# the open interior in px
var _room: Rect2
# the room minus the paddle's clearance: where enemies and chests can go
var _play_zone: Rect2
# special wall cells -> "mud" or "confusion"
var _special_walls := {}
# the art drawn on those cells, kept just above the walls so the shadow covers it
var _special_tiles: Array[Node] = []
# the torch light / shadow overlay
var _room_shade: ColorRect
# counts down to the next chest. runs on the physics clock, so pausing stops it
var _chest_timer := Timer.new()


func _ready() -> void:
	if room_seed != 0:
		_rng.seed = room_seed
	# printed so a weird room can be rebuilt by pasting this into room_seed
	print("level %d, room seed %d" % [LevelManager.level_number, _rng.seed])

	LevelTheme.apply(self)
	_room = _build_walls()
	_add_room_light()
	_cut_hole(_room)
	# shave the clearance off whichever sides the hole is on
	_play_zone = _room.grow_individual(
		-paddle_clearance if Vector2i.LEFT in _hole_sides else 0.0,
		-paddle_clearance if Vector2i.UP in _hole_sides else 0.0,
		-paddle_clearance if Vector2i.RIGHT in _hole_sides else 0.0,
		-paddle_clearance if Vector2i.DOWN in _hole_sides else 0.0)
	_place_paddle_and_ball()
	_place_death_zone()
	_place_special_walls()
	_spawn_enemies()
	_place_decor()
	_layer_room_shade()

	# no chest at the start, the first one turns up after chest_interval
	_chest_timer.one_shot = true
	_chest_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_chest_timer.timeout.connect(_spawn_chest)
	add_child(_chest_timer)
	_chest_timer.start(chest_interval)
	_spawn_twin_balls()

	# enemies are in the tree now, so the base level can count them
	super._ready()


## Rolls a room size, puts a wall on every side of it and returns the open
## interior in pixels.
func _build_walls() -> Rect2:
	var size := Vector2i(
		_rng.randi_range(min_room_size.x, max_room_size.x),
		_rng.randi_range(min_room_size.y, max_room_size.y))
	# top-left interior cell, picked so the room sits around the origin
	var origin := -size / 2

	# walls sit one cell outside the interior on every side
	for x in range(origin.x - 1, origin.x + size.x + 1):
		walls.set_cell(Vector2i(x, origin.y - 1), WALL_SOURCE, WALL_ATLAS)
		walls.set_cell(Vector2i(x, origin.y + size.y), WALL_SOURCE, WALL_ATLAS)
	for y in range(origin.y, origin.y + size.y):
		walls.set_cell(Vector2i(origin.x - 1, y), WALL_SOURCE, WALL_ATLAS)
		walls.set_cell(Vector2i(origin.x + size.x, y), WALL_SOURCE, WALL_ATLAS)

	var room := Rect2(Vector2(origin * TILE_SIZE), Vector2(size * TILE_SIZE))
	camera.position = room.get_center()
	return room


## Erases one run of wall cells, either along a single side or round a corner.
## Fills in _hole_sides, _track and _start_segment.
func _cut_hole(room: Rect2) -> void:
	var interior := Rect2i(Vector2i(room.position) / TILE_SIZE, Vector2i(room.size) / TILE_SIZE)
	var paddle_tiles := ceili(player.half_width * 2 / TILE_SIZE)
	if _rng.randf() < corner_hole_chance and _cut_corner_hole(interior, paddle_tiles):
		return
	_cut_straight_hole(interior, paddle_tiles)


## Picks a side and erases a run of its wall cells. Always leaves at least one
## wall cell at each end so the paddle has something to stop against.
func _cut_straight_hole(interior: Rect2i, paddle_tiles: int) -> void:
	var shortest_hole := maxi(hole_size.x, paddle_tiles + min_paddle_room)

	# only sides long enough for the paddle. the top and bottom are always the
	# longest, so they're the fallback if the paddle has grown huge
	var sides: Array[Vector2i] = []
	for side in SIDES:
		if _side_length(interior, side) - 2 >= shortest_hole:
			sides.append(side)
	if sides.is_empty():
		sides = [Vector2i.DOWN, Vector2i.UP]
	var hole_side := sides[_rng.randi_range(0, sides.size() - 1)]

	# the hole runs nearly the whole side, with a short stub of wall left at
	# each end for the paddle to stop against
	var side_length := _side_length(interior, hole_side)
	var start := _rng.randi_range(maxi(hole_end_wall.x, 1), maxi(hole_end_wall.y, 1))
	var end_wall := _rng.randi_range(maxi(hole_end_wall.x, 1), maxi(hole_end_wall.y, 1))
	var length := side_length - start - end_wall
	if length < shortest_hole:
		# side too short for stubs that big, so make them one tile each
		start = 1
		length = maxi(side_length - 2, 1)

	# first wall cell of the side, and which way the side runs
	var first: Vector2i
	var along: Vector2i
	match hole_side:
		Vector2i.DOWN:
			first = Vector2i(interior.position.x, interior.end.y)
			along = Vector2i.RIGHT
		Vector2i.UP:
			first = Vector2i(interior.position.x, interior.position.y - 1)
			along = Vector2i.RIGHT
		Vector2i.LEFT:
			first = Vector2i(interior.position.x - 1, interior.position.y)
			along = Vector2i.DOWN
		Vector2i.RIGHT:
			first = Vector2i(interior.end.x, interior.position.y)
			along = Vector2i.DOWN

	var hole_start := first + along * start
	for i in length:
		walls.erase_cell(hole_start + along * i)

	# from the hole's near edge to its far edge, through the middle of the wall
	var first_centre := (Vector2(hole_start) + Vector2(0.5, 0.5)) * TILE_SIZE
	_track = [
		first_centre - Vector2(along) * TILE_SIZE / 2,
		first_centre + Vector2(along) * (length - 0.5) * TILE_SIZE]
	_hole_sides = [hole_side]
	_start_segment = 0


## Erases a corner wall cell and a run of cells along both walls that meet
## there, so the paddle can slide round from one onto the other. Returns false
## (and cuts nothing) if the room is too small for the paddle to fit on both.
func _cut_corner_hole(interior: Rect2i, paddle_tiles: int) -> bool:
	# each arm fits the whole paddle past the corner tile and leaves a wall
	# cell at its far end
	var shortest_arm := maxi(corner_arm_size.x, paddle_tiles + 1)
	if interior.size.x - 1 < shortest_arm or interior.size.y - 1 < shortest_arm:
		return false

	# -1/1 on each axis: left/right, top/bottom
	var corner := Vector2i(_rng.randi_range(0, 1) * 2 - 1, _rng.randi_range(0, 1) * 2 - 1)
	var corner_cell := Vector2i(
		interior.position.x - 1 if corner.x < 0 else interior.end.x,
		interior.position.y - 1 if corner.y < 0 else interior.end.y)
	var flat_arm := _rng.randi_range(shortest_arm, maxi(shortest_arm, mini(corner_arm_size.y, interior.size.x - 1)))
	# the side arm makes up whatever the flat one leaves short of hole_size.x
	# (the corner tile counts too)
	var longest_tall := maxi(shortest_arm, mini(corner_arm_size.y, interior.size.y - 1))
	var shortest_tall := mini(maxi(shortest_arm, hole_size.x - 1 - flat_arm), longest_tall)
	var tall_arm := _rng.randi_range(shortest_tall, longest_tall)

	walls.erase_cell(corner_cell)
	for i in range(1, flat_arm + 1):
		walls.erase_cell(corner_cell + Vector2i(-corner.x * i, 0))
	for i in range(1, tall_arm + 1):
		walls.erase_cell(corner_cell + Vector2i(0, -corner.y * i))

	# along the top or bottom wall into the corner, then along the side wall
	var centre := (Vector2(corner_cell) + Vector2(0.5, 0.5)) * TILE_SIZE
	_track = [
		centre + Vector2(-corner.x, 0) * (flat_arm + 0.5) * TILE_SIZE,
		centre,
		centre + Vector2(0, -corner.y) * (tall_arm + 0.5) * TILE_SIZE]
	_hole_sides = [Vector2i(0, corner.y), Vector2i(corner.x, 0)]
	_start_segment = _rng.randi_range(0, 1)
	return true


# how many cells a side of the interior has
func _side_length(interior: Rect2i, side: Vector2i) -> int:
	return interior.size.x if side.y != 0 else interior.size.y


## Lays the paddle on the hole's track and sits the ball on it, ready to aim.
func _place_paddle_and_ball() -> void:
	var outs: Array[Vector2] = []
	for side in _hole_sides:
		outs.append(Vector2(side))
	player.set_track(_track, outs, _start_segment)

	# the ball waits just inside the room in front of the paddle, like an orb
	# it's holding, and the player shoots it into the room. (once it knows the
	# paddle it snaps onto it anyway, this is just a sensible fallback)
	var out := outs[_start_segment]
	_ball_start = player.position - out * (TILE_SIZE / 2.0 + 20)
	# never in the wall, even if a huge paddle got pushed along to a corner
	_ball_start = _ball_start.clamp(_room.position + Vector2(12, 12), _room.end - Vector2(12, 12))
	_ball_direction = -out
	ball.paddle = player
	ball.set_start(_ball_start, _ball_direction)


## Lays a long strip just outside each wall the hole is in, so a ball that
## gets past the paddle costs a life. Only the hole leads out there, so the
## strips can be wide.
func _place_death_zone() -> void:
	for i in _hole_sides.size():
		var collision: CollisionShape2D
		if i == 0:
			collision = death_zone.get_node("CollisionShape2D")
		else:
			collision = CollisionShape2D.new()
			death_zone.add_child(collision)
		var shape := RectangleShape2D.new()
		shape.size = Vector2(4000, 200)
		collision.shape = shape

		var out := Vector2(_hole_sides[i])
		collision.rotation = out.angle() - PI / 2
		# its inner edge lines up with the outer face of the wall
		var wall_middle := (_track[i] + _track[i + 1]) / 2
		collision.position = wall_middle + out * (TILE_SIZE / 2.0 + shape.size.y / 2)


## Splits the play zone into a grid of spawn spots and fills a random handful
## of them, out in the open first: spots by a wall are only used once the open
## ones run out, then corners. Enemies move about a tile, so the spots beside
## a filled one are left empty and neighbours can't walk into each other.
func _spawn_enemies() -> void:
	if enemy_scenes.is_empty():
		push_warning("no enemy_scenes set on %s" % name)
		return

	var zone := _play_zone
	var cols := floori(zone.size.x / enemy_spacing.x)
	var rows := floori(zone.size.y / enemy_spacing.y)
	# leftover space gets split evenly on both sides so the grid is centred
	var margin := (zone.size - Vector2(cols, rows) * enemy_spacing) / 2

	# sorted by how many walls each spot is close to: 0 open, 1 by a wall, 2 corner
	var by_walls: Array[Array] = [[], [], []]
	for row in rows:
		for col in cols:
			var cell := Vector2i(col, row)
			by_walls[_walls_near(_cell_position(cell, zone, margin))].append(cell)
	var cells := []
	for group in by_walls:
		_shuffle(group)
		cells.append_array(group)

	var count := mini(base_enemy_count + enemies_per_level * (LevelManager.level_number - 1), max_enemy_count)
	# grid cells that are filled, or right beside a filled one
	var blocked := {}

	for cell in cells:
		if count == 0:
			break
		if blocked.has(cell):
			continue
		for offset in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			blocked[cell + offset] = true

		var pool := enemy_scenes.duplicate()
		if bat_scene and LevelManager.level_number >= bat_from_level:
			pool.append(bat_scene)
		if scuttlebug_scene and LevelManager.level_number >= scuttlebug_from_level:
			pool.append(scuttlebug_scene)
		var scene: PackedScene = pool[_rng.randi_range(0, pool.size() - 1)]
		var enemy := scene.instantiate()
		# past the first boss every enemy takes one more hit
		if LevelManager.level_number > LevelManager.BOSS_EVERY:
			enemy.max_health += 1
		enemy.position = _cell_position(cell, zone, margin)
		# keeps it inside the room and out of the paddle's clearance
		enemy.move_bounds = zone
		if _walks(enemy):
			_add_platform(enemy, zone)
		enemies.add_child(enemy)
		count -= 1



# skeletons and scuttlebugs walk, so they need ground under them
func _walks(enemy: Node) -> bool:
	var path: String = enemy.get_script().resource_path
	return path.ends_with("skeleton.gd") or path.ends_with("scuttlebug.gd")


## puts a mossy platform under a walking enemy so it isn't walking on air,
## unless it's already standing on the floor. the platform is just art: balls
## fly straight past it. the enemy's walk is kept to the platform's width
func _add_platform(enemy: Node2D, zone: Rect2) -> void:
	var sprite: Sprite2D = enemy.get_node("Sprite2D")
	var feet := enemy.position.y + sprite.position.y + sprite.get_rect().end.y * sprite.scale.y
	if walls.get_cell_source_id(walls.local_to_map(Vector2(enemy.position.x, feet + 4))) != -1:
		return
	var half := PLATFORM_REGION.size.x / 2
	var centre_x := clampf(enemy.position.x, zone.position.x + half, zone.end.x - half)
	var platform := Sprite2D.new()
	platform.texture = SHEET_2
	platform.region_enabled = true
	platform.region_rect = PLATFORM_REGION
	platform.modulate = Color(platform_shade, platform_shade, platform_shade)
	platform.position = Vector2(centre_x, feet - PLATFORM_TOP + PLATFORM_REGION.size.y / 2).round()
	add_child(platform)
	move_child(platform, enemies.get_index())
	var left := centre_x - half + PLATFORM_WALK.x
	var walk := Rect2(left, zone.position.y, PLATFORM_WALK.y - PLATFORM_WALK.x, zone.size.y)
	enemy.move_bounds = walk.intersection(zone)

# centre of a spawn grid cell, in px
func _cell_position(cell: Vector2i, zone: Rect2, margin: Vector2) -> Vector2:
	return zone.position + margin + (Vector2(cell) + Vector2(0.5, 0.5)) * enemy_spacing


# 0 if pos is out in the open, 1 if it's within wall_margin of a side or the
# top/bottom wall, 2 if it's near both (a corner)
func _walls_near(pos: Vector2) -> int:
	var near_side := pos.x - _room.position.x < wall_margin or _room.end.x - pos.x < wall_margin
	var near_end := pos.y - _room.position.y < wall_margin or _room.end.y - pos.y < wall_margin
	return int(near_side) + int(near_end)


## Puts a chest somewhere open in the play zone, clear of the walls, the
## enemies and the balls. It fades itself in. The timer only restarts once
## it's broken, so there's never more than one out.
func _spawn_chest() -> void:
	if chest_scene == null:
		return

	var bounds := _play_zone.grow(-wall_margin)
	if not bounds.has_area():
		# tiny play zone: just stay off the walls
		bounds = _play_zone.grow(-TILE_SIZE)
	for attempt in 32:
		var pos := Vector2(
			_rng.randf_range(bounds.position.x, bounds.end.x),
			_rng.randf_range(bounds.position.y, bounds.end.y))
		if _too_close(pos, enemies.get_children(), 36.0) \
				or _too_close(pos, get_tree().get_nodes_in_group("balls"), 24.0):
			continue

		var chest := chest_scene.instantiate()
		chest.position = pos
		# deferred: the chest breaks in the middle of a ball's physics step
		chest.ball_released.connect(_on_chest_broken, CONNECT_DEFERRED)
		add_child(chest)
		return

	# nowhere free right now (balls or enemies in the way), try again shortly
	_chest_timer.start(1.0)


# true if any of nodes is closer than distance to pos
func _too_close(pos: Vector2, nodes: Array, distance: float) -> bool:
	for node: Node2D in nodes:
		if pos.distance_to(node.global_position) < distance:
			return true
	return false


func _on_chest_broken(pos: Vector2) -> void:
	# usually another ball, sometimes a short boost (see chest_rewards.gd)
	var reward := ChestRewards.roll()
	if reward.id == "extra_ball":
		_release_ball(pos)
	else:
		ChestRewards.apply(reward.id, get_tree(), pos)
	_popup(reward.text, pos)
	_chest_timer.start(chest_interval)


## A new ball bursts out of a broken chest at pos, already moving in a random
## direction, with a flash so you spot it. It never waits on the paddle. If
## it's ever the last ball left and gets lost, it comes back to the paddle
## for an aimed shot like the first one.
func _release_ball(pos: Vector2) -> Ball:
	if ball_scene == null:
		push_warning("no ball_scene set on %s" % name)
		return null
	var new_ball: Ball = ball_scene.instantiate()
	add_child(new_ball)
	# paddle set after it's in the tree, so its own first launch can't grab it
	new_ball.paddle = player
	new_ball.set_respawn(_ball_start, _ball_direction)
	new_ball.release(pos)
	new_ball.flash_upgrade()
	return new_ball


## Twin ball upgrade: one extra ball per stack fires off alongside the first
## ball once you've aimed and shot it. Like chest balls, it
## just vanishes if it's lost while another ball is still in play
func _spawn_twin_balls() -> void:
	if RunState.extra_balls <= 0 or ball_scene == null:
		return
	# wait until the first ball has been aimed and fired, so the paddle is free
	# to move by the time the twins come back
	await ball.fired
	_launch_twins(ball)


## sends the twin balls off from where the first ball was fired, fanned out
## either side of its shot
func _launch_twins(first: Ball) -> void:
	for i in RunState.extra_balls:
		var new_ball := _release_ball(first.global_position)
		var side := 1.0 if i % 2 == 0 else -1.0
		@warning_ignore("integer_division")
		var angle := side * (0.35 + 0.2 * (i / 2))
		new_ball.velocity = first.velocity.normalized().rotated(angle) * new_ball.speed


## Pops some text up at a spot in the room (global). It floats up and fades,
## but always stays on screen.
func _popup(text: String, at: Vector2) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", popup_font_size)
	label.add_theme_color_override("font_color", popup_color)
	label.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.07))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.z_index = 50
	add_child(label)
	label.size = label.get_minimum_size()

	# centred just above the spot, then nudged so all of it, rise included,
	# stays inside the screen
	var screen := Rect2(camera.get_screen_center_position() - get_viewport_rect().size / 2,
		get_viewport_rect().size).grow(-4.0)
	var start := (at - global_position) + Vector2(-label.size.x / 2, -label.size.y - 8)
	start.x = clampf(start.x, screen.position.x, screen.end.x - label.size.x)
	start.y = clampf(start.y, screen.position.y + popup_rise, screen.end.y - label.size.y)
	label.position = start.round()

	# pops in a bit big and overbright, then drifts up and fades
	label.pivot_offset = label.size / 2
	label.scale = Vector2(1.4, 1.4)
	label.modulate = Color(2.0, 2.0, 2.0)
	var tween := create_tween().set_parallel()
	tween.tween_property(label, "scale", Vector2.ONE, 0.15) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate", Color.WHITE, 0.15)
	tween.tween_property(label, "position:y", start.y - popup_rise, popup_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, popup_time * 0.35).set_delay(popup_time * 0.65)
	tween.chain().tween_callback(label.queue_free)


# Array.shuffle() uses the global RNG, so do it by hand to keep room_seed repeatable
func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


## Turns a few wall cells (never by the hole or in a corner) into mud or
## confusion tiles and paints them so they stand out. The ball asks
## wall_type_at() when it bounces off a wall.
func _place_special_walls() -> void:
	var count := mini(LevelManager.level_number - 1, max_special_walls)
	if count <= 0:
		return
	var interior := Rect2i(Vector2i(_room.position) / TILE_SIZE, Vector2i(_room.size) / TILE_SIZE)
	var candidates: Array[Vector2i] = []
	for cell in walls.get_used_cells():
		# corners are outside the interior on both axes
		var beside_x := cell.x >= interior.position.x and cell.x < interior.end.x
		var beside_y := cell.y >= interior.position.y and cell.y < interior.end.y
		if not (beside_x or beside_y):
			continue
		# keep the hole and the wall stubs next to it plain
		if _near_track(Vector2(cell) * TILE_SIZE + Vector2.ONE * TILE_SIZE / 2.0, TILE_SIZE * 2.5):
			continue
		candidates.append(cell)
	_shuffle(candidates)

	for i in mini(count, candidates.size()):
		var cell := candidates[i]
		var type := "mud" if _rng.randf() < 0.5 else "confusion"
		_special_walls[cell] = type
		var top_left := walls.to_global(Vector2(cell * TILE_SIZE)) - global_position
		# on the level, not the walls, so the zone tint doesn't muddy its colour
		if type == "confusion":
			var swirl := _sheet_sprite(CONFUSION_FRAME)
			swirl.position = top_left + Vector2.ONE * TILE_SIZE / 2.0
			add_child(swirl)
			_special_tiles.append(swirl)
			# confusion tiles pulse brighter so they read as magic
			var tween := swirl.create_tween().set_loops()
			tween.tween_property(swirl, "modulate", Color(1.5, 1.3, 1.6), 0.6).set_trans(Tween.TRANS_SINE)
			tween.tween_property(swirl, "modulate", Color.WHITE, 0.6).set_trans(Tween.TRANS_SINE)
		else:
			# mud is still a placeholder colour until it has art
			var paint := ColorRect.new()
			paint.size = Vector2.ONE * TILE_SIZE
			paint.position = top_left
			paint.color = mud_color
			paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(paint)
			_special_tiles.append(paint)


## Torches on the walls in every zone, plus mushrooms and roots on the floor
## in the mossy caves. Just for looks: none of it collides.
func _place_decor() -> void:
	var interior := Rect2i(Vector2i(_room.position) / TILE_SIZE, Vector2i(_room.size) / TILE_SIZE)
	# torches hang on the dark back wall, scattered anywhere inside the room.
	# the ball passes over them
	var torch_cells: Array[Vector2i] = []
	for x in range(interior.position.x, interior.end.x):
		for y in range(interior.position.y, interior.end.y):
			torch_cells.append(Vector2i(x, y))
	_shuffle(torch_cells)
	var torches := 0
	for cell in torch_cells:
		if torches >= torches_per_room:
			break
		var pos := _cell_centre(cell)
		if _near_track(pos, TILE_SIZE * 3.5):
			continue
		if _too_close(pos, enemies.get_children(), TILE_SIZE * 1.5):
			continue
		# keep torches spread out
		if _too_close(pos, get_tree().get_nodes_in_group("torch"), TILE_SIZE * 5):
			continue
		_add_torch(pos)
		torches += 1

	if LevelTheme.zone_index(LevelManager.level_number) != 1:
		return
	# mossy caves: vines hanging off the top and side walls, mushrooms on the bottom wall
	var edge: Array[Vector2i] = []
	for x in range(interior.position.x, interior.end.x):
		edge.append(Vector2i(x, interior.position.y))
	for y in range(interior.position.y + 1, interior.end.y - 1):
		edge.append(Vector2i(interior.position.x, y))
		edge.append(Vector2i(interior.end.x - 1, y))
	_shuffle(edge)
	# mushrooms grow on top of the bottom wall, so only where there is one
	var ledge: Array[Vector2i] = []
	for x in range(interior.position.x, interior.end.x):
		var cell := Vector2i(x, interior.end.y - 1)
		if walls.get_cell_source_id(cell + Vector2i.DOWN) != -1:
			ledge.append(cell)
	_shuffle(ledge)
	# start with the torches, so plants keep clear of them too
	var plants: Array[Node] = get_tree().get_nodes_in_group("torch")
	_scatter_plants(ledge, MUSHROOM_FRAME, mushrooms_per_room, plants)
	_scatter_plants(edge, ROOTS_FRAME, vines_per_room, plants)


# puts up to count plants on the given cells, skipping any too close to the
# paddle, an enemy or another plant
func _scatter_plants(cells: Array[Vector2i], frame: int, count: int, plants: Array[Node]) -> void:
	var placed := 0
	for cell in cells:
		if placed >= count:
			return
		var pos := _cell_centre(cell)
		if _near_track(pos, TILE_SIZE * 3):
			continue
		if _too_close(pos, enemies.get_children(), TILE_SIZE * 1.5) or _too_close(pos, plants, TILE_SIZE * 3):
			continue
		var art := _sheet_sprite(frame)
		art.flip_h = _rng.randf() < 0.5
		var plant := BreakablePlant.new()
		plant.setup(art, MUSHROOM_BITS if frame == MUSHROOM_FRAME else VINE_BITS)
		plant.position = pos
		add_child(plant)
		# under the enemies and balls
		move_child(plant, enemies.get_index())
		plants.append(plant)
		placed += 1


# a wall torch: two frames of flame flicker, and a soft glow round it
func _add_torch(pos: Vector2) -> void:
	var glow := Sprite2D.new()
	glow.texture = _glow_texture()
	glow.position = pos + Vector2(0, -3)
	glow.modulate = Color(1.0, 0.6, 0.25, torch_glow)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	add_child(glow)
	var flicker := glow.create_tween().set_loops()
	flicker.tween_property(glow, "modulate:a", torch_glow * 0.6, _rng.randf_range(0.25, 0.45))
	flicker.tween_property(glow, "modulate:a", torch_glow, _rng.randf_range(0.25, 0.45))

	var torch := _sheet_sprite(TORCH_FRAMES[0])
	torch.position = pos
	torch.add_to_group("torch")
	add_child(torch)
	# under the enemies and balls, glow first so it sits behind the flame
	move_child(glow, enemies.get_index())
	move_child(torch, enemies.get_index())
	var frames := torch.create_tween().set_loops()
	frames.tween_interval(_rng.randf_range(0.12, 0.2))
	frames.tween_callback(func() -> void:
		torch.frame = TORCH_FRAMES[1] if torch.frame == TORCH_FRAMES[0] else TORCH_FRAMES[0])


# a soft round light that fades out to nothing at the edge
func _glow_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 48
	texture.height = 48
	return texture


# one 16x16 cell of spritesheet_base.png
func _sheet_sprite(frame: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = SHEET
	sprite.hframes = 4
	sprite.vframes = 4
	sprite.frame = frame
	return sprite


# a wall cell's centre in level coordinates
func _cell_centre(cell: Vector2i) -> Vector2:
	return walls.to_global(Vector2(cell * TILE_SIZE) + Vector2.ONE * TILE_SIZE / 2.0) - global_position


## "mud", "confusion" or "" for the wall at a global position (just inside the
## wall the ball touched)
func wall_type_at(pos: Vector2) -> String:
	return _special_walls.get(walls.local_to_map(walls.to_local(pos)), "")


# true if pos is within distance of the paddle's track
func _near_track(pos: Vector2, distance: float) -> bool:
	for i in _track.size() - 1:
		var closest := Geometry2D.get_closest_point_to_segment(pos, _track[i], _track[i + 1])
		if pos.distance_to(closest) < distance:
			return true
	return false


## Torch light: the back wall stays lit inside the room and fades darker the
## further it is outside, on every side. A dark overlay drawn under everything
## else in the level, so only the background is shaded.
func _add_room_light() -> void:
	var shader := Shader.new()
	shader.code = ROOM_LIGHT_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("room_position", _room.position)
	mat.set_shader_parameter("room_size", _room.size)
	mat.set_shader_parameter("fade", room_light_fade)
	mat.set_shader_parameter("darkest", room_light_darkest)
	var shade := ColorRect.new()
	shade.material = mat
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# big enough to cover the screen round any room
	var area := _room.grow(2000.0)
	shade.position = area.position
	shade.size = area.size
	mat.set_shader_parameter("area_position", area.position)
	mat.set_shader_parameter("area_size", area.size)
	add_child(shade)
	_room_shade = shade


# draw order: back wall, stone walls, special tiles, then the shadow over all
# of them, with torches, plants, enemies and balls on top, unshaded
func _layer_room_shade() -> void:
	var index := walls.get_index() + 1
	for tile in _special_tiles:
		move_child(tile, index)
		index += 1
	move_child(_room_shade, index)
