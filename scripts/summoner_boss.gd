extends "res://scripts/boss.gd"
## The second boss, in the mossy caves: a moss-hooded summoner behind a
## moss-grown stone slab. When it starts summoning, a wall of roots seals its
## goal and it sinks away into the spores. Its minions come up out of fairy
## rings of mushrooms. Kill the whole wave and the roots splinter and it rises
## again, leaving a few seconds to score before the next, bigger wave.

## enemies it can summon, one picked at random per circle (weights below)
@export var minion_scenes: Array[PackedScene] = []
## how likely each of minion_scenes is, same order. missing ones count as 1
@export var minion_weights: Array[float] = []
## minions per wave at full health, and how many more each third of health lost
@export var base_wave: int = 2
@export var wave_growth: int = 1
## most minions in one wave
@export var max_wave: int = 3
## summoned minions are conjured copies: they never have more health than this
@export var minion_max_health: int = 1
## seconds the ward stays down after a wave is cleared
@export var open_time: float = 7.0
## goals it lets through each time the ward is down before it snaps back up
## and the next wave starts. extra balls (split, twin, chests) can't flood it
@export var goals_per_opening: int = 2
## seconds the circles take to draw before the minions come out
@export var cast_time: float = 1.2
## seconds before the first wave
@export var first_cast: float = 1.0

const PADDLE_SHEET := preload("res://assets/sprites/summoner_boss-Sheet.png")
const CIRCLE_SHEET := preload("res://assets/sprites/summon_circle-Sheet.png")
const WARD_SHEET := preload("res://assets/sprites/barrier-Sheet.png")
const PADDLE_W := 48
const PADDLE_H := 12
const HITBOX_H := 6.0
## the stone bar is rows 6-11 of the 12px art, so the art sits 3px high
const ART_OFFSET := Vector2(0, -3)
const WARD_TILE := Vector2(16, 6)
const MOSS := Color("68843f")
const MOSS_LIGHT := Color("8f9b51")
const SPORE := Color("c8f08a")
const TEAL := Color("5fd3c0")
## px kept clear for minions: below the boss's lane, above our paddle, off the walls
const CLEAR_TOP := 30.0
const CLEAR_BOTTOM := 72.0
const CLEAR_SIDE := 12.0

var _paddle: BossPaddle
var _ward := StaticBody2D.new()
var _ward_shape := CollisionShape2D.new()
var _ward_tiles: Array[Sprite2D] = []
var _ward_up := false
var _minions_alive := 0
var _casting := false
var _cast_timer := Timer.new()
var _goals_this_opening := 0
var _anim_clock := 0.0


func _start() -> void:
	_paddle = add_paddle(court.get_center().x, Vector2(PADDLE_W, HITBOX_H))
	_paddle.sprite.texture = PADDLE_SHEET
	_paddle.sprite.region_enabled = true
	_paddle.sprite.region_rect = Rect2(0, 0, PADDLE_W, PADDLE_H)
	_paddle.sprite.offset = ART_OFFSET
	_build_ward()

	_cast_timer.one_shot = true
	_cast_timer.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_cast_timer.timeout.connect(_cast)
	add_child(_cast_timer)
	_cast_timer.start(first_cast)


func _process(delta: float) -> void:
	_anim_clock += delta
	# eyes blaze while it casts, and flicker now and then otherwise
	var blaze := _casting or fmod(_anim_clock, 2.3) < 0.12
	_paddle.sprite.region_rect = Rect2(PADDLE_W if blaze else 0, 0, PADDLE_W, PADDLE_H)
	# the ward shimmers
	var frame := int(_anim_clock * 6.0) % 2
	for tile in _ward_tiles:
		tile.frame = frame


# ---- the ward ----

# a solid strip just behind the paddle's lane, as wide as the court
func _build_ward() -> void:
	_ward.collision_layer = 1
	_ward.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = Vector2(court.size.x, 4)
	_ward_shape.shape = shape
	_ward_shape.disabled = true
	_ward.add_child(_ward_shape)
	add_child(_ward)
	# behind the paddle, so the hood stays in front of it
	_ward.z_index = -1
	_ward.global_position = Vector2(court.get_center().x, lane_y - 7.0)
	var tiles := ceili(court.size.x / WARD_TILE.x)
	for i in tiles:
		var tile := Sprite2D.new()
		tile.texture = WARD_SHEET
		tile.hframes = 2
		tile.position = Vector2(-court.size.x / 2 + WARD_TILE.x * (i + 0.5), 0)
		_ward.add_child(tile)
		_ward_tiles.append(tile)
	_ward.modulate.a = 0.0


func _raise_ward() -> void:
	if _ward_up:
		return
	_ward_up = true
	_ward_shape.set_deferred("disabled", false)
	var tween := create_tween()
	tween.tween_property(_ward, "modulate:a", 1.0, 0.25)
	Sfx.play(&"ward_up")
	_vanish()


func _drop_ward() -> void:
	if not _ward_up:
		return
	_ward_up = false
	_ward_shape.set_deferred("disabled", true)
	Fx.burst(get_parent(), _ward.global_position, MOSS_LIGHT, 24, 70.0, Vector2(court.size.x / 2, 2))
	Fx.burst(get_parent(), _ward.global_position, SPORE, 12, 50.0, Vector2(court.size.x / 2, 2))
	Fx.shake(get_tree(), 2.5, 0.25)
	Sfx.play(&"ward_break")
	get_tree().call_group("arena_lights", "flare", SPORE, 0.8)
	var tween := create_tween()
	tween.tween_property(_ward, "modulate:a", 0.0, 0.2)
	_appear()


# ---- the summoner hides behind its ward ----

var _hide_tween: Tween


# while the ward is up the summoner sinks away into a cloud of spores: no
# paddle to hit or dodge, just the ward. it stops where it is
func _vanish() -> void:
	_paddle.target = null
	_paddle.set_physics_process(false)
	_paddle.collision.set_deferred("disabled", true)
	Sfx.play(&"vanish")
	Fx.burst(get_parent(), _paddle.global_position, MOSS, 18, 60.0, Vector2(_paddle.half_width, 4))
	Fx.burst(get_parent(), _paddle.global_position, SPORE, 14, 40.0, Vector2(_paddle.half_width, 4))
	Fx.sparkle_ring(get_parent(), _paddle.global_position, 5, 20.0)
	# squashes flat as it fades, like it's sinking into the ground
	_fade_paddle(0.0, Vector2(1.25, 0.0), 0.35)


# the ward broke: it rises back up where it vanished and plays on
func _appear() -> void:
	if health <= 0:
		return
	_paddle.set_physics_process(true)
	_paddle.collision.set_deferred("disabled", false)
	Sfx.play(&"appear")
	Fx.burst(get_parent(), _paddle.global_position, SPORE, 14, 50.0, Vector2(_paddle.half_width, 4))
	Fx.sparkle_ring(get_parent(), _paddle.global_position, 4, 18.0)
	_paddle.sprite.scale = Vector2(0.6, 1.8)
	_fade_paddle(1.0, Vector2.ONE, 0.3)


func _fade_paddle(alpha: float, sprite_scale: Vector2, time: float) -> void:
	if _hide_tween and _hide_tween.is_valid():
		_hide_tween.kill()
	_hide_tween = create_tween().set_parallel()
	_hide_tween.tween_property(_paddle, "modulate:a", alpha, time)
	_hide_tween.tween_property(_paddle.sprite, "scale", sprite_scale, time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT if alpha > 0.0 else Tween.EASE_IN)


# ---- summoning ----

func _wave_size() -> int:
	var thirds_lost := 0
	if health * 3 <= max_health * 2:
		thirds_lost += 1
	if health * 3 <= max_health:
		thirds_lost += 1
	return mini(base_wave + wave_growth * thirds_lost, max_wave)


# where minions may stand: the court minus the boss's lane, our paddle's
# side and a little off the walls
func _minion_zone() -> Rect2:
	return Rect2(court.position + Vector2(CLEAR_SIDE, CLEAR_TOP),
		court.size - Vector2(CLEAR_SIDE * 2, CLEAR_TOP + CLEAR_BOTTOM))


func _cast() -> void:
	if health <= 0 or minion_scenes.is_empty():
		return
	_casting = true
	# the wall goes up and the summoner vanishes the moment it starts casting
	_raise_ward()
	Sfx.play(&"summon_cast")
	get_tree().call_group("arena_lights", "flare", TEAL, cast_time)
	var spots := _pick_spots(_wave_size())
	var circles: Array[Node2D] = []
	for spot in spots:
		var circle := Sprite2D.new()
		circle.texture = CIRCLE_SHEET
		circle.hframes = 4
		circle.z_index = -1
		get_parent().add_child(circle)
		circle.global_position = spot
		circles.append(circle)
		var tween := circle.create_tween()
		tween.tween_property(circle, "frame", 3, cast_time)
		# the fairy ring lights the floor round it as it grows
		var glow := ArenaLight.new()
		glow.setup(SPORE, 0.35, 40.0)
		glow.breathes = false
		glow.modulate.a = 0.0
		get_parent().add_child(glow)
		glow.global_position = spot
		circles.append(glow)
		var brighten := glow.create_tween()
		brighten.tween_property(glow, "modulate:a", 0.35, cast_time)
	get_tree().create_timer(cast_time, false).timeout.connect(_finish_cast.bind(spots, circles))


func _finish_cast(spots: Array[Vector2], circles: Array[Node2D]) -> void:
	_casting = false
	for circle in circles:
		if is_instance_valid(circle):
			var tween := circle.create_tween()
			tween.tween_property(circle, "modulate:a", 0.0, 0.3)
			tween.tween_callback(circle.queue_free)
	if health <= 0:
		return
	var zone := _minion_zone()
	for spot in spots:
		var minion: Node2D = _roll_minion().instantiate()
		minion.position = get_parent().to_local(spot)
		minion.move_bounds = zone
		# set before it enters the tree, where enemy.gd fills health from it
		minion.max_health = mini(minion.max_health, minion_max_health)
		minion.died.connect(_on_minion_died)
		get_parent().add_child(minion)
		_minions_alive += 1
		Fx.burst(get_parent(), spot, MOSS, 12, 60.0, Vector2(6, 4))
		Fx.burst(get_parent(), spot, SPORE, 6, 40.0, Vector2(6, 4))
	Sfx.play(&"minion_pop")
	if _minions_alive > 0:
		_raise_ward()
	else:
		# balls were in every spot it tried: have another go shortly
		_cast_timer.start(1.0)


func _roll_minion() -> PackedScene:
	var total := 0.0
	for i in minion_scenes.size():
		total += _weight(i)
	var roll := randf() * total
	for i in minion_scenes.size():
		roll -= _weight(i)
		if roll <= 0.0:
			return minion_scenes[i]
	return minion_scenes[-1]


func _weight(i: int) -> float:
	return minion_weights[i] if i < minion_weights.size() else 1.0


# spots in the minion zone, apart from each other, the balls and any
# minions already out. gives up on a spot after enough tries
func _pick_spots(count: int) -> Array[Vector2]:
	# skeletons are tall, so keep spawn centres well inside the zone
	var area := _minion_zone().grow_individual(-10, -16, -10, -16)
	var taken: Array[Vector2] = []
	for node: Node2D in get_tree().get_nodes_in_group("enemies"):
		taken.append(node.global_position)
	var balls: Array[Vector2] = []
	for b: Node2D in get_tree().get_nodes_in_group("balls"):
		balls.append(b.global_position)
	var spots: Array[Vector2] = []
	for n in count:
		for attempt in 30:
			var p := Vector2(randf_range(area.position.x, area.end.x), randf_range(area.position.y, area.end.y)).round()
			var ok := true
			for q in taken:
				if p.distance_to(q) < 34.0:
					ok = false
			for q in balls:
				if p.distance_to(q) < 26.0:
					ok = false
			if ok:
				spots.append(p)
				taken.append(p)
				break
	return spots


func _on_minion_died() -> void:
	_minions_alive -= 1
	if _minions_alive > 0 or health <= 0:
		return
	_drop_ward()
	_goals_this_opening = 0
	_cast_timer.start(open_time)


# enough goals through this opening: the ward snaps back and it summons again
func take_goal(ball: Ball) -> void:
	super.take_goal(ball)
	if health <= 0 or _ward_up:
		return
	_goals_this_opening += 1
	if _goals_this_opening >= goals_per_opening:
		_raise_ward()
		if not _casting:
			_cast_timer.start(0.6)


## The mossy caves (zone 2). Everything is on a wall: moss growing over the
## back wall and the side stones and hanging off the corners, glowing bracket
## fungus and crystals growing out of the side walls for light, runes carved
## into the back wall that flare when it casts, vines hanging down the sides
## for the ball to smash, and spores drifting through the air
func decorate(props: Node2D) -> void:
	# moss patches growing on the back wall, away from the bottom where we play
	var spots: Array[Vector2] = []
	var wall := court.grow_individual(-20, -20, -20, -64)
	for attempt in 60:
		if spots.size() >= 8:
			break
		var p := Vector2(randf_range(wall.position.x, wall.end.x), randf_range(wall.position.y, wall.end.y))
		if spots.any(func(q: Vector2) -> bool: return q.distance_to(p) < 34.0):
			continue
		spots.append(p)
		ArenaProps.decor(props, ArenaProps.MOSS_PATCH, p, randf() < 0.5)

	for side: int in [-1, 1]:
		var inner_x := court.position.x if side < 0 else court.end.x
		# moss creeping over most of the side wall stones, hanging off the top corners
		for cell in ArenaProps.side_wall_cells(court, side):
			if randf() < 0.65:
				ArenaProps.decor(props, ArenaProps.MOSS_WALL, cell, randf() < 0.5)
		ArenaProps.decor(props, ArenaProps.MOSS_LEDGE, Vector2(inner_x - 8.0 * side, court.position.y), side > 0)

		# glowing bracket fungus growing out of the side wall, lighting it teal.
		# the art's flat edge sits right against the wall's face
		for i in 3:
			var y := lerpf(court.position.y + 34.0, court.end.y - 64.0, i / 2.0) + randf_range(-6, 6)
			var fungus := ArenaProps.decor(props, ArenaProps.BRACKET_FUNGUS, Vector2(inner_x - 8.0 * side, y), side > 0)
			_pulse_frames(fungus)
			ArenaProps.light(props, Vector2(inner_x - 3.0 * side, y), TEAL, 0.22, 44.0)

		# crystals jutting out of the wall low down
		var low := Vector2(inner_x - 8.0 * side, court.end.y - 44.0)
		ArenaProps.decor(props, ArenaProps.CRYSTALS, low, side > 0)
		ArenaProps.light(props, low - Vector2(5.0 * side, -1), TEAL, 0.3, 56.0)

		# a glowing rune carved into the back wall up by the summoner
		var rune := Vector2(court.get_center().x + side * court.size.x * 0.3, court.position.y + 28.0)
		ArenaProps.decor(props, ArenaProps.RUNE, rune)
		ArenaProps.light(props, rune, SPORE, 0.25, 44.0)

		# vines hanging down the side walls, for the ball to smash like in the cave levels
		for j in 2:
			var vy := lerpf(court.position.y + 56.0, court.end.y - 76.0, j) + randf_range(-6, 6)
			ArenaProps.plant(props, Vector2(inner_x - 7.0 * side, vy), ArenaProps.LEVEL.ROOTS_FRAME)

	# torches lower down each side
	ArenaProps.torch(props, Vector2(court.position.x + 34.0, court.get_center().y + 24.0))
	ArenaProps.torch(props, Vector2(court.end.x - 34.0, court.get_center().y + 24.0))

	# spores drifting up through the whole court
	var spores := Fx.drift(props, SPORE, court.size / 2, 8)
	spores.position = court.get_center()
	spores.lifetime = 2.5
	spores.initial_velocity_min = 3.0
	spores.initial_velocity_max = 8.0
	spores.gravity = Vector2(0, -3)
	spores.z_index = 0


# the bracket fungus swaps between dim and lit now and then
func _pulse_frames(sprite: Sprite2D) -> void:
	var tween := sprite.create_tween().set_loops()
	tween.tween_interval(randf_range(0.8, 1.6))
	tween.tween_callback(func() -> void: sprite.frame = ArenaProps.BRACKET_FUNGUS_LIT)
	tween.tween_interval(randf_range(0.3, 0.6))
	tween.tween_callback(func() -> void: sprite.frame = ArenaProps.BRACKET_FUNGUS)


func _on_defeated_fx() -> void:
	get_tree().call_group("arena_lights", "flare", SPORE, 1.6)
	Sfx.play(&"ward_break", 0.8)
	_cast_timer.stop()
	_drop_ward()
	Fx.burst(get_parent(), _paddle.global_position, MOSS, 20, 80.0, Vector2(_paddle.half_width, 4))
	Fx.burst(get_parent(), _paddle.global_position, SPORE, 10, 60.0, Vector2(_paddle.half_width, 4))
	# its minions crumble with it
	for minion: Node2D in get_tree().get_nodes_in_group("enemies"):
		Fx.burst(get_parent(), minion.global_position, MOSS, 10, 50.0)
		minion.queue_free()
	_paddle.hide()
