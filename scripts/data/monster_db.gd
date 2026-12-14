class_name MonsterDB
## Monster data, loaded once from res://data/monsters.json.
## Optional fields default to a passive monster: aggressive false, aggro_range 0, leash 0.

const PATH := "res://data/monsters.json"
const SHAPES := {
	"blob": Monster.Shape.BLOB,
	"rabbit": Monster.Shape.RABBIT,
	"worm": Monster.Shape.WORM,
	"boar": Monster.Shape.BOAR,
}

static var _monsters: Dictionary = {}


static func get_monster(id: String) -> Dictionary:
	return _all()[id]


static func _all() -> Dictionary:
	if _monsters.is_empty():
		var raw := DataFile.read(PATH)
		for id in raw:
			_monsters[id] = _parse(id, raw[id])
	return _monsters


static func _parse(id: String, r: Dictionary) -> Dictionary:
	if not SHAPES.has(r.shape):
		push_error("MonsterDB: %s has unknown shape '%s'" % [id, r.shape])
	var drops: Array = []
	for d in r.get("drops", []):
		if not ItemDB.has_item(d.item):
			push_error("MonsterDB: %s drops unknown item '%s'" % [id, d.item])
			continue
		drops.append([str(d.item), float(d.chance)])
	return {
		"id": id,
		"name": str(r.name),
		"level": int(r.level),
		"hp": int(r.hp),
		"atk": DataFile.ints(r.atk),
		"def": int(r.def),
		"hit": int(r.hit),
		"flee": int(r.flee),
		"attack_delay_ms": float(r.attack_delay_ms),
		"ms_per_tile": float(r.ms_per_tile),
		"exp": int(r.exp),
		"job_exp": int(r.job_exp),
		"color": Color.html(r.color),
		"shape": SHAPES.get(r.shape, Monster.Shape.BLOB),
		"aggressive": bool(r.get("aggressive", false)),
		"aggro_range": int(r.get("aggro_range", 0)),
		"leash": int(r.get("leash", 0)),
		"drops": drops,
	}
