extends CanvasLayer
## "Pick 1 of 3" screen shown between levels. Autoloaded as `UpgradePicker`.
## Process mode is Always, so it works while the game is paused (same trick as Transition).

## fires when a button is clicked, carrying the chosen upgrade's id
signal picked(id: String)

@onready var buttons: Array[Button] = [
	$Layout/Choices/Choice1,
	$Layout/Choices/Choice2,
	$Layout/Choices/Choice3,
]

# the 3 upgrades currently on offer, in button order
var _options: Array = []


func _ready() -> void:
	hide()
	for i in buttons.size():
		# bind(i) tells the callback which button was pressed
		buttons[i].pressed.connect(_on_choice_pressed.bind(i))
		# the card under the mouse is the picked one, and sparkles pop out round
		# a card when it gets picked (mouse or keys)
		ButtonStyle.focus_on_hover(buttons[i])
		buttons[i].focus_entered.connect(Fx.sparkle_pop.bind(buttons[i]))


## shows 3 random picks from pool (the normal upgrades unless told otherwise),
## waits for a click, then returns the chosen id
func choose(pool: Array = RunState.UPGRADES, title: String = "Choose an upgrade") -> String:
	$Layout/Title.text = title
	_options = _roll_options(pool)
	for i in buttons.size():
		buttons[i].text = "%s\n%s" % [_options[i].name, _options[i].desc]

	show()
	_animate_in()
	# focus the first button so arrow keys + enter work without a mouse
	# (a couple of frames in, once the cards are laid out, so the sparkles
	# pop round where the card really is)
	await get_tree().process_frame
	await get_tree().process_frame
	buttons[0].grab_focus()
	var id: String = await picked
	hide()
	return id


# 3 random upgrades, never two that cancel each other out (see RunState.CONFLICTS)
func _roll_options(from: Array) -> Array:
	var pool := from.duplicate()
	pool.shuffle()
	var picked_ids: Array[String] = []
	var result := []
	for upgrade: Dictionary in pool:
		if result.size() == buttons.size():
			break
		if _conflicts_with(upgrade.id, picked_ids):
			continue
		picked_ids.append(upgrade.id)
		result.append(upgrade)
	return result


func _conflicts_with(id: String, ids: Array[String]) -> bool:
	for pair: Array in RunState.CONFLICTS:
		if id in pair:
			for other: String in pair:
				if other != id and other in ids:
					return true
	return false


func _on_choice_pressed(i: int) -> void:
	picked.emit(_options[i].id)


# the title drops in and the cards pop up one after another
func _animate_in() -> void:
	var title: Control = $Layout/Title
	title.modulate.a = 0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(title, "modulate:a", 1.0, 0.25)
	for i in buttons.size():
		var button := buttons[i]
		button.pivot_offset = button.size / 2
		button.scale = Vector2(0.6, 0.6)
		button.modulate.a = 0.0
		tween.tween_property(button, "scale", Vector2.ONE, 0.3) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.08 * i)
		tween.tween_property(button, "modulate:a", 1.0, 0.15).set_delay(0.08 * i)
