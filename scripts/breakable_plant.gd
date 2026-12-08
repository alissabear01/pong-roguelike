class_name BreakablePlant
extends Area2D
## Mushrooms and vines in the mossy caves. The ball smashes straight through
## them in a little burst. They're just for fun: they don't count as enemies,
## so a level is cleared without breaking them.

## colour of the bits that fly off when it breaks
var burst_color := Color.WHITE

var _broken := false


## sprite is the plant's art. it's added as a child
func setup(sprite: Sprite2D, color: Color) -> void:
	add_child(sprite)
	burst_color = color
	var shape := CircleShape2D.new()
	shape.radius = 6.0
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	# only the ball (layer 2) breaks it, and nothing bounces off it
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if _broken or not body is Ball:
		return
	_broken = true
	Fx.burst(get_parent(), global_position, burst_color, 8, 55.0)
	# squash flat and fade, then go
	set_deferred("monitoring", false)
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "scale", Vector2(1.4, 0.3), 0.12)
	tween.tween_property(self, "modulate:a", 0.0, 0.12)
	tween.chain().tween_callback(queue_free)
