class_name LevelTheme
extends RefCounted
## Each stretch of levels between bosses is a zone with its own look. For now
## a zone is a recolour of the same wall and floor art (placeholder until
## there's art for each one). Both the normal levels and the boss fights call
## apply() as they load.

## one entry per zone, in order. the last one repeats if the run goes past it.
## walls/floor multiply the art's colours (white = unchanged)
const ZONES: Array[Dictionary] = [
	{"name": "The dungeon", "walls": Color.WHITE, "floor": Color.WHITE},
	{"name": "The mossy caves", "walls": Color(0.7, 1.0, 0.72), "floor": Color(0.62, 0.95, 0.7)},
	{"name": "The ember depths", "walls": Color(1.0, 0.72, 0.62), "floor": Color(1.0, 0.6, 0.55)},
]


## which zone a level is in: levels 1-5 are zone 0, 6-10 zone 1 and so on
static func zone_index(level: int) -> int:
	@warning_ignore("integer_division")
	var index := (level - 1) / LevelManager.BOSS_EVERY
	return clampi(index, 0, ZONES.size() - 1)


static func zone_for(level: int) -> Dictionary:
	return ZONES[zone_index(level)]


## recolours a level's walls and floor for the zone it's in. expects the
## Walls and Background/TextureRect nodes both level scenes have
static func apply(level: Node) -> void:
	var zone := zone_for(LevelManager.level_number)
	var walls := level.get_node_or_null("Walls") as CanvasItem
	if walls:
		walls.modulate = zone.walls
	var floor_rect := level.get_node_or_null("Background/TextureRect") as CanvasItem
	if floor_rect:
		floor_rect.modulate = zone.floor
