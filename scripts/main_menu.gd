extends Control
## Title screen. The first scene the game opens on (Project Settings > Application > Run > Main Scene).
## The dungeon around the title is built here from the levels' own art: stone
## walls framing the screen, moss and vines on them, mushrooms on the ledges at
## the bottom and a flickering torch on each side.

const SHEET := preload("res://assets/sprites/spritesheet_base.png")
const LEVEL := preload("res://scripts/procedural_level.gd")
const TILE := 16.0
## spritesheet_base.png's stone wall block
const WALL_REGION := Rect2(0, 0, 16, 16)

@onready var play_button: Button = $Layout/PlayButton
@onready var quit_button: Button = $Layout/QuitButton
@onready var title: Label = $Layout/Title
@onready var layout: VBoxContainer = $Layout

var _decor: Node2D


func _ready() -> void:
	# the HUD is an autoload, so it would sit on top of the menu unless we hide it
	Hud.hide()
	play_button.pressed.connect(_on_play_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	_style_title()
	_style_buttons()
	_build_dungeon()
	get_viewport().size_changed.connect(_build_dungeon)
	# the button under the mouse is the picked one, and sparkles pop out round
	# Play when it gets picked (mouse or keys)
	for b: Button in [play_button, quit_button]:
		ButtonStyle.focus_on_hover(b)
	play_button.focus_entered.connect(Fx.sparkle_pop.bind(play_button))
	# focus Play so Enter starts the game without touching the mouse
	# (a couple of frames in, once the menu has laid itself out, so the
	# sparkles pop round where Play really is)
	await get_tree().process_frame
	await get_tree().process_frame
	play_button.grab_focus()


func _on_play_pressed() -> void:
	LevelManager.start_run()


func _on_quit_pressed() -> void:
	get_tree().quit()


func _style_title() -> void:
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", Color(0.97, 0.95, 0.9))
	title.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.16))
	title.add_theme_constant_override("outline_size", 6)
	title.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.1, 0.8))
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.add_theme_constant_override("shadow_offset_x", 0)
	# a gap between the title and the buttons
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 28)
	layout.add_child(gap)
	layout.move_child(gap, title.get_index() + 1)


func _style_buttons() -> void:
	for b: Button in [play_button, quit_button]:
		b.custom_minimum_size = Vector2(128, 40)
		b.add_theme_font_size_override("font_size", 24)
	layout.add_theme_constant_override("separation", 6)
	ButtonStyle.apply_to_project_theme()
	ButtonStyle.make_quiet(quit_button)


## the stone walls, moss, vines, mushrooms and torches round the edges.
## rebuilt if the window changes shape, so it always hugs the screen's edges
func _build_dungeon() -> void:
	if _decor:
		_decor.queue_free()
	_decor = Node2D.new()
	add_child(_decor)
	move_child(_decor, $Background.get_index() + 1)
	$Background.modulate = Color(0.75, 0.75, 0.85)

	var view := get_viewport_rect().size
	var cols := ceili(view.x / TILE)
	var rows := ceili(view.y / TILE)

	# the lit middle of the room; everything towards the edges fades darker
	var court := Rect2(TILE * 4, TILE * 3, view.x - TILE * 8, view.y - TILE * 6)
	var wall_layer := Node2D.new()
	_decor.add_child(wall_layer)
	for side in [-1, 1]:
		for cell in _wall_cells(rows):
			var x: int = cell.x if side < 0 else cols - 1 - cell.x
			_wall(wall_layer, Vector2(x, cell.y))
	ArenaProps.room_light(_decor, court, Color(1.0, 0.8, 0.6))

	var props := Node2D.new()
	_decor.add_child(props)
	for side in [-1, 1]:
		var flip: bool = side > 0
		var edge: Callable = (func(tiles: float) -> float: return tiles * TILE if side < 0 else view.x - tiles * TILE)
		# moss draped over the top chunk and the steps at the bottom
		for t in [0.5, 1.5, 2.5]:
			ArenaProps.decor(props, ArenaProps.MOSS_WALL, Vector2(edge.call(t), TILE * 2 + 8), flip)
		ArenaProps.decor(props, ArenaProps.GOO_DRIP, Vector2(edge.call(3.5), TILE + 10), flip).modulate = Color(0.75, 0.9, 0.55)
		var step_y := [rows - 3, rows - 2, rows - 1]
		for i in 3:
			ArenaProps.decor(props, ArenaProps.MOSS_LEDGE, Vector2(edge.call(2.5 + i), step_y[i] * TILE + 8), flip)
		ArenaProps.decor(props, ArenaProps.MOSS_LEDGE, Vector2(edge.call(1.5), (rows - 3) * TILE + 8), flip)
		# moss creeping down the side walls
		ArenaProps.decor(props, ArenaProps.MOSS_PATCH, Vector2(edge.call(1.6), TILE * 6 + 4), flip)
		ArenaProps.decor(props, ArenaProps.MOSS_PATCH, Vector2(edge.call(1.4), view.y - TILE * 6), not flip)
		ArenaProps.decor(props, ArenaProps.MOSS_WALL, Vector2(edge.call(4.5), TILE + 8), flip)
		ArenaProps.decor(props, ArenaProps.MOSS_WALL, Vector2(edge.call(5.5), TILE + 8), flip)
		ArenaProps.decor(props, ArenaProps.MOSS_WALL, Vector2(edge.call(2.5), TILE * 4 + 8), flip)
		# vines hanging down from the top chunk
		_sprite(props, LEVEL.ROOTS_FRAME, Vector2(edge.call(2.5), TILE * 4 + 10), flip)
		_sprite(props, LEVEL.ROOTS_FRAME, Vector2(edge.call(4.5), TILE * 2 + 6), not flip)
		_sprite(props, LEVEL.ROOTS_FRAME, Vector2(edge.call(5.5), TILE + 10), flip)
		# mushrooms on the steps
		_sprite(props, LEVEL.MUSHROOM_FRAME, Vector2(edge.call(2.5), (rows - 4) * TILE + 8), flip)
		_sprite(props, LEVEL.MUSHROOM_FRAME, Vector2(edge.call(3.6), (rows - 3) * TILE + 10), not flip).scale = Vector2(0.75, 0.75)
		# a torch on each wall, halfway up
		var torch_pos := Vector2(edge.call(2.5), roundf(view.y * 0.42))
		ArenaProps.torch(props, torch_pos)
		ArenaProps.light(props, torch_pos, ArenaProps.TORCH_GLOW, 0.22, 130.0)


## the wall cells on the left side as (column, row): two tiles thick all the
## way down, a chunk across the top corner and steps up from the bottom corner
func _wall_cells(rows: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in rows:
		cells.append(Vector2i(0, y))
		cells.append(Vector2i(1, y))
	for x in [2, 3]:
		cells.append(Vector2i(x, 0))
		cells.append(Vector2i(x, 1))
	for x in [4, 5]:
		cells.append(Vector2i(x, 0))
	cells.append(Vector2i(2, 2))
	cells.append(Vector2i(2, 3))
	# steps: three tall by the wall, then two, then one
	for y in [rows - 3, rows - 2, rows - 1]:
		cells.append(Vector2i(2, y))
	for y in [rows - 2, rows - 1]:
		cells.append(Vector2i(3, y))
	cells.append(Vector2i(4, rows - 1))
	return cells


func _wall(parent: Node, cell: Vector2) -> void:
	var tex := AtlasTexture.new()
	tex.atlas = SHEET
	tex.region = WALL_REGION
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.position = cell * TILE
	# a little variety so the wall isn't one stamp repeated
	s.flip_h = (int(cell.x) + int(cell.y)) % 2 == 0
	s.modulate = Color.WHITE.darkened(0.08 * ((int(cell.x) * 7 + int(cell.y) * 3) % 3))
	parent.add_child(s)


func _sprite(parent: Node, frame: int, pos: Vector2, flip := false, hang := false) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = SHEET
	s.hframes = 4
	s.vframes = 4
	s.frame = frame
	s.flip_h = flip
	s.flip_v = hang
	s.position = pos.round()
	parent.add_child(s)
	return s
