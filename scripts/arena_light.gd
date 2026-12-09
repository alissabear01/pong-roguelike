class_name ArenaLight
extends Sprite2D
## A soft round glow (added light) for boss room props: torches, glow
## mushrooms, crystals, rune stones. It breathes gently on its own, and the
## boss can make every light in the room flare at once with
##   get_tree().call_group("arena_lights", "flare", color)
## when something big happens (the slime splitting, the summoner casting).

## how bright it rests at (0-1)
var strength := 0.3
## how far it dims and how long each breath takes, s
var breathe := 0.35
var breathe_time := 0.4
## false for a light something else is fading in and out (set before adding it)
var breathes := true

var _color := Color.WHITE
var _breath: Tween
var _flare: Tween

static var _texture: GradientTexture2D


## size is how wide the glow is in px
func setup(color: Color, glow_strength: float, size: float = 48.0) -> void:
	_color = color
	strength = glow_strength
	texture = _glow_texture()
	scale = Vector2.ONE * size / 48.0
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add
	modulate = Color(color, strength)
	add_to_group("arena_lights")


func _ready() -> void:
	if breathes:
		_start_breathing()
	else:
		remove_from_group("arena_lights")


func _start_breathing() -> void:
	if _breath and _breath.is_valid():
		_breath.kill()
	_breath = create_tween().set_loops()
	_breath.tween_property(self, "modulate:a", strength * (1.0 - breathe), randf_range(breathe_time * 0.7, breathe_time * 1.3))
	_breath.tween_property(self, "modulate:a", strength, randf_range(breathe_time * 0.7, breathe_time * 1.3))


## blazes up in tint for a moment, then settles back to its own colour
func flare(tint: Color = Color.WHITE, time := 0.8) -> void:
	if _breath and _breath.is_valid():
		_breath.kill()
	if _flare and _flare.is_valid():
		_flare.kill()
	modulate = Color(_color.lerp(tint, 0.6), minf(strength * 2.4, 0.9))
	_flare = create_tween()
	_flare.tween_property(self, "modulate", Color(_color, strength), time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_flare.tween_callback(_start_breathing)


# a soft round light that fades out to nothing at the edge (same as the
# torch glow in procedural_level.gd), made once and shared
static func _glow_texture() -> GradientTexture2D:
	if _texture:
		return _texture
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	_texture = GradientTexture2D.new()
	_texture.gradient = gradient
	_texture.fill = GradientTexture2D.FILL_RADIAL
	_texture.fill_from = Vector2(0.5, 0.5)
	_texture.fill_to = Vector2(0.5, 0.0)
	_texture.width = 48
	_texture.height = 48
	return _texture
