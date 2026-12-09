class_name ArenaProps
extends RefCounted
## Helpers for dressing the boss rooms: decor sprites from boss_decor-Sheet.png,
## torches and glows, and the same torch-lit room shading the normal levels
## have. Everything is just art: nothing here collides.
## Each boss dresses its own room in decorate() (see boss.gd).

const DECOR := preload("res://assets/sprites/boss_decor-Sheet.png")
const SHEET := preload("res://assets/sprites/spritesheet_base.png")
const LEVEL := preload("res://scripts/procedural_level.gd")

## boss_decor-Sheet.png cells (see tools/make_boss_art.gd). The background is
## the room's back wall seen from the front, so every prop is on a wall:
## splattered, carved, growing out of it or hanging from it
const GOO_SPLAT := 0
const GOO_SPLAT_SMALL := 1
const GOO_DRIP := 2
const HANGING_SKULL := 3
const MOSS_WALL := 4
const MOSS_PATCH := 5
## grows out of a left wall: flip_h it for a right wall
const BRACKET_FUNGUS := 6
const BRACKET_FUNGUS_LIT := 7
const MOSS_LEDGE := 8
const RUNE := 9
const CHAIN := 10
## juts out of a left wall: flip_h it for a right wall
const CRYSTALS := 11

const TORCH_GLOW := Color(1.0, 0.6, 0.25)


## one 16px cell of the decor sheet at pos
static func decor(parent: Node, frame: int, pos: Vector2, flip := false) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = DECOR
	sprite.hframes = 4
	sprite.vframes = 4
	sprite.frame = frame
	sprite.flip_h = flip
	sprite.position = pos.round()
	parent.add_child(sprite)
	return sprite


## a glow (added light) at pos
static func light(parent: Node, pos: Vector2, color: Color, strength: float, size := 48.0) -> ArenaLight:
	var glow := ArenaLight.new()
	glow.setup(color, strength, size)
	glow.position = pos
	parent.add_child(glow)
	return glow


## a wall torch like the normal levels': two flickering flame frames and a warm glow
static func torch(parent: Node, pos: Vector2) -> Sprite2D:
	var glow := light(parent, pos + Vector2(0, -3), TORCH_GLOW, 0.28, 56.0)
	glow.breathe_time = 0.3
	var flame := Sprite2D.new()
	flame.texture = SHEET
	flame.hframes = 4
	flame.vframes = 4
	flame.frame = LEVEL.TORCH_FRAMES[0]
	flame.position = pos
	parent.add_child(flame)
	var frames := flame.create_tween().set_loops()
	frames.tween_interval(randf_range(0.12, 0.2))
	frames.tween_callback(func() -> void:
		flame.frame = LEVEL.TORCH_FRAMES[1] if flame.frame == LEVEL.TORCH_FRAMES[0] else LEVEL.TORCH_FRAMES[0])
	return flame


## a vine or mushroom the ball can smash through (the mossy caves' plants)
static func plant(parent: Node, pos: Vector2, frame: int) -> void:
	var art := Sprite2D.new()
	art.texture = SHEET
	art.hframes = 4
	art.vframes = 4
	art.frame = frame
	art.flip_h = randf() < 0.5
	var p := BreakablePlant.new()
	p.setup(art, LEVEL.MUSHROOM_BITS if frame == LEVEL.MUSHROOM_FRAME else LEVEL.VINE_BITS)
	p.position = pos.round()
	parent.add_child(p)


## The normal levels' torch light: the court stays lit and everything outside
## it fades darker. tint warms (or cools) the light inside
static func room_light(parent: Node, court: Rect2, tint := Color(1.0, 0.8, 0.55)) -> void:
	var shader := Shader.new()
	shader.code = LEVEL.ROOM_LIGHT_SHADER.replace("vec3(1.0, 0.8, 0.55)",
		"vec3(%f, %f, %f)" % [tint.r, tint.g, tint.b])
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var area := court.grow(2000.0)
	mat.set_shader_parameter("room_position", court.position)
	mat.set_shader_parameter("room_size", court.size)
	mat.set_shader_parameter("fade", 96.0)
	mat.set_shader_parameter("darkest", 0.55)
	mat.set_shader_parameter("area_position", area.position)
	mat.set_shader_parameter("area_size", area.size)
	var shade := ColorRect.new()
	shade.material = mat
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.position = area.position
	shade.size = area.size
	parent.add_child(shade)


## centres of the wall cells down the left and right of the court, top to bottom
static func side_wall_cells(court: Rect2, side: int) -> Array[Vector2]:
	var x := court.position.x - 8.0 if side < 0 else court.end.x + 8.0
	var cells: Array[Vector2] = []
	var y := court.position.y + 8.0
	while y < court.end.y:
		cells.append(Vector2(x, y))
		y += 16.0
	return cells
