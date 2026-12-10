extends CanvasLayer
## Between-boss shop, opened by LevelManager after each boss is beaten (with the
## special ball pick), before the next level. Victor
## built the first one; this is Alissa's shop plan:
## - 5 items a visit from special balls, upgrades for the ball you hold, and
##   general upgrades (prices in RunState), no item twice, nothing maxed or owned
## - one slot is always a special ball or an upgrade for your ball, so builds
##   come together
## - the first reroll is free, then 2, 3, 4... coins
## The look (built here in code) is a classic shop list: one orange row per item, a spinning coin
## price, sparkles on the card you point at.

signal closed

const ITEM_COUNT := 5
## how much more each level of a general upgrade costs (extra lives: EXTRA_LIFE_STEP)
const PRICE_STEP := 2
const EXTRA_LIFE_STEP := 4
## how much more each level of a ball upgrade costs
const BALL_UPGRADE_STEP := 3

const COIN_SHEET := preload("res://assets/sprites/coin-Sheet.png")
const ROW_SIZE := Vector2(330, 32)
const WALL_TILE := 16
## the row's look in each state: [button art, shade]
const ROW_STYLES := {
	"normal": [ButtonStyle.BUTTON, Color.WHITE],
	"hover": [ButtonStyle.BUTTON_HOVER, Color.WHITE],
	"focus": [ButtonStyle.BUTTON_HOVER, Color.WHITE],
	"pressed": [ButtonStyle.BUTTON_PRESS, Color.WHITE],
	"disabled": [ButtonStyle.BUTTON, Color(0.55, 0.55, 0.55)],
}

const SHEET := preload("res://assets/sprites/spritesheet_base.png")
const SHEET_2 := preload("res://assets/sprites/spritesheet_base2.png")
const BALL := Rect2(32, 0, 16, 16)
const PADDLE := Rect2(2, 20, 44, 10)
## each item's picture on its card: [sheet, part of it, tint]. ball upgrades
## show their ball's art, the plain ball is tinted for the ones without their own
const ICONS := {
	"fire_ball": [SHEET, Rect2(32, 48, 16, 16), Color.WHITE],
	"hotter_fire": [SHEET, Rect2(32, 48, 16, 16), Color.WHITE],
	"split_ball": [SHEET, BALL, Color(0.55, 0.9, 1.0)],
	"bigger_split": [SHEET, BALL, Color(0.55, 0.9, 1.0)],
	"homing_ball": [SHEET_2, Rect2(0, 0, 16, 16), Color.WHITE],
	"sharper_homing": [SHEET_2, Rect2(0, 0, 16, 16), Color.WHITE],
	"poison_ball": [SHEET_2, Rect2(16, 0, 16, 16), Color.WHITE],
	"stronger_poison": [SHEET_2, Rect2(16, 0, 16, 16), Color.WHITE],
	"freeze_ball": [SHEET_2, Rect2(32, 0, 16, 16), Color.WHITE],
	"deep_freeze": [SHEET_2, Rect2(48, 0, 16, 16), Color.WHITE],
	"lucky_charm": [SHEET_2, Rect2(48, 16, 16, 16), Color.WHITE],
	"coin_magnet": [preload("res://assets/sprites/coin-Sheet.png"), Rect2(0, 0, 16, 16), Color.WHITE],
	"extra_life": [SHEET, BALL, Color.WHITE],
	"power_ball": [SHEET, BALL, Color(1.0, 0.45, 0.4)],
	"twin_ball": [SHEET, BALL, Color(1.0, 0.95, 0.6)],
	"big_paddle": [SHEET, PADDLE, Color.WHITE],
	"quick_paddle": [SHEET, PADDLE, Color(1.0, 0.85, 0.6)],
}
const CREAM := Color(0.98, 0.94, 0.86)
const INK := Color(0.1, 0.07, 0.16)
const TOO_DEAR := Color(1.0, 0.55, 0.45)

var coin_label := Label.new()
var status_label := Label.new()
var reroll_button := Button.new()
var leave_button := Button.new()
var _reroll_label := Label.new()
var _reroll_coin: TextureRect
var _reroll_price := Label.new()

var _offers: Array[Dictionary] = []
var _cards: Array[Button] = []
var _card_names: Array[Label] = []
var _card_descriptions: Array[Label] = []
var _card_prices: Array[Label] = []
var _card_coins: Array[TextureRect] = []
var _card_icons: Array[TextureRect] = []
var _rerolls_used := 0
var _bought_this_visit: Array[String] = []
var _title := Label.new()
var _coin_frame := AtlasTexture.new()
# the coin face-on, for prices on rows nobody is pointing at
var _still_coin := AtlasTexture.new()
var _coin_clock := 0.0
var _purse := HBoxContainer.new()
var _last_coins := -1


func _ready() -> void:
	# the old layout from shop.tscn is replaced by the one built below
	for child in get_children():
		child.queue_free()
	_coin_frame.atlas = COIN_SHEET
	_coin_frame.region = Rect2(0, 0, 16, 16)
	_still_coin.atlas = COIN_SHEET
	_still_coin.region = Rect2(0, 0, 16, 16)
	_build()
	reroll_button.pressed.connect(_reroll)
	leave_button.pressed.connect(_close)
	RunState.coins_changed.connect(_on_coins_changed)
	_last_coins = RunState.coins
	_roll_stock()
	_refresh()
	_animate_in()
	# a couple of frames in, once the cards are laid out, so the sparkles pop
	# round where the card really is
	await get_tree().process_frame
	await get_tree().process_frame
	_focus_first_available()


func _process(delta: float) -> void:
	# every coin on screen shares one spinning frame
	_coin_clock += delta
	var frame := int(_coin_clock * 12.0) % (COIN_SHEET.get_width() / 16)
	_coin_frame.region = Rect2(frame * 16, 0, 16, 16)


# ---- layout ----

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.025, 0.06, 0.96)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_build_dungeon()

	var layout := VBoxContainer.new()
	layout.set_anchors_preset(Control.PRESET_FULL_RECT)
	layout.offset_left = 10
	layout.offset_right = -10
	layout.offset_top = 6
	layout.offset_bottom = -8
	layout.add_theme_constant_override("separation", 0)
	add_child(layout)

	# title, with the coin count in the top right like the HUD
	var top := Control.new()
	top.custom_minimum_size.y = 40
	layout.add_child(top)
	_title.text = "Shop"
	_style_heading(_title, 32)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	top.add_child(_title)
	var purse := _purse
	purse.add_theme_constant_override("separation", 1)
	purse.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	purse.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	purse.alignment = BoxContainer.ALIGNMENT_END
	purse.offset_top = 6
	purse.add_child(_coin_icon())
	_style_heading(coin_label, 16)
	purse.add_child(coin_label)
	top.add_child(purse)

	layout.add_child(_gap(4))

	# the shelf: one wide row per item, like a shop list
	var shelf := VBoxContainer.new()
	shelf.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	shelf.add_theme_constant_override("separation", 3)
	layout.add_child(shelf)
	for i in ITEM_COUNT:
		shelf.add_child(_make_row(i))

	layout.add_child(_gap(0, true))

	# reroll on the left, what just happened in the middle, leave on the right
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	layout.add_child(footer)
	footer.add_child(reroll_button)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_small(status_label, 12, CREAM)
	footer.add_child(status_label)
	footer.add_child(leave_button)
	for b: Button in [reroll_button, leave_button]:
		b.custom_minimum_size = Vector2(120, 34)
		b.add_theme_font_size_override("font_size", 18)
		b.focus_mode = Control.FOCUS_ALL
		b.focus_entered.connect(_clear_swap_note)
		ButtonStyle.focus_on_hover(b)
	ButtonStyle.make_quiet(reroll_button)
	# "Reroll", then a coin, then the cost, like the prices on the shelf
	var reroll_inside := HBoxContainer.new()
	reroll_inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reroll_inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	reroll_inside.offset_top = ButtonStyle.TEXT_NUDGE_Y / 2.0
	reroll_inside.alignment = BoxContainer.ALIGNMENT_CENTER
	reroll_inside.add_theme_constant_override("separation", 4)
	reroll_button.add_child(reroll_inside)
	for label: Label in [_reroll_label, _reroll_price]:
		_style_heading(label, 18)
		label.add_theme_color_override("font_color", ButtonStyle.TEXT)
		label.add_theme_color_override("font_outline_color", ButtonStyle.QUIET_OUTLINE)
		label.add_theme_constant_override("outline_size", 6)
	reroll_inside.add_child(_reroll_label)
	_reroll_coin = _coin_icon()
	reroll_inside.add_child(_reroll_coin)
	reroll_inside.add_child(_reroll_price)
	leave_button.text = "Onward!"


# one shelf row: a wide orange button with the item's picture, its name and
# what it does, and its price on the right by a spinning coin
func _make_row(index: int) -> Button:
	var row := Button.new()
	row.custom_minimum_size = ROW_SIZE
	row.focus_mode = Control.FOCUS_ALL
	for state: String in ROW_STYLES:
		row.add_theme_stylebox_override(state, _row_box(ROW_STYLES[state][0], ROW_STYLES[state][1]))
	row.pressed.connect(_buy_item.bind(index))
	ButtonStyle.focus_on_hover(row)
	row.focus_entered.connect(_on_card_focused.bind(row))
	row.focus_exited.connect(_on_card_unfocused.bind(row))

	var inside := HBoxContainer.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 8
	inside.offset_right = -10
	inside.offset_top = 2
	inside.offset_bottom = -2
	inside.add_theme_constant_override("separation", 6)
	row.add_child(inside)

	# the item's picture, from the game's own art (see ICONS)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(34, 0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(icon)
	_card_icons.append(icon)

	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", -1)
	inside.add_child(words)

	var name_label := Label.new()
	_style_heading(name_label, 14)
	name_label.add_theme_color_override("font_outline_color", ButtonStyle.OUTLINE)
	words.add_child(name_label)
	_card_names.append(name_label)

	var description_label := Label.new()
	_style_small(description_label, 10, Color(0.36, 0.16, 0.06))
	description_label.add_theme_constant_override("outline_size", 0)
	words.add_child(description_label)
	_card_descriptions.append(description_label)

	var price := HBoxContainer.new()
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price.alignment = BoxContainer.ALIGNMENT_END
	price.custom_minimum_size.x = 40
	price.add_theme_constant_override("separation", 1)
	var coin := _coin_icon()
	price.add_child(coin)
	# the price coin sits still until its row is pointed at, then spins
	coin.texture = _still_coin
	row.focus_entered.connect(func() -> void: coin.texture = _coin_frame)
	row.focus_exited.connect(func() -> void: coin.texture = _still_coin)
	_card_coins.append(coin)
	var price_label := Label.new()
	_style_heading(price_label, 16)
	price_label.add_theme_color_override("font_outline_color", ButtonStyle.OUTLINE)
	price_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	price.add_child(price_label)
	_card_prices.append(price_label)
	inside.add_child(price)

	_cards.append(row)
	return row


# the button art at its own size (thinner rim than the other buttons), so a
# row stays slim enough for five to fit on screen
func _row_box(tex: Texture2D, shade: Color) -> StyleBoxTexture:
	var b := StyleBoxTexture.new()
	b.texture = tex
	b.texture_margin_left = ButtonStyle.RIM
	b.texture_margin_top = ButtonStyle.RIM
	b.texture_margin_right = ButtonStyle.RIM
	b.texture_margin_bottom = ButtonStyle.RIM
	b.modulate_color = shade
	return b


# the shop's room, from the levels' own art: stone walls down both sides,
# moss and chains on them and a flickering torch on each
func _build_dungeon() -> void:
	var room := Node2D.new()
	add_child(room)
	var view := Vector2(480, 270)
	var rows := ceili(view.y / WALL_TILE)
	var cols := ceili(view.x / WALL_TILE)
	for y in rows:
		for x in [0, 1, cols - 2, cols - 1]:
			var tex := AtlasTexture.new()
			tex.atlas = SHEET
			tex.region = Rect2(0, 0, 16, 16)
			var wall := Sprite2D.new()
			wall.texture = tex
			wall.centered = false
			wall.position = Vector2(x, y) * WALL_TILE
			wall.flip_h = (x + y) % 2 == 0
			# darker towards the top and bottom, away from the torches
			var edge := absf(y - rows / 2.0) / (rows / 2.0)
			wall.modulate = Color.WHITE.darkened(0.35 + 0.35 * edge)
			room.add_child(wall)
	var dull := Color(0.6, 0.6, 0.6)
	for side in [-1, 1]:
		var flip: bool = side > 0
		var x := 24.0 if side < 0 else view.x - 24.0
		ArenaProps.decor(room, ArenaProps.MOSS_WALL, Vector2(x, 8), flip).modulate = dull
		ArenaProps.decor(room, ArenaProps.MOSS_PATCH, Vector2(x - 6 * side, 190), flip).modulate = dull
		ArenaProps.decor(room, ArenaProps.CHAIN, Vector2(x + 4 * side, 40), flip).modulate = dull
		var torch_pos := Vector2(x, 116)
		ArenaProps.torch(room, torch_pos)
		ArenaProps.light(room, torch_pos, ArenaProps.TORCH_GLOW, 0.18, 110.0)


func _on_card_unfocused(card: Button) -> void:
	_tween_icon(_card_icons[_cards.find(card)], 1.0)


# the picture on the pointed-at row grows, the others settle back
func _tween_icon(icon: TextureRect, size: float) -> void:
	icon.pivot_offset = icon.size / 2
	var tween := icon.create_tween()
	tween.tween_property(icon, "scale", Vector2(size, size), 0.15) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# a quick shake, for a row you can't afford
func _shake(node: Control) -> void:
	var tween := node.create_tween()
	var home := node.position.x
	for offset: float in [-4.0, 4.0, -3.0, 2.0, 0.0]:
		tween.tween_property(node, "position:x", home + offset, 0.04)


# grows and flashes for a moment, like the HUD's counters do
func _pop(node: Control, flash: Color, size := 1.3) -> void:
	node.pivot_offset = node.size / 2
	node.scale = Vector2(size, size)
	node.modulate = flash
	var tween := node.create_tween().set_parallel()
	tween.tween_property(node, "scale", Vector2.ONE, 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "modulate", Color.WHITE, 0.4)


func _coin_icon() -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = _coin_frame
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _style_heading(label: Label, size: int) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", CREAM)
	label.add_theme_color_override("font_outline_color", INK)
	label.add_theme_constant_override("outline_size", 6 if size >= 24 else 4)
	if size >= 24:
		label.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.1, 0.8))
		label.add_theme_constant_override("shadow_offset_y", 2)
		label.add_theme_constant_override("shadow_offset_x", 0)


func _style_small(label: Label, size: int, color: Color) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", INK)
	label.add_theme_constant_override("outline_size", 3)


func _gap(height: int, grow := false) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if grow:
		gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return gap


# the title fades in and the rows slide in one after another
func _animate_in() -> void:
	_title.modulate.a = 0.0
	for row in _cards:
		row.modulate.a = 0.0
	# a frame in, once the rows have their size and place
	await get_tree().process_frame
	var tween := create_tween().set_parallel()
	tween.tween_property(_title, "modulate:a", 1.0, 0.25)
	for i in _cards.size():
		var row := _cards[i]
		var spot := row.position
		row.position.x = spot.x + 40
		# sold rows come back faded
		var alpha := 0.45 if row.disabled and _card_prices[i].text.is_empty() else 1.0
		tween.tween_property(row, "position:x", spot.x, 0.25) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.05 * i)
		tween.tween_property(row, "modulate:a", alpha, 0.15).set_delay(0.05 * i)


func _on_card_focused(card: Button) -> void:
	if not card.disabled:
		Fx.sparkle_pop(card)
		_tween_icon(_card_icons[_cards.find(card)], 1.2)
	# a special ball swaps out the one you hold, so say which
	var i := _cards.find(card)
	if i < _offers.size() and _offers[i] in RunState.SPECIAL_BALLS and not RunState.specials.is_empty():
		status_label.text = "Swaps out your %s" % RunState.get_upgrade(RunState.specials[0]).name.to_lower()
	elif status_label.text.begins_with("Swaps out"):
		status_label.text = "Buy upgrades, or save your coins"


# ---- stock and buying ----

func _roll_stock() -> void:
	var pool := _stock_pool()
	pool.shuffle()
	_offers.clear()
	# one slot always holds a special ball or an upgrade for the ball you hold
	for item: Dictionary in pool:
		if _is_ball_item(item):
			_offers.append(item)
			break
	for item: Dictionary in pool:
		if _offers.size() == ITEM_COUNT:
			break
		if not item in _offers:
			_offers.append(item)
	_offers.shuffle()


# everything the shop could put on the shelf right now
func _stock_pool() -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	for item: Dictionary in RunState.SPECIAL_BALLS + RunState.BALL_UPGRADES + RunState.UPGRADES:
		if item.has("price") and _is_available(item) and not (item.id in _bought_this_visit):
			pool.append(item)
	return pool


func _is_ball_item(item: Dictionary) -> bool:
	return item in RunState.SPECIAL_BALLS or item in RunState.BALL_UPGRADES


# not the special ball you already hold, ball upgrades only for the ball you
# hold, and nothing past its top level
func _is_available(item: Dictionary) -> bool:
	if item in RunState.SPECIAL_BALLS:
		return not RunState.has_special(item.id)
	if item.has("for") and not RunState.has_special(item.for):
		return false
	return _level_of(item.id) < int(item.get("max", RunState.MAX_LEVEL))


# how many of this upgrade the run has (extra lives: how many were bought here)
func _level_of(id: String) -> int:
	return RunState.extra_life_purchases if id == "extra_life" else RunState.level_of(id)


func _item_price(item: Dictionary) -> int:
	var base: int = item.price
	if item in RunState.SPECIAL_BALLS:
		return base
	if item in RunState.BALL_UPGRADES:
		return base + _level_of(item.id) * BALL_UPGRADE_STEP
	var step := EXTRA_LIFE_STEP if item.id == "extra_life" else PRICE_STEP
	return base + _level_of(item.id) * step


# ball upgrades show the level they'd be in roman numerals from the second
# one on (Deep freeze, Deep freeze II, Deep freeze III)
func _item_name(item: Dictionary) -> String:
	if not item in RunState.BALL_UPGRADES:
		return item.name
	var next := _level_of(item.id) + 1
	return item.name if next == 1 else "%s %s" % [item.name, RunState.roman(next)]


func _show_icon(icon: TextureRect, id: String) -> void:
	if not ICONS.has(id):
		icon.texture = null
		return
	var art := AtlasTexture.new()
	art.atlas = ICONS[id][0]
	art.region = ICONS[id][1]
	icon.texture = art
	icon.modulate = ICONS[id][2]


func _reroll_cost() -> int:
	return 0 if _rerolls_used == 0 else _rerolls_used + 1


func _refresh() -> void:
	coin_label.text = "%d" % RunState.coins
	for i in ITEM_COUNT:
		var card := _cards[i]
		var has_item := i < _offers.size() and not _offers[i].is_empty()
		card.visible = i < _offers.size()
		if not has_item:
			# bought this visit: the card stays, marked sold
			_card_names[i].text = "Sold"
			_card_descriptions[i].text = ""
			_card_prices[i].text = ""
			_card_coins[i].visible = false
			_card_icons[i].texture = null
			card.disabled = true
			card.modulate = Color(1, 1, 1, 0.45)
			continue
		var item := _offers[i]
		var price := _item_price(item)
		# buying a new special ball can leave another ball's upgrade on the shelf
		var affordable := RunState.coins >= price and _is_available(item)
		_card_names[i].text = _item_name(item)
		_show_icon(_card_icons[i], item.id)
		_card_descriptions[i].text = item.desc.replace("\n", " ")
		_card_prices[i].text = "%d" % price
		_card_prices[i].add_theme_color_override("font_color", CREAM if affordable else TOO_DEAR)
		_card_coins[i].visible = true
		card.disabled = not affordable
		card.modulate = Color.WHITE
	var cost := _reroll_cost()
	_reroll_label.text = "Reroll free" if cost == 0 else "Reroll"
	_reroll_coin.visible = cost > 0
	_reroll_price.visible = cost > 0
	_reroll_price.text = str(cost)
	reroll_button.disabled = _eligible_count() <= 1 or (cost > 0 and RunState.coins < cost)
	# the words inside dim with the button when it can't be used
	reroll_button.get_child(0).modulate = Color(0.65, 0.65, 0.65) if reroll_button.disabled else Color.WHITE
	if _eligible_count() == 0:
		status_label.text = "That's everything for now"
	elif status_label.text.is_empty():
		status_label.text = "Buy upgrades, or save your coins"
	# cards you can't buy can't be picked (mouse or keys), so the hover look
	# only ever lands on one you can afford
	var owner := get_viewport().gui_get_focus_owner()
	for b: Button in _cards + [reroll_button]:
		b.focus_mode = Control.FOCUS_NONE if b.disabled else Control.FOCUS_ALL
	if owner is Button and owner.disabled:
		_focus_first_available()


func _eligible_count() -> int:
	return _stock_pool().size()


func _buy_item(index: int) -> void:
	if index >= _offers.size() or _offers[index].is_empty():
		return
	var item := _offers[index]
	var id: String = item.id
	var price := _item_price(item)
	if not RunState.spend_coins(price):
		status_label.text = "Not enough coins"
		_shake(_cards[index])
		_pop(_card_prices[index], TOO_DEAR, 1.4)
		return
	# coins and sparks fly off the row as it sells
	var row := _cards[index]
	var icon := _card_icons[index]
	Fx.burst(self, row.global_position + row.size / 2, Color(1.0, 0.8, 0.3), 24, 120.0, Vector2(row.size.x / 2 - 10, 4))
	Fx.burst(self, icon.global_position + icon.size / 2, CREAM, 10, 80.0)
	_pop(row, Color(1.6, 1.5, 1.2), 1.06)
	RunState.apply_upgrade(id)
	if id == "extra_life":
		RunState.extra_life_purchases += 1
	_bought_this_visit.append(id)
	_offers[index] = {}
	Sfx.play(&"chest_unlock")
	status_label.text = "%s bought!" % item.name
	_refresh()
	_focus_first_available()


func _reroll() -> void:
	var cost := _reroll_cost()
	if cost > 0 and not RunState.spend_coins(cost):
		status_label.text = "Not enough coins to reroll"
		return
	_rerolls_used += 1
	reroll_button.disabled = true
	Sfx.play(&"chest_open")
	# the old stock slides off before the new stock slides on
	var out := create_tween().set_parallel()
	for i in _cards.size():
		out.tween_property(_cards[i], "position:x", _cards[i].position.x - 40, 0.15) \
			.set_ease(Tween.EASE_IN).set_delay(0.03 * i)
		out.tween_property(_cards[i], "modulate:a", 0.0, 0.15).set_delay(0.03 * i)
	await out.finished
	_roll_stock()
	status_label.text = "New stock!"
	_refresh()
	# put the rows back where the shelf keeps them, for the slide in
	_cards[0].get_parent().queue_sort()
	_animate_in()
	_focus_first_available()


func _on_coins_changed(coins: int) -> void:
	# the purse pops gold when coins come in, red when they're spent
	if _last_coins >= 0 and coins != _last_coins:
		_pop(_purse, Color(1.0, 0.85, 0.4) if coins > _last_coins else TOO_DEAR)
	_last_coins = coins
	_refresh()


func _focus_first_available() -> void:
	for card in _cards:
		if card.visible and not card.disabled:
			card.grab_focus()
			return
	leave_button.grab_focus()


func _close() -> void:
	closed.emit()


# the "Swaps out your..." note only makes sense while a special ball is picked
func _clear_swap_note() -> void:
	if status_label.text.begins_with("Swaps out"):
		status_label.text = "Buy upgrades, or save your coins"
