class_name Fx
extends RefCounted
## Small one-off effects anything can call: screen shake and coloured bursts
## of bits. Built in code so they don't need their own scenes.


## Shakes whichever camera is showing the level. strength is the most px it
## moves, time how long it lasts (s). A new shake takes over from an old one
static func shake(tree: SceneTree, strength: float = 3.0, time: float = 0.25) -> void:
	var camera := tree.root.get_viewport().get_camera_2d()
	if camera == null:
		return
	if camera.has_meta("shake_tween"):
		var old: Tween = camera.get_meta("shake_tween")
		if old and old.is_valid():
			old.kill()
	var tween := camera.create_tween()
	# keeps going if the game pauses mid-shake (game over, level clear), so the
	# camera never gets stuck off centre
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	camera.set_meta("shake_tween", tween)
	var steps := maxi(int(time / 0.03), 1)
	for i in steps:
		# dies down as it goes, and lands on whole pixels so the art stays crisp
		var power := strength * (1.0 - float(i) / steps)
		var offset := Vector2(randf_range(-power, power), randf_range(-power, power)).round()
		tween.tween_property(camera, "offset", offset, 0.03)
	tween.tween_property(camera, "offset", Vector2.ZERO, 0.03)


## A quick burst of square bits flying out from pos (global), tinted color,
## falling a little and fading. Lives on parent so it outlasts whatever made it
## spread (px, half width and half height) makes the bits start anywhere in a
## box that size round pos instead of all from the one point
static func burst(parent: Node, pos: Vector2, color: Color, amount: int = 10, speed: float = 70.0, spread := Vector2.ZERO) -> void:
	var bits := CPUParticles2D.new()
	if spread != Vector2.ZERO:
		bits.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		bits.emission_rect_extents = spread
	bits.one_shot = true
	bits.explosiveness = 1.0
	bits.amount = amount
	bits.lifetime = 0.45
	bits.spread = 180.0
	bits.initial_velocity_min = speed * 0.5
	bits.initial_velocity_max = speed
	bits.gravity = Vector2(0, 140)
	bits.damping_min = 40.0
	bits.damping_max = 80.0
	bits.scale_amount_min = 1.5
	bits.scale_amount_max = 2.5
	var fade := Gradient.new()
	fade.set_color(0, color.lightened(0.4))
	fade.set_color(1, Color(color, 0.0))
	bits.color_ramp = fade
	bits.z_index = 5
	parent.add_child(bits)
	bits.global_position = pos
	bits.emitting = true
	bits.finished.connect(bits.queue_free)


## A steady trickle of specks drifting up off something, for as long as it
## lives: embers off a burning enemy, bubbles off a poisoned one. spread is
## the half size of the box they start in. stop it with emitting = false
static func drift(parent: Node, color: Color, spread: Vector2, rate: int = 10) -> CPUParticles2D:
	var specks := CPUParticles2D.new()
	specks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	specks.emission_rect_extents = spread
	specks.amount = rate
	specks.lifetime = 0.7
	specks.direction = Vector2.UP
	specks.spread = 25.0
	specks.initial_velocity_min = 8.0
	specks.initial_velocity_max = 18.0
	specks.gravity = Vector2(0, -20)
	specks.scale_amount_min = 1.0
	specks.scale_amount_max = 2.0
	var fade := Gradient.new()
	fade.set_color(0, color.lightened(0.3))
	fade.set_color(1, Color(color, 0.0))
	specks.color_ramp = fade
	specks.z_index = 5
	parent.add_child(specks)
	specks.emitting = true
	return specks


## Alissa's sparkle sheets: 5 frames of 9x9 px
const SPARKLE_GLINT := preload("res://assets/sprites/sparkle1-Sheet.png")
const SPARKLE_BURST := preload("res://assets/sprites/sparkle2-Sheet.png")
const SPARKLE_FRAMES := 5

## Plays a sparkle sheet once at pos (global) and removes it. sheet is
## SPARKLE_GLINT or SPARKLE_BURST, fps how fast it plays
static func sparkle(parent: Node, pos: Vector2, sheet: Texture2D = SPARKLE_BURST, fps: float = 14.0) -> void:
	var sprite := Sprite2D.new()
	sprite.texture = sheet
	sprite.hframes = SPARKLE_FRAMES
	sprite.z_index = 6
	parent.add_child(sprite)
	sprite.global_position = pos
	var tween := sprite.create_tween()
	tween.tween_property(sprite, "frame", SPARKLE_FRAMES - 1, SPARKLE_FRAMES / fps).from(0)
	tween.tween_callback(sprite.queue_free)


## A few sparkles going off around pos (global), each a little later than the
## last, within radius px
static func sparkle_ring(parent: Node, pos: Vector2, count: int = 4, radius: float = 12.0) -> void:
	for i in count:
		var spot := pos + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(radius * 0.4, radius)
		var timer := parent.get_tree().create_timer(i * 0.07, false)
		timer.timeout.connect(func() -> void:
			if is_instance_valid(parent):
				sparkle(parent, spot))


## One sparkle somewhere round the edge of rect (global), for something being
## pointed at: the upgrade you're hovering, the menu's Play button
## inside is the chance (0-1) it lands on the face of the thing instead
static func sparkle_rim(parent: Node, rect: Rect2, inside := 0.0) -> void:
	var r := rect.grow(3.0)
	# a random spot on the rim: pick a side, then a point along it
	var t := randf()
	var spot: Vector2
	var side := randi() % 4
	if randf() < inside:
		# somewhere on the face, kept off the very edge
		var face := rect.grow(-4.0)
		spot = Vector2(randf_range(face.position.x, face.end.x), randf_range(face.position.y, face.end.y))
		side = -1
	match side:
		0: spot = Vector2(lerpf(r.position.x, r.end.x, t), r.position.y)
		1: spot = Vector2(lerpf(r.position.x, r.end.x, t), r.end.y)
		2: spot = Vector2(r.position.x, lerpf(r.position.y, r.end.y, t))
		3: spot = Vector2(r.end.x, lerpf(r.position.y, r.end.y, t))
	var sheet := SPARKLE_GLINT if randf() < 0.6 else SPARKLE_BURST
	var s := Sprite2D.new()
	s.texture = sheet
	s.hframes = SPARKLE_FRAMES
	s.z_index = 6
	parent.add_child(s)
	s.global_position = spot + Vector2(randf_range(-2, 2), randf_range(-2, 2))
	# plays through its frames while drifting out a little and fading
	var out := (spot - r.get_center()).normalized() * randf_range(3.0, 7.0)
	var life := randf_range(0.45, 0.7)
	var tw := s.create_tween().set_parallel()
	tw.tween_property(s, "frame", SPARKLE_FRAMES - 1, life).from(0)
	tw.tween_property(s, "global_position", s.global_position + out, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(s, "modulate:a", 0.0, life * 0.6).set_delay(life * 0.4)
	tw.chain().tween_callback(s.queue_free)


## A burst of sparkles that pops out over and round a button all at once (staggered a
## hair so it twinkles), each one fading as its sheet plays out. For the moment
## you point at something: hovering an upgrade or the menu's Play button
static func sparkle_pop(button: Control, count: int = 14) -> void:
	# the sparkles go on the first ancestor that isn't laid out by a container
	# (the canvas layer or the window), so they stay put while menus settle
	# and draw over the buttons
	var host: Node = button
	while host is Control:
		host = host.get_parent()
	var tween := button.create_tween()
	# a moment's wait, so a menu that's just opened has laid its buttons out
	tween.tween_interval(0.05)
	for i in count:
		tween.tween_callback(func() -> void:
			if button.is_inside_tree():
				sparkle_rim(host, button.get_global_rect(), 0.55))
		tween.tween_interval(0.02)
