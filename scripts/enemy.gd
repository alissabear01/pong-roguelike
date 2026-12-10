extends StaticBody2D
# breakable (killable!) enemy. takes dmg when the ball hits it and dies at 0 health

## fires the moment health hits 0, so the level can count down what's left
signal died

## how many hits this enemy survives. set per-instance in the inspector
@export var max_health: int = 1
## chance (0-1) it drops a coin when it dies. kept low so coins feel like a find
@export_range(0.0, 1.0) var coin_chance: float = 0.12
## the chance instead once the run has Coin magnet (from the shop)
@export_range(0.0, 1.0) var magnet_coin_chance: float = 0.2

var health: int

## the area this enemy's whole body has to stay inside while it moves. the
## level sets it before adding the enemy. left empty, the enemy stands still
var move_bounds: Rect2

## where the enemy was placed. any moving it does is around this spot
var home: Vector2

func _ready() -> void:
	health = max_health
	home = position
	# group lets the level count how many enemies are left
	add_to_group("enemies")

## true if the whole body would be inside move_bounds with its centre at pos
func _fits_at(pos: Vector2) -> bool:
	if not move_bounds.has_area():
		return false
	var body := _body_rect()
	body.position += pos
	return move_bounds.encloses(body)

## box around every collision shape (the skeleton's shield too), relative to
## our position. mirrored left/right so it holds whichever way we face
func _body_rect() -> Rect2:
	var rect := Rect2()
	for shape: CollisionShape2D in find_children("*", "CollisionShape2D", true, false):
		var r := shape.shape.get_rect()
		r.position += to_local(shape.global_position)
		var mirrored := Rect2(-r.end.x, r.position.y, r.size.x, r.size.y)
		rect = r.merge(mirrored) if not rect.has_area() else rect.merge(r).merge(mirrored)
	return rect

@onready var sprite:Sprite2D = $Sprite2D

## the sound the ball makes hitting this enemy. each kind sets its own in
## _ready (hit_bones, hit_slime...), see Sfx
var hurt_sound: StringName = &"enemy_hurt"

## called by ball when it collides with this enemy. returns true if that hit
## killed it, so the ball flies on through instead of bouncing
func take_damage(amount: int = 1) -> bool:
	# freeze ball: a frozen enemy takes an extra point of damage
	if frozen:
		amount += 1
	health -= amount
	if health <= 0:
		die()
		return true
	Sfx.play(hurt_sound, 1.0, 0.05)
	if frozen:
		# shatters the ice instead of a shake (a frozen enemy can't move to shake)
		_thaw()
		Fx.burst(get_parent(), global_position, ICE_COLOR, 14, 70.0, _sprite_half_size())
	else:
		shake()
	return false
	
func shake() -> void:
	var start:= sprite.position
	var tween:= create_tween()
	# flash white on hit
	sprite.modulate = Color(3, 3, 3)
	tween.tween_property(sprite, "modulate", Color.WHITE, 0.15)
	# jitter a little when hit! then settle back to og position
	for i in 4:
		tween.tween_property(sprite, "position",
			start+ Vector2(randf_range(-1,1), randf_range(-1,1)), 0.015)
	tween.tween_property(sprite, "position", start, 0.015)

@export var death_effect: PackedScene

# how likely a coin drop is: higher with Coin magnet
func _coin_chance() -> float:
	return magnet_coin_chance if RunState.level_of("coin_magnet") > 0 else coin_chance

func die() -> void:
	# the hit itself, then the pop of it being defeated
	Sfx.play(hurt_sound, 1.0, 0.05)
	Sfx.play(&"enemy_defeated", 1.0, 0.05)
	Fx.shake(get_tree(), 1.5, 0.12)
	died.emit()
	if randf() < _coin_chance():
		Hud.drop_coins(global_position, 1)
	if death_effect:
		var fx:= death_effect.instantiate()
		# add to the level, not to self - about to self destruct......
		get_parent().add_child(fx)
		fx.global_position= global_position
	# queue_free() removes the node safely at the end of the frame
	queue_free()


# ---- special ball effects: freeze ball, poison ball and fire ball ----

## freeze ball: how long a frozen enemy stays frozen (s), plus 1 s per Deep freeze level
const FREEZE_TIME := 2.0
## poison ball: how many extra points of damage the poison does, and the gap
## between them (s)
const POISON_TICKS := 2
const POISON_GAP := 1.2
## fire ball: how many extra points of damage the burn does, and the gap between them (s)
const BURN_TICKS := 1
const BURN_GAP := 0.8
const BURN_COLOR := Color(1.0, 0.55, 0.15)
const BURNING_TINT := Color(1.4, 0.85, 0.6)
const ICE_COLOR := Color(0.6, 0.9, 1.0)
const POISON_COLOR := Color(0.55, 1.0, 0.45)
const FROZEN_TINT := Color(0.65, 0.9, 1.4)
const POISONED_TINT := Color(0.7, 1.25, 0.6)
## the icicle that hangs off a frozen enemy, from spritesheet_base2.png
const SHEET_2 := preload("res://assets/sprites/spritesheet_base2.png")
const ICICLE_FRAME := 3
# px from the icicle cell's centre down to the top of the icicle art
const ICICLE_TOP_OFFSET := 3.0
## most icicles on one enemy, and the fewest px apart (side to side) they hang
const ICICLES := 3
const ICICLE_GAP := 4.0

## true while freeze ball has this enemy frozen
var frozen := false

var _poison_left := 0
var _burn_left := 0
# the embers and bubbles drifting off it while it burns or is poisoned
var _embers: CPUParticles2D
var _bubbles: CPUParticles2D
var _icicles: Array[Sprite2D] = []
# the bottom edges of each sprite frame, worked out once per frame and shared
static var _edge_cache := {}
# counts freezes, so an old thaw timer doesn't end a newer freeze early
var _freeze_count := 0
# the sprite's own tint before any status tinted it
var _rest_tint := Color.WHITE
var _rest_tint_saved := false


## Stops the enemy dead for FREEZE_TIME: it stops moving, turns icy and gets an
## few icicles. Hitting it again shatters the ice for an extra point of damage
func freeze() -> void:
	if health <= 0 or not is_inside_tree():
		return
	_save_rest_tint()
	_freeze_count += 1
	get_tree().create_timer(FREEZE_TIME + RunState.level_of("deep_freeze"), false).timeout.connect(_thaw_if.bind(_freeze_count))
	if frozen:
		return
	frozen = true
	# switching processing off stops all its moving and animating. keep the
	# body solid while it's off, or the ball would pass straight through
	disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	process_mode = Node.PROCESS_MODE_DISABLED
	_hang_icicles()
	_update_tint()
	Fx.burst(get_parent(), global_position, ICE_COLOR, 10, 50.0, _sprite_half_size())


# a few icicles hanging off different bottom edges of the sprite, as it looks
# right now (arms, feet, wings...), each with its top tucked into the edge
func _hang_icicles() -> void:
	var spots := _sprite_bottom_edges()
	spots.shuffle()
	var chosen: Array[Vector2] = []
	for spot in spots:
		if chosen.size() >= ICICLES:
			break
		var crowded := false
		for other in chosen:
			if absf(other.x - spot.x) < ICICLE_GAP:
				crowded = true
		if not crowded:
			chosen.append(spot)
	for spot in chosen:
		var icicle := Sprite2D.new()
		icicle.texture = SHEET_2
		icicle.hframes = 4
		icicle.vframes = 4
		icicle.frame = ICICLE_FRAME
		icicle.position = spot + Vector2(0, ICICLE_TOP_OFFSET - 1.0)
		add_child(icicle)
		_icicles.append(icicle)


# the part of the sprite sheet the sprite is showing right now
func _sprite_region() -> Rect2:
	if sprite.region_enabled:
		return sprite.region_rect
	var size := sprite.texture.get_size() / Vector2(sprite.hframes, sprite.vframes)
	@warning_ignore("integer_division")
	var cell := Vector2(sprite.frame % sprite.hframes, sprite.frame / sprite.hframes)
	return Rect2(cell * size, size)


# half the sprite's size on screen, a little trimmed, for spreading bursts over the body
func _sprite_half_size() -> Vector2:
	return _sprite_region().size * sprite.scale.abs() * 0.35


# spots (relative to the enemy) under every bottom edge of the sprite: each
# solid pixel with a clear one, or nothing, underneath it
func _sprite_bottom_edges() -> Array[Vector2]:
	var region := _sprite_region()
	var key := "%s:%s" % [sprite.texture.resource_path, region]
	if not _edge_cache.has(key):
		var edges: Array[Vector2] = []
		var image := sprite.texture.get_image()
		if image:
			var w := int(region.size.x)
			var h := int(region.size.y)
			for y in h:
				for x in w:
					var pixel := Vector2i(region.position) + Vector2i(x, y)
					if image.get_pixelv(pixel).a < 0.5:
						continue
					if y + 1 >= h or image.get_pixelv(pixel + Vector2i.DOWN).a < 0.5:
						edges.append(Vector2(x + 0.5, y + 1))
		_edge_cache[key] = edges
	var spots: Array[Vector2] = []
	for edge: Vector2 in _edge_cache[key]:
		var local := edge + sprite.offset
		if sprite.centered:
			local -= region.size / 2
		if sprite.flip_h:
			local.x = -local.x
		spots.append(sprite.position + local * sprite.scale)
	return spots


## Poisons the enemy: it takes POISON_TICKS more points of damage, one every
## POISON_GAP s. Poisoning it again starts the count over
func poison() -> void:
	if health <= 0 or not is_inside_tree():
		return
	_save_rest_tint()
	var fresh := _poison_left <= 0
	_poison_left = POISON_TICKS + RunState.level_of("stronger_poison")
	_update_tint()
	if fresh:
		get_tree().create_timer(POISON_GAP, false).timeout.connect(_poison_tick)


func _poison_tick() -> void:
	if health <= 0 or _poison_left <= 0:
		return
	_poison_left -= 1
	Fx.burst(get_parent(), global_position, POISON_COLOR, 8, 40.0, _sprite_half_size())
	if take_damage(1):
		return
	_update_tint()
	if _poison_left > 0:
		get_tree().create_timer(POISON_GAP, false).timeout.connect(_poison_tick)


## Sets the enemy on fire: it takes BURN_TICKS more points of damage, one every
## BURN_GAP s, with embers drifting off it. Burning it again starts the count over
func burn() -> void:
	if health <= 0 or not is_inside_tree():
		return
	_save_rest_tint()
	var fresh := _burn_left <= 0
	_burn_left = BURN_TICKS + RunState.level_of("hotter_fire")
	_update_tint()
	if fresh:
		get_tree().create_timer(BURN_GAP, false).timeout.connect(_burn_tick)


func _burn_tick() -> void:
	if health <= 0 or _burn_left <= 0:
		return
	_burn_left -= 1
	Fx.burst(get_parent(), global_position, BURN_COLOR, 8, 40.0, _sprite_half_size())
	if take_damage(1):
		return
	_update_tint()
	if _burn_left > 0:
		get_tree().create_timer(BURN_GAP, false).timeout.connect(_burn_tick)


func _thaw_if(count: int) -> void:
	if count == _freeze_count:
		_thaw()


func _thaw() -> void:
	if not frozen:
		return
	frozen = false
	process_mode = Node.PROCESS_MODE_INHERIT
	for icicle in _icicles:
		icicle.queue_free()
	_icicles.clear()
	_update_tint()


func _save_rest_tint() -> void:
	if not _rest_tint_saved:
		_rest_tint = sprite.self_modulate
		_rest_tint_saved = true


# icy blue while frozen, orange while burning, green while poisoned, its own
# colours otherwise. embers and bubbles drift off it while it burns or is poisoned
func _update_tint() -> void:
	_embers = _keep_drift(_embers, _burn_left > 0, BURN_COLOR)
	_bubbles = _keep_drift(_bubbles, _poison_left > 0, POISON_COLOR)
	if frozen:
		sprite.self_modulate = FROZEN_TINT
	elif _burn_left > 0:
		sprite.self_modulate = BURNING_TINT
	elif _poison_left > 0:
		sprite.self_modulate = POISONED_TINT
	else:
		sprite.self_modulate = _rest_tint


# starts or stops one of the drifting effects so it's on exactly when wanted
func _keep_drift(specks: CPUParticles2D, wanted: bool, color: Color) -> CPUParticles2D:
	if wanted and specks == null:
		return Fx.drift(self, color, _sprite_half_size())
	if not wanted and specks != null:
		specks.emitting = false
		get_tree().create_timer(1.0, false).timeout.connect(specks.queue_free)
		return null
	return specks
