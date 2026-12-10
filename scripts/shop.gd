extends CanvasLayer
## Between-boss shop. It only sells upgrades the run already knows how to apply.

signal closed

const ITEM_COUNT := 5
const BASE_PRICES := {
	"fast_ball": 6,
	"slow_ball": 6,
	"big_paddle": 5,
	"big_ball": 5,
	"power_ball": 7,
	"quick_paddle": 4,
	"twin_ball": 9,
	"lucky_charm": 6,
	"extra_life": 8,
}
const MAX_LEVELS := {
	"fast_ball": 3,
	"slow_ball": 3,
	"big_paddle": 3,
	"big_ball": 3,
	"power_ball": 3,
	"quick_paddle": 3,
	"twin_ball": 3,
	"lucky_charm": 3,
	"extra_life": 3,
}
const PRICE_STEP := 2
const EXTRA_LIFE_PRICE_STEP := 4

@onready var coin_label: Label = $Center/Panel/Layout/Header/Coins
@onready var cards: GridContainer = $Center/Panel/Layout/Cards
@onready var reroll_button: Button = $Center/Panel/Layout/Footer/Reroll
@onready var status_label: Label = $Center/Panel/Layout/Footer/Status
@onready var leave_button: Button = $Center/Panel/Layout/Footer/Continue

var _offers: Array[Dictionary] = []
var _card_names: Array[Label] = []
var _card_descriptions: Array[Label] = []
var _card_buttons: Array[Button] = []
var _rerolls_used := 0
var _bought_this_visit: Array[String] = []


func _ready() -> void:
	for i in ITEM_COUNT:
		_add_card(i)
	reroll_button.pressed.connect(_reroll)
	leave_button.pressed.connect(_close)
	RunState.coins_changed.connect(_on_coins_changed)
	_roll_stock()
	_refresh()
	_focus_first_available()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_close()
		get_viewport().set_input_as_handled()


func _add_card(index: int) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(82, 130)
	cards.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 4)
	panel.add_child(layout)

	var name_label := Label.new()
	name_label.custom_minimum_size.y = 30
	name_label.add_theme_font_size_override("font_size", 12)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(name_label)
	_card_names.append(name_label)

	var description_label := Label.new()
	description_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	description_label.add_theme_font_size_override("font_size", 10)
	description_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(description_label)
	_card_descriptions.append(description_label)

	var buy_button := Button.new()
	buy_button.custom_minimum_size.y = 24
	buy_button.add_theme_font_size_override("font_size", 10)
	buy_button.pressed.connect(_buy_item.bind(index))
	layout.add_child(buy_button)
	_card_buttons.append(buy_button)


func _roll_stock() -> void:
	var pool: Array[Dictionary] = []
	for item: Dictionary in RunState.UPGRADES:
		if _is_available(item.id) and not (item.id in _bought_this_visit):
			pool.append(item)
	pool.shuffle()
	_offers.clear()
	for i in mini(ITEM_COUNT, pool.size()):
		_offers.append(pool[i])


func _is_available(id: String) -> bool:
	var level := RunState.extra_life_purchases if id == "extra_life" else int(RunState.taken.get(id, 0))
	if level >= int(MAX_LEVELS.get(id, 1)):
		return false
	for pair: Array in RunState.CONFLICTS:
		if id in pair:
			for other: String in pair:
				if other != id and int(RunState.taken.get(other, 0)) > 0:
					return false
	return true


func _item_price(item: Dictionary) -> int:
	var id: String = item.id
	var level := RunState.extra_life_purchases if id == "extra_life" else int(RunState.taken.get(id, 0))
	var step := EXTRA_LIFE_PRICE_STEP if id == "extra_life" else PRICE_STEP
	return int(BASE_PRICES.get(id, 5)) + level * step


func _refresh() -> void:
	coin_label.text = "Coins: %d" % RunState.coins
	for i in ITEM_COUNT:
		var has_item := i < _offers.size() and not _offers[i].is_empty()
		_card_names[i].visible = has_item
		_card_descriptions[i].visible = has_item
		_card_buttons[i].visible = has_item
		if not has_item:
			continue
		var item := _offers[i]
		var price := _item_price(item)
		_card_names[i].text = item.name
		_card_descriptions[i].text = item.desc.replace("\n", " ")
		_card_buttons[i].text = "%d coins" % price
		_card_buttons[i].disabled = RunState.coins < price
	var reroll_cost := 0 if _rerolls_used == 0 else _rerolls_used + 1
	reroll_button.text = "Free reroll" if reroll_cost == 0 else "Reroll (%d)" % reroll_cost
	reroll_button.disabled = _eligible_count() <= 1 or (reroll_cost > 0 and RunState.coins < reroll_cost)
	if _eligible_count() == 0:
		status_label.text = "No more upgrades available this visit."
	elif status_label.text.is_empty():
		status_label.text = "Choose an upgrade, or save your coins."


func _eligible_count() -> int:
	var count := 0
	for item: Dictionary in RunState.UPGRADES:
		if _is_available(item.id) and not (item.id in _bought_this_visit):
			count += 1
	return count


func _buy_item(index: int) -> void:
	if index >= _offers.size() or _offers[index].is_empty():
		return
	var item := _offers[index]
	var id: String = item.id
	var price := _item_price(item)
	if not RunState.spend_coins(price):
		status_label.text = "Not enough coins."
		return
	RunState.apply_upgrade(id)
	_bought_this_visit.append(id)
	_offers[index] = {}
	status_label.text = "%s purchased." % item.name
	_refresh()


func _reroll() -> void:
	var cost := 0 if _rerolls_used == 0 else _rerolls_used + 1
	if cost > 0 and not RunState.spend_coins(cost):
		status_label.text = "Not enough coins to reroll."
		return
	_rerolls_used += 1
	_roll_stock()
	status_label.text = "New stock rolled."
	_refresh()


func _on_coins_changed(_coins: int) -> void:
	_refresh()


func _focus_first_available() -> void:
	for button in _card_buttons:
		if button.visible and not button.disabled:
			button.grab_focus()
			return
	leave_button.grab_focus()


func _close() -> void:
	closed.emit()
