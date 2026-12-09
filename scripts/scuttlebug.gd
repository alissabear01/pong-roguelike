extends "res://scripts/enemy.gd"
## A shelled bug that scuttles side to side across the room, turning round
## when it reaches the edge of where it's allowed to go (or just feels like
## it). Its shell takes one extra hit.

## px per s it scuttles
@export var speed: float = 28.0
## how far it goes before it might turn round on its own (px, rolled between these)
@export var run_length := Vector2(24.0, 90.0)
## pause (s) when it turns round
@export var turn_pause: float = 0.35
## leg frames shown per second while it moves
@export var walk_fps: float = 9.0

const SHEET := preload("res://assets/sprites/scuttlebug-Sheet.png")
const FRAMES := 4

# 1 = right, -1 = left
var _dir := 1.0
var _run_left := 0.0
var _pause_left := 0.0
var _clock := 0.0


func _ready() -> void:
	super._ready()
	hurt_sound = &"hit_bug"
	# Alissa's scuttlebug art
	sprite.texture = SHEET
	sprite.hframes = FRAMES
	sprite.vframes = 1
	sprite.frame = 0
	_dir = 1.0 if randf() < 0.5 else -1.0
	_face()
	_run_left = randf_range(run_length.x, run_length.y)


func _physics_process(delta: float) -> void:
	if not move_bounds.has_area():
		return
	if _pause_left > 0.0:
		_pause_left -= delta
		return
	var next := position + Vector2(_dir * speed * delta, 0.0)
	_run_left -= speed * delta
	if not _fits_at(next) or _run_left <= 0.0:
		_turn()
		return
	position = next
	_clock += delta
	sprite.frame = int(_clock * walk_fps) % FRAMES


func _turn() -> void:
	_dir = -_dir
	_face()
	_run_left = randf_range(run_length.x, run_length.y)
	_pause_left = turn_pause



# the art faces left (eyes on the left), so mirror it when heading right
func _face() -> void:
	sprite.flip_h = _dir > 0.0

## purple shell bits when it dies
func die() -> void:
	Fx.burst(get_parent(), global_position, Color(0.65, 0.45, 0.8), 14, 80.0, Vector2(5, 3))
	super.die()
