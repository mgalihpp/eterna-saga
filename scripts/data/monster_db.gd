class_name MonsterDB
## Monster data, loaded once from res://data/monsters.json.
## Optional fields default to a passive monster: aggressive false, aggro_range 0, leash 0.
## "sprite" names a sheet set in MonsterSprites; monsters without one are drawn as a
## placeholder "shape". Drops may carry an "amount" (default 1). Optional behavior fields:
## knockback_on_hit (tiles), curl_at (HP fraction) + curl_def, flee_at (HP fraction),
## wander (tiles from home), respawn_sec, boss (orange name), race (skills read it: "plant", "undead" ...). Elements (ElementDB):
## element + element_level (1-4) for defense, atk_element for its blows; all default neutral.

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


## Every monster that lives in the world: the training dummy is not one (no bestiary row, no spawn).
static func ids() -> Array:
	return _all().keys().filter(func(k: Variant) -> bool: return not bool(_all()[k].get("dummy", false)))


static func has_monster(id: String) -> bool:
	return _all().has(id)


static func _all() -> Dictionary:
	if _monsters.is_empty():
		var raw := DataFile.read(PATH)
		for id in raw:
			_monsters[id] = _parse(id, raw[id])
	return _monsters


## "element" is the defense element (ElementDB), "atk_element" the element of its blows.
static func _element(id: String, value: String) -> String:
	if not ElementDB.has(value):
		push_error("MonsterDB: %s has unknown element '%s'" % [id, value])
		return ElementDB.NEUTRAL
	return value


static func _element_level(id: String, value: int) -> int:
	if value < 1 or value > ElementDB.max_level():
		push_error("MonsterDB: %s has element_level %d, must be 1..%d" % [id, value, ElementDB.max_level()])
		return clampi(value, 1, ElementDB.max_level())
	return value


static func _parse(id: String, r: Dictionary) -> Dictionary:
	var sprite := str(r.get("sprite", ""))
	if sprite != "" and not MonsterSprites.has_monster(sprite):
		push_error("MonsterDB: %s has unknown sprite '%s'" % [id, sprite])
	var shape := str(r.get("shape", "blob"))
	if not SHAPES.has(shape):
		push_error("MonsterDB: %s has unknown shape '%s'" % [id, shape])
	var drops: Array = []
	for d in r.get("drops", []):
		if not ItemDB.has_item(d.item):
			push_error("MonsterDB: %s drops unknown item '%s'" % [id, d.item])
			continue
		drops.append([str(d.item), float(d.chance), int(d.get("amount", 1))])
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
		"def_element": _element(id, str(r.get("element", ElementDB.NEUTRAL))),
		"def_element_level": _element_level(id, int(r.get("element_level", 1))),
		"atk_element": _element(id, str(r.get("atk_element", ElementDB.NEUTRAL))),
		"shape": SHAPES.get(shape, Monster.Shape.BLOB),
		"sprite": sprite,
		"aggressive": bool(r.get("aggressive", false)),
		"aggro_range": int(r.get("aggro_range", 0)),
		"leash": int(r.get("leash", 0)),
		"knockback_on_hit": int(r.get("knockback_on_hit", 0)),
		"curl_at": float(r.get("curl_at", 0.0)),
		"curl_def": int(r.get("curl_def", 0)),
		"flee_at": float(r.get("flee_at", 0.0)),
		"wander": int(r.get("wander", Monster.WANDER_RADIUS)),
		"respawn_sec": float(r.get("respawn_sec", 0.0)),
		"boss": bool(r.get("boss", false)),
		"dummy": bool(r.get("dummy", false)),
		"race": str(r.get("race", "")),
		"size": str(r.get("size", "small")),
		"drops": drops,
	}
