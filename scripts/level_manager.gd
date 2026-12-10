extends Node
## Keeps track of how far into the run we are and runs the handoff between
## levels. Autoloaded as `LevelManager`.

## every level is a fresh roll of this scene -- procedural_level.gd builds the room on load
const LEVEL_SCENE := "res://scenes/levels/procedural_level.tscn"

## the boss fight: a pong match against an AI paddle
const BOSS_SCENE := "res://scenes/levels/boss_level.tscn"

## every this-many-th level is a boss fight (5, 10, 15...)
const BOSS_EVERY := 5

## beating the boss on this level wins the run
const WIN_LEVEL := 10

const MAIN_MENU: String = "res://scenes/ui/main_menu.tscn"
const SHOP_SCENE: PackedScene = preload("res://scenes/ui/shop.tscn")

## fires whenever the level number changes or a boss fight starts, so the HUD can redraw
signal level_changed(level: int, is_boss: bool)

## 1 on the first level, +1 per clear. the generator reads it to scale enemy count
var level_number: int = 1

# guards against two enemies dying on the same frame and starting two handoffs
var _changing: bool = false

# true while the boss fight is on, so beating it never leads straight into another
var _in_boss: bool = false

## which boss the boss room shows (index into its boss list), set by B. -1 =
## the boss for the zone the level is in. the boss room writes back the one it
## picked, so the next B moves on from there
var boss_pick: int = -1


## B jumps straight to a boss fight from any normal level
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_B:
		go_to_boss()


## Called by level.gd once every enemy in the level is dead, and by the boss
## level (with its own banner) once the boss is beaten
func level_cleared(banner: String = "Level clear") -> void:
	if _changing:
		return
	_changing = true

	# freeze the ball and paddle so nothing moves behind the banner
	get_tree().paused = true
	await Transition.show_banner(banner)
	await Transition.fade_out()

	if _in_boss and level_number >= WIN_LEVEL:
		await _win()
		return

	# pick an upgrade on the black screen, before the next level loads. beating
	# a boss earns a special ball instead
	var id: String
	if _in_boss:
		id = await UpgradePicker.choose(RunState.special_choices(), "Choose a special ball")
	else:
		id = await UpgradePicker.choose(RunState.picker_upgrades())
	RunState.apply_upgrade(id)
	# after a boss: the shop, with the coins the boss dropped to spend
	if _in_boss:
		await _visit_shop()

	level_number += 1
	# the level we're heading into is a boss one on 5, 10, 15...
	var boss_next := level_number % BOSS_EVERY == 0 and not _in_boss
	_in_boss = boss_next
	level_changed.emit(level_number, boss_next)
	if boss_next:
		await _swap_scene(BOSS_SCENE, "Final boss" if level_number >= WIN_LEVEL else "Boss level")
	elif level_number > 1 and LevelTheme.zone_index(level_number) != LevelTheme.zone_index(level_number - 1):
		# first level of a new zone: say where we are
		await _swap_scene(LEVEL_SCENE, LevelTheme.zone_for(level_number).name)
	else:
		await _swap_scene(LEVEL_SCENE)


## Leaves the current level for a boss fight (the B key). Only from a normal
## level or a boss fight that's being played, not menus or fades. In a boss
## fight it swaps to the next boss
func go_to_boss() -> void:
	var scene := get_tree().current_scene
	if _changing or get_tree().paused or scene == null:
		return
	if scene.scene_file_path == BOSS_SCENE:
		boss_pick += 1
		_changing = true
		get_tree().paused = true
		await _swap_scene(BOSS_SCENE, "Boss level")
		return
	if _in_boss or scene.scene_file_path != LEVEL_SCENE:
		return
	boss_pick = -1
	_changing = true
	_in_boss = true
	level_changed.emit(level_number, true)
	get_tree().paused = true
	await _swap_scene(BOSS_SCENE, "Boss level")


## Called by the main menu's Play button. Fresh run from level 1
func start_run() -> void:
	if _changing:
		return
	_changing = true

	RunState.reset_run()
	Sfx.restart_tune()
	level_number = 1
	_in_boss = false
	level_changed.emit(level_number, false)
	await _swap_scene(LEVEL_SCENE)


## Called by the death zone when the last life is lost
func game_over() -> void:
	if _changing:
		return
	_changing = true

	get_tree().paused = true
	var reached := "Boss fight on level %d" % level_number if _in_boss else "Made it to level %d" % level_number
	await Transition.show_banner("Game over", "%s, %d enemies defeated" % [reached, RunState.enemies_defeated], 1.6)
	_in_boss = false
	# roguelike rules: back to the title, the next Play starts a brand new run
	await _swap_scene(MAIN_MENU)


## The last boss is down: show the run summary on the black screen, then
## back to the title
func _win() -> void:
	await Transition.show_banner("You win!",
		"%d levels cleared, %d enemies defeated" % [level_number, RunState.enemies_defeated], 2.5)
	_in_boss = false
	await _swap_scene(MAIN_MENU)


## Called by the pause menu's Main Menu button. Gives up on the current run
func quit_to_menu() -> void:
	if _changing:
		return
	_changing = true

	_in_boss = false
	# the game is already paused under the pause menu, so just fade and swap
	await _swap_scene(MAIN_MENU)


## True while a fade or scene swap is running, so the pause menu stays out of the way
func is_changing() -> bool:
	return _changing


# fades out, swaps to any scene, fades back in and unfreezes the game.
# with an intro, that banner shows over the new scene before play starts
func _swap_scene(path: String, intro: String = "") -> void:
	# anywhere but a boss fight, B's boss choice is forgotten
	if path != BOSS_SCENE:
		boss_pick = -1
	await Transition.fade_out()

	get_tree().change_scene_to_file(path)
	# the swap happens at the end of the frame, so wait for the new tree
	await get_tree().process_frame

	await Transition.fade_in()
	if intro != "":
		await Transition.show_banner(intro)
		await Transition.hide_banner()
	get_tree().paused = false
	_changing = false


func _visit_shop() -> void:
	var shop: CanvasLayer = SHOP_SCENE.instantiate()
	get_tree().root.add_child(shop)
	await Signal(shop, &"closed")
	shop.queue_free()
