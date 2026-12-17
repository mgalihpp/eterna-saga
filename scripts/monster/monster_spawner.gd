class_name MonsterSpawner
extends Node
## Spawns field monsters and respawns each one after it dies: the monster's own respawn_sec
## from monsters.json, or respawn_sec here. Monster stats come from MonsterDB
## (res://data/monsters.json).

## [monster id, how many alive at once] or [monster id, count, [x, y]] for a fixed home cell
## (a boss in its arena).
@export var spawns: Array = [["jelloo", 6], ["grubby", 4], ["hopkin", 4], ["snarlhog", 3]]
@export var respawn_sec := 6.0
## Monsters never spawn closer than this many tiles to the player
## (aggressive ones also stay a few tiles outside their aggro range).
@export var safe_radius := 4

@onready var map: MovementMap = get_parent()


## Builds a monster of the right class for its id, stats already set.
static func make(id: String) -> Monster:
	var m: Monster = Mossback.new() if id == "mossback" else Monster.new()
	m.setup(MonsterDB.get_monster(id))
	return m


func _ready() -> void:
	# Wait one frame so the map has built its grid and placed the player.
	await get_tree().process_frame
	if map.has_method("monster_rules"):
		for rule: Dictionary in map.monster_rules():
			for i in int(rule.count):
				spawn_rule(rule)
		return
	for entry in spawns:
		for i in entry[1]:
			spawn(entry[0], _fixed_cell(entry))


func spawn(id: String, at := MovementMap.NO_CELL) -> Monster:
	var m := make(id)
	if at == MovementMap.NO_CELL:
		at = _random_spawn_cell(maxi(safe_radius, m.aggro_range + 3))
	m.home = at
	map.add_unit(m, at)
	m.died.connect(_on_monster_died.bind(id, at if _is_fixed(id) else MovementMap.NO_CELL))
	return m


## Keeps this far (cells) from every warp: nothing waits on the other side of a gate.
const WARP_CLEAR := 7


## One monster of a world map rule {id, count, area, respawn}: on a free walkable cell of the rule's area, away from
## the gates and the safe zones. It comes back after a random time inside the rule's respawn range.
func spawn_rule(rule: Dictionary) -> Monster:
	var m := make(str(rule.id))
	var at := _rule_cell(rule.area, maxi(safe_radius, m.aggro_range + 3))
	m.home = at
	map.add_unit(m, at)
	m.died.connect(_on_rule_monster_died.bind(rule))
	return m


func _rule_cell(area: Rect2i, min_dist: int) -> Vector2i:
	var fallback := MovementMap.NO_CELL
	for attempt in 200:
		var c := Vector2i(randi_range(area.position.x, area.end.x - 1), randi_range(area.position.y, area.end.y - 1))
		if not map.is_walkable(c) or map.is_safe(c) or map.warp_distance(c) < WARP_CLEAR:
			continue
		fallback = c
		var d := (c - map.player.cell).abs()
		if maxi(d.x, d.y) > min_dist:
			return c
	return fallback if fallback != MovementMap.NO_CELL else area.position


func _on_rule_monster_died(unit: Unit, rule: Dictionary) -> void:
	var m := unit as Monster
	map.player.gain_exp(m.base_exp, m.job_exp)
	for drop in m.drops:
		if randf() * 100.0 < drop[1]:
			map.drop_item(drop[0], m.cell, drop[2])
	var wait := randf_range(float(rule.respawn[0]), float(rule.respawn[1]))
	await get_tree().create_timer(wait).timeout
	spawn_rule(rule)


func _on_monster_died(unit: Unit, id: String, fixed_at: Vector2i) -> void:
	var m := unit as Monster
	map.player.gain_exp(m.base_exp, m.job_exp)
	for drop in m.drops:
		if randf() * 100.0 < drop[1]:
			map.drop_item(drop[0], m.cell, drop[2])
	await get_tree().create_timer(m.respawn_sec if m.respawn_sec > 0.0 else respawn_sec).timeout
	spawn(id, fixed_at)


func _fixed_cell(entry: Array) -> Vector2i:
	return Vector2i(entry[2][0], entry[2][1]) if entry.size() > 2 else MovementMap.NO_CELL


func _is_fixed(id: String) -> bool:
	for entry in spawns:
		if entry[0] == id and entry.size() > 2:
			return true
	return false


func _random_spawn_cell(min_dist: int) -> Vector2i:
	for attempt in 100:
		var c := Vector2i(randi_range(0, map.map_size.x - 1), randi_range(0, map.map_size.y - 1))
		var d := (c - map.player.cell).abs()
		if map.is_walkable(c) and maxi(d.x, d.y) > min_dist:
			return c
	return Vector2i(map.map_size.x - 2, map.map_size.y - 2)
