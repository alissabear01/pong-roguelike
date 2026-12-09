class_name ChestRewards
extends RefCounted
## What comes out of a broken chest. Usually another ball, sometimes a short
## boost for every ball in play, or a few coins. Both the normal levels and the boss fight
## roll from here, so the odds live in one place.

## id, the text that pops up, and how likely it is next to the others
const REWARDS: Array[Dictionary] = [
	{"id": "extra_ball", "text": "Extra ball", "weight": 5},
	{"id": "big_ball", "text": "Big ball", "weight": 2},
	{"id": "slow_ball", "text": "Slow-mo", "weight": 2},
	{"id": "lucky_charm", "text": "Free miss", "weight": 1},
	{"id": "coins", "text": "Coins", "weight": 2},
]

## seconds the big ball and slow-mo boosts last
const BOOST_TIME := 8.0
## how much bigger big ball makes every ball, and how much slow-mo slows them
const BIG_BALL_MULT := 1.5
const SLOW_MULT := 0.6
## coins a chest gives when it rolls coins
const CHEST_COINS := 3


## picks a reward at random, weighted. returns its entry from REWARDS
static func roll() -> Dictionary:
	var total := 0
	for reward in REWARDS:
		total += reward.weight
	var pick := randi_range(1, total)
	for reward in REWARDS:
		pick -= reward.weight
		if pick <= 0:
			return reward
	return REWARDS[0]


## gives out a boost reward to the balls in play (or the run). extra_ball is
## left to the level, since it knows where balls come from
static func apply(id: String, tree: SceneTree, pos := Vector2.ZERO) -> void:
	match id:
		"big_ball":
			for ball: Ball in tree.get_nodes_in_group("balls"):
				ball.boost_size(BIG_BALL_MULT, BOOST_TIME)
		"slow_ball":
			for ball: Ball in tree.get_nodes_in_group("balls"):
				ball.boost_speed(SLOW_MULT, BOOST_TIME)
		"lucky_charm":
			# one extra free miss, just for this level
			RunState.saves_left += 1
		"coins":
			# pos is where the chest broke, in the level
			Hud.drop_coins(pos, CHEST_COINS)
