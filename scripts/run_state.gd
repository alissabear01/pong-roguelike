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

## every general upgrade. the picker between levels offers 3 of these at random
## (not the "shop" ones, which only the shop sells); the shop sells the ones
## with a price. add a new one here + a match branch in apply_upgrade()
const UPGRADES: Array[Dictionary] = [
	{"id": "fast_ball", "name": "Fast ball", "desc": "Ball 20% faster"},
	{"id": "slow_ball", "name": "Slow ball", "desc": "Ball 20% slower"},
	{"id": "big_paddle", "name": "Big paddle", "desc": "Paddle 25% wider", "price": 5},
	{"id": "big_ball", "name": "Big ball", "desc": "Ball 25% bigger"},
	{"id": "power_ball", "name": "Power ball", "desc": "1 more damage", "price": 7, "shop": true},
	{"id": "quick_paddle", "name": "Quick paddle", "desc": "Paddle 25% faster", "price": 4},
	{"id": "twin_ball", "name": "Twin ball", "desc": "Extra ball\neach level", "price": 9, "shop": true},
	{"id": "lucky_charm", "name": "Lucky charm", "desc": "1 free miss\neach level", "price": 6},
	# instant ones happen once and don't show in the HUD list
	{"id": "extra_life", "name": "Extra life", "desc": "1 more life", "instant": true, "price": 8, "shop": true},
	{"id": "coin_magnet", "name": "Coin magnet", "desc": "Enemies drop\nmore coins", "price": 6, "shop": true, "max": 1},
]

## special balls. you hold one at a time: picking a new one (after a boss, or
## in the shop) swaps it in, and the old one's upgrades go with it
const SPECIAL_BALLS: Array[Dictionary] = [
	{"id": "fire_ball", "name": "Fire ball", "desc": "Burns through 2\nand sets alight", "price": 12},
	{"id": "split_ball", "name": "Split ball", "desc": "Splits in two\non a kill", "price": 10},
	{"id": "homing_ball", "name": "Homing ball", "desc": "Curves toward\nenemies", "price": 10},
	{"id": "poison_ball", "name": "Poison ball", "desc": "Poisons enemies\nfor 2 more damage", "price": 8},
	{"id": "freeze_ball", "name": "Freeze ball", "desc": "Freezes enemies,\nfrozen take +1", "price": 8},
]

## shop-only upgrades for the special ball you hold, 3 levels each. "for" is
## the ball it upgrades; each level costs "price" + 3 more than the last
const BALL_UPGRADES: Array[Dictionary] = [
	{"id": "hotter_fire", "for": "fire_ball", "name": "Hotter fire", "desc": "Burns 1 more,\nhits 1 more", "price": 6},
	{"id": "bigger_split", "for": "split_ball", "name": "Bigger split", "desc": "Splits into\n1 more ball", "price": 6},
	{"id": "sharper_homing", "for": "homing_ball", "name": "Sharper homing", "desc": "Curves harder\nfrom farther", "price": 5},
	{"id": "stronger_poison", "for": "poison_ball", "name": "Stronger poison", "desc": "Poison does\n1 more damage", "price": 5},
	{"id": "deep_freeze", "for": "freeze_ball", "name": "Deep freeze", "desc": "Freeze lasts\n1 s longer", "price": 5},
]
## how many levels a ball upgrade (and a stacking general upgrade) goes up to
const MAX_LEVEL := 3

## pairs of upgrades that cancel each other out, so the picker never offers both at once
const CONFLICTS: Array[Array] = [["fast_ball", "slow_ball"]]

var lives: int
## extra lives bought in the shop (each one makes the next cost more)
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

## the upgrade's entry in UPGRADES, SPECIAL_BALLS or BALL_UPGRADES, or an empty dictionary for an unknown id
func get_upgrade(id: String) -> Dictionary:
	for upgrade in UPGRADES + SPECIAL_BALLS + BALL_UPGRADES:
		if upgrade.id == id:
			return upgrade
	return {}

## true if the special ball you hold is this one
func has_special(id: String) -> bool:
	return id in specials

## how many times this upgrade has been taken (0 if never). ball upgrades use
## it for their level, e.g. level_of("deep_freeze")
func level_of(id: String) -> int:
	return int(taken.get(id, 0))

## a level as a roman numeral (1 -> I, 2 -> II...), for upgrade names
static func roman(n: int) -> String:
	return ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"][clampi(n, 0, 10)] if n <= 10 else str(n)

## the upgrades the picker between levels can offer (the shop-only ones left out)
func picker_upgrades() -> Array:
	return UPGRADES.filter(func(u: Dictionary) -> bool: return not u.get("shop", false))

## the special balls the boss reward can offer: any but the one you already hold
func special_choices() -> Array:
	return SPECIAL_BALLS.filter(func(u: Dictionary) -> bool: return not has_special(u.id))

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
			# one special ball at a time: the old one and its upgrades go
			for old: String in specials:
				taken.erase(old)
				for upgrade: Dictionary in BALL_UPGRADES:
					if upgrade.for == old:
						taken.erase(upgrade.id)
			specials = [id]
		"hotter_fire", "bigger_split", "sharper_homing", "stronger_poison", "deep_freeze", "coin_magnet":
			pass # their level (see level_of) is all the ball, enemies and coins need
		"extra_life":
			lives += 1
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
