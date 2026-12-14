class_name MonsterSpawner
extends Node
## Spawns the Fase 1 field monsters at random walkable tiles and respawns each one
## respawn_sec after it dies. Monster stats come from MonsterDB (res://data/monsters.json).

## [monster id, how many alive at once]
@export var spawns: Array = [["jelloo", 6], ["grubby", 4], ["hopkin", 4], ["snarlhog", 3]]
@export var respawn_sec := 6.0
## Monsters never spawn closer than this many tiles to the player
## (aggressive ones also stay a few tiles outside their aggro range).
@export var safe_radius := 4

@onready var map: MovementMap = get_parent()


func _ready() -> void:
	# Wait one frame so the map has built its grid and placed the player.
	await get_tree().process_frame
	for entry in spawns:
		for i in entry[1]:
			spawn(entry[0])


func spawn(id: String) -> void:
	var m := Monster.new()
	m.setup(MonsterDB.get_monster(id))
	var at := _random_spawn_cell(maxi(safe_radius, m.aggro_range + 3))
	m.home = at
	map.add_unit(m, at)
	m.died.connect(_on_monster_died.bind(id))


func _on_monster_died(unit: Unit, id: String) -> void:
	var m := unit as Monster
	map.player.gain_exp(m.base_exp, m.job_exp)
	for drop in m.drops:
		if randf() * 100.0 < drop[1]:
			map.drop_item(drop[0], m.cell)
	await get_tree().create_timer(respawn_sec).timeout
	spawn(id)


func _random_spawn_cell(min_dist: int) -> Vector2i:
	for attempt in 100:
		var c := Vector2i(randi_range(0, MovementMap.MAP_SIZE.x - 1), randi_range(0, MovementMap.MAP_SIZE.y - 1))
		var d := (c - map.player.cell).abs()
		if map.is_walkable(c) and maxi(d.x, d.y) > min_dist:
			return c
	return Vector2i(MovementMap.MAP_SIZE.x - 2, MovementMap.MAP_SIZE.y - 2)
