class_name MonsterSpawner
extends Node
## Spawns the Fase 1 field monsters at random walkable tiles and respawns each one
## respawn_sec after it dies. Monster data lives here until the JSON loader (Fase 2).

const MONSTERS := {
	"jelloo": {"id": "jelloo", "name": "Jelloo", "level": 1, "hp": 60, "atk": [7, 10], "def": 0,
		"hit": 10, "flee": 5, "attack_delay_ms": 1500.0, "ms_per_tile": 400.0, "exp": 12, "job_exp": 8,
		"color": Color(0.45, 0.75, 1.0), "shape": Monster.Shape.BLOB,
		"drops": [["jelloo_gel", 70], ["red_potion", 30], ["blue_potion", 8]]},
	"grubby": {"id": "grubby", "name": "Grubby", "level": 2, "hp": 75, "atk": [8, 11], "def": 3,
		"hit": 12, "flee": 3, "attack_delay_ms": 1600.0, "ms_per_tile": 450.0, "exp": 16, "job_exp": 10,
		"color": Color(0.45, 0.8, 0.3), "shape": Monster.Shape.WORM,
		"drops": [["grubby_silk", 60], ["red_potion", 25], ["blue_potion", 10]]},
	"hopkin": {"id": "hopkin", "name": "Hopkin", "level": 3, "hp": 85, "atk": [9, 13], "def": 2,
		"hit": 16, "flee": 22, "attack_delay_ms": 1300.0, "ms_per_tile": 220.0, "exp": 22, "job_exp": 14,
		"color": Color(0.92, 0.85, 0.7), "shape": Monster.Shape.RABBIT,
		"drops": [["hopkin_horn", 55], ["red_potion", 35], ["blue_potion", 12]]},
	"snarlhog": {"id": "snarlhog", "name": "Snarlhog", "level": 4, "hp": 110, "atk": [11, 15], "def": 4,
		"hit": 20, "flee": 12, "attack_delay_ms": 1400.0, "ms_per_tile": 260.0, "exp": 30, "job_exp": 20,
		"color": Color(0.7, 0.35, 0.25), "shape": Monster.Shape.BOAR,
		"aggressive": true, "aggro_range": 5, "leash": 10,
		"drops": [["snarlhog_tusk", 50], ["red_potion", 40], ["blue_potion", 10]]},
}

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
	m.setup(MONSTERS[id])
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
