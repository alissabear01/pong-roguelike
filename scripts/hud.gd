extends CanvasLayer
## always-on-screen run info. autoloaded as 'HUD', so every level gets it for free.
## top left: lives, with the upgrades taken so far underneath. top right: the level

## colour of the small upgrade list, a bit dimmer than the lives so it doesn't shout
@export var upgrades_color := Color(0.85, 0.8, 0.7, 0.8)
## colour of the level label on a boss level
@export var boss_color := Color(1.0, 0.45, 0.4)

@onready var lives_label: Label = $Lives/LivesLabel

# built in code so hud.tscn doesn't need editing
var _level_label := Label.new()
var _upgrades_label := Label.new()
# lucky charm: a clover and how many free misses are left this level
var _luck := HBoxContainer.new()
var _luck_label := Label.new()
# coins: a spinning coin and how many the run has, top right under the level
var _coins := HBoxContainer.new()
var _coins_label := Label.new()
var _coin_icon := TextureRect.new()
# last lives count shown, so a change can flash red (lost) or green (gained)
var _shown_lives := -1

func _ready() -> void:
	_level_label.add_theme_font_size_override("font_size", 16)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_level_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_level_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_level_label.offset_left = -120
	_level_label.offset_right = -6
	_level_label.offset_top = 4
	add_child(_level_label)

	_upgrades_label.add_theme_font_size_override("font_size", 16)
	_upgrades_label.add_theme_color_override("font_color", upgrades_color)
	_upgrades_label.position = Vector2(6, 20)
	add_child(_upgrades_label)

	_build_luck()
	_build_coins()
	RunState.coins_changed.connect(_on_coins_changed)
	RunState.lives_changed.connect(_on_lives_changed)
	RunState.saves_changed.connect(_on_saves_changed)
	RunState.upgrades_changed.connect(_on_upgrades_changed)
	LevelManager.level_changed.connect(_on_level_changed)
	#draw once now, since RunState already emitted before we were listening
	_on_lives_changed(RunState.lives)
	_on_saves_changed(RunState.saves_left)
	_on_coins_changed(RunState.coins)
	_on_upgrades_changed()
	_on_level_changed(LevelManager.level_number, false)

func _on_lives_changed(lives: int) -> void:
	lives_label.text = "x%d" % lives
	if _shown_lives >= 0 and lives != _shown_lives:
		_pop($Lives, Color(1.0, 0.35, 0.3) if lives < _shown_lives else Color(0.5, 1.0, 0.5))
	_shown_lives = lives

## one short line per upgrade, with a count when it's been taken more than once
func _on_upgrades_changed() -> void:
	var lines: PackedStringArray = []
	for id: String in RunState.taken:
		# lucky charm has its own clover row above the list
		if id == "lucky_charm":
			continue
		var count: int = RunState.taken[id]
		var upgrade: Dictionary = RunState.get_upgrade(id)
		var upgrade_name: String = upgrade.get("name", id)
		# ball upgrades show their level (Deep freeze II), others how many (x2)
		if upgrade in RunState.BALL_UPGRADES and count > 1:
			lines.append("%s %s" % [upgrade_name, RunState.roman(count)])
		else:
			lines.append(upgrade_name if count == 1 else "%s x%d" % [upgrade_name, count])
	_upgrades_label.text = "\n".join(lines)
	if not lines.is_empty():
		_pop(_upgrades_label, Color(1.6, 1.5, 1.2))

func _on_level_changed(level: int, is_boss: bool) -> void:
	_level_label.text = "Boss fight" if is_boss else "Level %d" % level
	_pop(_level_label, Color(1.6, 1.6, 1.6))
	if is_boss:
		_level_label.add_theme_color_override("font_color", boss_color)
	else:
		_level_label.remove_theme_color_override("font_color")


# a quick swell and colour flash on part of the HUD, so changes get noticed
func _pop(node: Control, flash: Color) -> void:
	node.pivot_offset = node.size / 2
	node.scale = Vector2(1.3, 1.3)
	node.modulate = flash
	var tween := node.create_tween().set_parallel()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(node, "scale", Vector2.ONE, 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "modulate", Color.WHITE, 0.4)


const SHEET_2 := preload("res://assets/sprites/spritesheet_base2.png")
## where Alissa's clover icon sits in spritesheet_base2.png
const CLOVER_REGION := Rect2(48, 16, 16, 16)
# px the upgrade list sits below the top, with and without the clover row above it
const UPGRADES_Y := 20.0
const UPGRADES_Y_WITH_LUCK := 38.0


func _build_luck() -> void:
	var clover := TextureRect.new()
	var icon := AtlasTexture.new()
	icon.atlas = SHEET_2
	icon.region = CLOVER_REGION
	clover.texture = icon
	clover.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_luck.add_child(clover)
	_luck_label.add_theme_font_size_override("font_size", 16)
	_luck.add_child(_luck_label)
	_luck.position = Vector2(2, 18)
	add_child(_luck)


## shows the clover only once lucky charm has been taken. dims it when this
## level's free misses are used up, and pops it when one is spent
func _on_saves_changed(saves_left: int) -> void:
	var has_luck := RunState.free_saves > 0
	_luck.visible = has_luck
	_upgrades_label.position.y = UPGRADES_Y_WITH_LUCK if has_luck else UPGRADES_Y
	if not has_luck:
		return
	_luck_label.text = "x%d lucky charm" % saves_left
	if saves_left > 0:
		_pop(_luck, Color(1.4, 1.6, 1.2))
	else:
		_luck.modulate = Color(1, 1, 1, 0.4)


# ---- coins ----

const COIN_SHEET := preload("res://assets/sprites/coin-Sheet.png")
const COIN_FRAMES := 12
## spin speed of the coins, frames per second
@export var coin_spin_fps: float = 14.0
## how far (px) dropped coins jump out before flying up to the counter
@export var coin_pop_distance: float = 14.0
## seconds a dropped coin takes to fly up to the counter
@export var coin_fly_time: float = 0.45

var _coin_clock := 0.0
var _coin_frame := AtlasTexture.new()


func _build_coins() -> void:
	_coin_frame.atlas = COIN_SHEET
	_coin_frame.region = Rect2(0, 0, 16, 16)
	_coin_icon.texture = _coin_frame
	_coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_coins.add_child(_coin_icon)
	_coins_label.add_theme_font_size_override("font_size", 16)
	_coins.add_child(_coins_label)
	_coins.add_theme_constant_override("separation", 0)
	_coins.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_coins.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_coins.alignment = BoxContainer.ALIGNMENT_END
	_coins.offset_left = -80
	_coins.offset_right = -4
	_coins.offset_top = 20
	add_child(_coins)


func _process(delta: float) -> void:
	_coin_clock += delta
	_coin_frame.region.position.x = (int(_coin_clock * coin_spin_fps) % COIN_FRAMES) * 16.0


func _on_coins_changed(coins: int) -> void:
	_coins_label.text = "x%d" % coins


## drops count coins where something died (a world position). they hop out,
## then fly up to the counter, and each one counts as it lands
func drop_coins(world_pos: Vector2, count: int) -> void:
	var screen_pos := get_viewport().get_canvas_transform() * world_pos
	for i in count:
		var coin := Sprite2D.new()
		coin.texture = COIN_SHEET
		coin.hframes = COIN_FRAMES
		coin.frame = randi() % COIN_FRAMES
		coin.position = screen_pos
		add_child(coin)
		var hop := screen_pos + Vector2.from_angle(randf() * TAU) * coin_pop_distance * randf_range(0.6, 1.0)
		var tween := coin.create_tween()
		# keeps flying while the game pauses for a banner, so a boss's coins
		# land in time to spend in the shop after it
		tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tween.tween_property(coin, "position", hop, 0.22) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_interval(0.08 * i)
		# aim at the icon as it is when the coin sets off
		tween.tween_method(func(t: float) -> void:
			coin.position = hop.lerp(_coin_icon.global_position + _coin_icon.size / 2, t)
			coin.frame = int((_coin_clock + t) * coin_spin_fps) % COIN_FRAMES,
			0.0, 1.0, coin_fly_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(func() -> void:
			RunState.add_coins(1)
			_pop(_coins, Color(1.6, 1.4, 0.8))
			coin.queue_free())
