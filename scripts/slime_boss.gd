extends "res://scripts/boss.gd"
## The first boss: a big slime stretched into a paddle. Every third of its
## health it splits: one whole paddle, then two halves, then four quarters,
## each sliding about on its own. The smaller the pieces, the bigger the gaps.
## Its room is the dungeon (zone 1): torches, slime puddles, goo and bones.

const SHEET := preload("res://assets/sprites/slime_boss-Sheet.png")
## one row of the sheet per size: whole, half, quarter (px wide)
const WIDTHS := [48, 32, 24]
const CELL_H := 12
const HITBOX_H := 6.0
## the body is rows 2-7 of the 12px cell, so the art sits 1px low of centre
const ART_OFFSET := Vector2(0, 1)
## seconds per wobble frame
const WOBBLE := 0.35
const SLIME_GREEN := Color("62aa67")
const SLIME_DARK := Color("356b4d")

# 0 whole, 1 halves, 2 quarters
var _stage := 0
var _anim_clock := 0.0


func _start() -> void:
	_make_piece(court.get_center().x, 0)


func _make_piece(x: float, stage: int) -> BossPaddle:
	var w: int = WIDTHS[stage]
	var p := add_paddle(x, Vector2(w, HITBOX_H))
	p.sprite.texture = SHEET
	p.sprite.region_enabled = true
	p.sprite.offset = ART_OFFSET
	p.set_meta("stage", stage)
	# each piece wobbles on its own beat
	p.set_meta("phase", randf() * WOBBLE * 2)
	_set_frame(p, 0)
	return p


func _set_frame(p: BossPaddle, frame: int) -> void:
	var stage: int = p.get_meta("stage")
	p.sprite.region_rect = Rect2(frame * 48, stage * CELL_H, WIDTHS[stage], CELL_H)


func _process(delta: float) -> void:
	_anim_clock += delta
	for p in paddles:
		_set_frame(p, int((_anim_clock + p.get_meta("phase")) / WOBBLE) % 2)


# which stage this much health means: splits at two thirds and one third
func _stage_for(hp: int) -> int:
	if hp * 3 > max_health * 2:
		return 0
	if hp * 3 > max_health:
		return 1
	return 2


func _on_damaged(_amount: int) -> void:
	var stage := _stage_for(health)
	# deferred: a goal lands mid physics step, and new hitboxes can't be added then
	while _stage < stage:
		_stage += 1
		_split_all.call_deferred(_stage)


## a rubbery boing on top of the normal hit sound, then the special balls
func on_paddle_hit(paddle: BossPaddle, ball: Ball) -> void:
	Sfx.play(&"slime_bounce", 1.0 + 0.15 * (paddle.get_meta("stage") as int), 0.05)
	super.on_paddle_hit(paddle, ball)


# every piece splits in two, the halves springing apart
func _split_all(stage: int) -> void:
	Sfx.play(&"slime_split")
	Fx.shake(get_tree(), 4.0, 0.35)
	# the torches gutter green as it tears apart
	get_tree().call_group("arena_lights", "flare", SLIME_GREEN, 1.0)
	for old: BossPaddle in paddles.duplicate():
		var x := old.global_position.x
		var w: float = WIDTHS[stage]
		Fx.burst(get_parent(), old.global_position, SLIME_GREEN, 14, 70.0, Vector2(old.half_width, 3))
		Fx.burst(get_parent(), old.global_position, SLIME_DARK, 6, 50.0, Vector2(old.half_width, 3))
		remove_paddle(old)
		for side: float in [-1.0, 1.0]:
			var piece := _make_piece(x + side * w / 2, stage)
			# pop out sideways a little; the lane and keep-apart tidy up after
			var to := clampf(piece.global_position.x + side * 10.0, piece.lane_min(), piece.lane_max())
			var tween := piece.create_tween()
			tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
			tween.tween_property(piece, "global_position:x", to, 0.25) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			# a moment to gather itself before it starts chasing
			piece.freeze(0.4, false)


## The dungeon (zone 1). Everything is on the back wall: slime splattered up
## it and running down it, chains and skulls hanging from the top, torches
## down both sides
func decorate(props: Node2D) -> void:
	# goo splattered over the back wall, dripping down (kept off the bottom,
	# where our paddle plays)
	var spots: Array[Vector2] = []
	var wall := court.grow_individual(-16, -20, -16, -60)
	for attempt in 60:
		if spots.size() >= 7:
			break
		var p := Vector2(randf_range(wall.position.x, wall.end.x), randf_range(wall.position.y, wall.end.y))
		if spots.any(func(q: Vector2) -> bool: return q.distance_to(p) < 36.0):
			continue
		spots.append(p)
		var splat := ArenaProps.decor(props, ArenaProps.GOO_SPLAT if randf() < 0.5 else ArenaProps.GOO_SPLAT_SMALL,
			p, randf() < 0.5)
		splat.modulate.a = 0.8

	# goo running down a few stones of each side wall
	for side: int in [-1, 1]:
		var cells := ArenaProps.side_wall_cells(court, side)
		cells.shuffle()
		for cell in cells.slice(0, 3):
			ArenaProps.decor(props, ArenaProps.GOO_DRIP, cell, side > 0)

	# chains hanging from the top of the room, a skull dangling off two of them
	var third := court.size.x / 3.0
	for i in 4:
		var x := court.position.x + third * 0.5 + (court.size.x - third) * i / 3.0 + randf_range(-10, 10)
		var skull := i == 1 or i == 2
		ArenaProps.decor(props, ArenaProps.HANGING_SKULL if skull else ArenaProps.CHAIN,
			Vector2(x, court.position.y + 8.0), randf() < 0.5)

	# two pairs of torches, high and low, mirrored
	for y: float in [court.position.y + 40.0, court.get_center().y + 20.0]:
		ArenaProps.torch(props, Vector2(court.position.x + 20.0, y))
		ArenaProps.torch(props, Vector2(court.end.x - 20.0, y))


func _on_defeated_fx() -> void:
	get_tree().call_group("arena_lights", "flare", SLIME_GREEN, 1.6)
	Sfx.play(&"slime_split", 0.8)
	for p in paddles:
		Fx.burst(get_parent(), p.global_position, SLIME_GREEN, 18, 80.0, Vector2(p.half_width, 3))
		Fx.burst(get_parent(), p.global_position, SLIME_DARK, 8, 60.0, Vector2(p.half_width, 3))
		p.hide()
