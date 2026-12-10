extends Node
## everything that lasts for one whole run: lives, upgrades
## autoloaded as 'RunState', so it survives scene changes between levels

## fires whenever lives go up or down, so the HUD can redraw
signal lives_changed(lives: int)

## fires whenever an upgrade is taken, so the HUD can redraw its list
signal upgrades_changed

## fires when the lucky charm saves left this level change, for the HUD clover
signal saves_changed(saves_left: int)
## fires when the coin count changes, for the HUD (and the shop)
signal coins_changed(coins: int)

const STARTING_LIVES: int = 3

## every upgrade the picker can offer (it shows 3 of these at random).
## add a new one here + a match branch in apply_upgrade()
const UPGRADES: Array[Dictionary] = [
	{"id": "fast_ball", "name": "Fast ball", "desc": "Ball 20% faster"},
	{"id": "slow_ball", "name": "Slow ball", "desc": "Ball 20% slower"},
	{"id": "big_paddle", "name": "Big paddle", "desc": "Paddle 25% wider"},
	{"id": "big_ball", "name": "Big ball", "desc": "Ball 25% bigger"},
	{"id": "power_ball", "name": "Power ball", "desc": "1 more damage"},
	{"id": "quick_paddle", "name": "Quick paddle", "desc": "Paddle 25% faster"},
	{"id": "twin_ball", "name": "Twin ball", "desc": "Extra ball\neach level"},
	{"id": "lucky_charm", "name": "Lucky charm", "desc": "1 free miss\neach level"},
	# instant ones happen once and don't show in the HUD list
	{"id": "extra_life", "name": "Extra life", "desc": "1 more life", "instant": true},
]

## special balls, only offered after a boss fight. each changes how every ball behaves
const SPECIAL_BALLS: Array[Dictionary] = [
	{"id": "fire_ball", "name": "Fire ball", "desc": "Burns through\nand sets alight"},
	{"id": "split_ball", "name": "Split ball", "desc": "Splits in two\non a kill"},
	{"id": "homing_ball", "name": "Homing ball", "desc": "Curves toward\nenemies"},
	{"id": "poison_ball", "name": "Poison ball", "desc": "Poisons enemies\nfor 2 more damage"},
	{"id": "freeze_ball", "name": "Freeze ball", "desc": "Freezes enemies,\nfrozen take +1"},
]

## pairs of upgrades that cancel each other out, so the picker never offers both at once
const CONFLICTS: Array[Array] = [["fast_ball", "slow_ball"]]

var lives: int
## extra-life purchases stay out of the upgrade HUD, but increase shop price
var extra_life_purchases: int = 0

## 1.0 = normal. the ball and paddle multiply by these when a level loads
var ball_speed_mult: float
var paddle_width_mult: float
var ball_size_mult: float
## extra damage every ball does on top of its own
var ball_damage_bonus: int
## 1.0 = normal paddle slide speed
var paddle_speed_mult: float
## extra balls that join at the start of every level
var extra_balls: int
## lost balls each level that cost no life (lucky charm), and how many are left this level
var free_saves: int
var saves_left: int
## ids of the special balls picked after boss fights
var specials: Array[String] = []

## how many times each upgrade has been taken this run, by id. the HUD lists these
var taken: Dictionary = {}

## enemies killed this run, for the game over summary
var enemies_defeated: int = 0

## coins picked up this run. enemies and chests drop them; the shop spends them
var coins: int = 0

func _ready() -> void:
	reset_run()


## puts everything back to a fresh run. called at startup and when Play starts a run
func reset_run() -> void:
	lives = STARTING_LIVES
	ball_speed_mult = 1.0
	paddle_width_mult = 1.0
	ball_size_mult = 1.0
	ball_damage_bonus = 0
	paddle_speed_mult = 1.0
	extra_balls = 0
	free_saves = 0
	saves_left = 0
	specials = []
	taken = {}
	enemies_defeated = 0
	coins = 0
	extra_life_purchases = 0
	lives_changed.emit(lives)
	saves_changed.emit(saves_left)
	upgrades_changed.emit()
	coins_changed.emit(coins)

## called by every level as it starts, to refill the per-level lucky charm saves
func start_level() -> void:
	saves_left = free_saves
	saves_changed.emit(saves_left)

## uses up a lucky charm save if there is one. true means the ball is saved
func use_save() -> bool:
	if saves_left <= 0:
		return false
	saves_left -= 1
	saves_changed.emit(saves_left)
	return true

## takes a life away. returns true if that was the last one
func lose_life() -> bool:
	lives -= 1
	lives_changed.emit(lives)
	return lives <= 0

## the upgrade's entry in UPGRADES or SPECIAL_BALLS, or an empty dictionary for an unknown id
func get_upgrade(id: String) -> Dictionary:
	for upgrade in UPGRADES + SPECIAL_BALLS:
		if upgrade.id == id:
			return upgrade
	return {}

## true if a special ball with this id has been picked this run
func has_special(id: String) -> bool:
	return id in specials

## applies an upgrade by its id. upgrades stack, so taking big_paddle twice makes it even wider
func apply_upgrade(id: String) -> void:
	match id:
		"fast_ball":
			ball_speed_mult *= 1.2
		"slow_ball":
			ball_speed_mult *= 0.8
		"big_paddle":
			paddle_width_mult *= 1.25
		"big_ball":
			ball_size_mult *= 1.25
		"power_ball":
			ball_damage_bonus += 1
		"quick_paddle":
			paddle_speed_mult *= 1.25
		"twin_ball":
			extra_balls += 1
		"lucky_charm":
			free_saves += 1
			# usable straight away in the level that's coming up
			saves_left += 1
			saves_changed.emit(saves_left)
		"fire_ball", "split_ball", "homing_ball", "poison_ball", "freeze_ball":
			specials.append(id)
		"extra_life":
			lives += 1
			extra_life_purchases += 1
			lives_changed.emit(lives)
			return
		_:
			# catches typos in an id so they don't fail silently
			push_warning("unknown upgrade: %s" % id)
			return
	taken[id] = taken.get(id, 0) + 1
	upgrades_changed.emit()


## adds picked up coins to the run
func add_coins(amount: int) -> void:
	coins += amount
	coins_changed.emit(coins)


## for the shop: takes amount coins if the run has that many. false means
## not enough, and nothing is taken
func spend_coins(amount: int) -> bool:
	if amount <= 0 or amount > coins:
		return false
	coins -= amount
	coins_changed.emit(coins)
	return true
