class_name NpcDB
## NPC data, loaded once from res://data/npcs.json. An NPC stands on one tile of its map
## ("map" = scene path), says a few lines and may offer one quest and a shop.
## Quest "need" maps item id -> count to hand in; "reward" holds keping, exp and items;
## "from" lists the monster ids that drop the needed items, so the dialog and the HUD can say
## where to get them (each one must exist and drop at least one needed item).
## Shop entries are {item, price}: the price is what the NPC charges, not the sell value.

const PATH := "res://data/npcs.json"
const SPRITE_PATH := "res://assets/sprites/npc/%s.svg"
## Lines every NPC with a quest must have, one per quest state.
const QUEST_LINES := ["greet", "offer", "hint", "progress", "ready", "done"]

static var _npcs: Dictionary = {}


static func get_npc(id: String) -> Dictionary:
	return _all()[id]


static func has_npc(id: String) -> bool:
	return _all().has(id)


## Ids of the NPCs standing on the given scene, in file order.
static func ids_on(map_path: String) -> Array:
	var out: Array = []
	for id in _all():
		if _all()[id].map == map_path:
			out.append(id)
	return out


static func has_quest(quest_id: String) -> bool:
	return not find_quest(quest_id).is_empty()


## Quest dictionary by id, or {} when no NPC offers it.
static func find_quest(quest_id: String) -> Dictionary:
	for id in _all():
		var q: Dictionary = _all()[id].quest
		if not q.is_empty() and q.id == quest_id:
			return q
	return {}


static func _all() -> Dictionary:
	if _npcs.is_empty():
		var raw := DataFile.read(PATH)
		for id in raw:
			_npcs[id] = _parse(id, raw[id])
	return _npcs


static func _parse(id: String, r: Dictionary) -> Dictionary:
	var sprite := str(r.get("sprite", ""))
	if not ResourceLoader.exists(SPRITE_PATH % sprite):
		push_error("NpcDB: %s has a missing sprite '%s'" % [id, sprite])
	var cell: Array = r.get("cell", [])
	if cell.size() != 2:
		push_error("NpcDB: %s needs a cell [x, y]" % id)
		cell = [0, 0]
	var lines: Dictionary = r.get("lines", {})
	var quest := _parse_quest(id, r.get("quest", {}))
	var needed := QUEST_LINES if not quest.is_empty() else ["greet"]
	for key in needed:
		if not lines.has(key):
			push_error("NpcDB: %s is missing the '%s' line" % [id, key])
	var shop: Array = []
	for entry in r.get("shop", []):
		if not ItemDB.has_item(entry.item):
			push_error("NpcDB: %s sells unknown item '%s'" % [id, entry.item])
			continue
		if int(entry.price) <= 0:
			push_error("NpcDB: %s charges no price for '%s'" % [id, entry.item])
			continue
		shop.append({"item": str(entry.item), "price": int(entry.price)})
	return {
		"id": id,
		"name": str(r.get("name", id)),
		"title": str(r.get("title", "")),
		"map": str(r.get("map", "")),
		"sprite": sprite,
		"cell": Vector2i(int(cell[0]), int(cell[1])),
		"lines": lines,
		"quest": quest,
		"shop": shop,
	}


static func _parse_quest(npc_id: String, q: Dictionary) -> Dictionary:
	if q.is_empty():
		return {}
	var need := _counts(npc_id, q.get("need", {}))
	if need.is_empty():
		push_error("NpcDB: %s quest needs at least one item" % npc_id)
	var from: Array[String] = []
	for m in q.get("from", []):
		if not MonsterDB.has_monster(str(m)):
			push_error("NpcDB: %s quest names unknown monster '%s'" % [npc_id, m])
		elif drop_chance(str(m), need) <= 0.0:
			push_error("NpcDB: %s quest source '%s' drops none of the needed items" % [npc_id, m])
		else:
			from.append(str(m))
	if from.is_empty():
		push_error("NpcDB: %s quest must say which monster to hunt (\"from\")" % npc_id)
	var reward: Dictionary = q.get("reward", {})
	var reward_items := _counts(npc_id, reward.get("items", {}))
	return {
		"id": str(q.get("id", "")),
		"npc": npc_id,
		"title": str(q.get("title", "")),
		"need": need,
		"from": from,
		"reward": {
			"keping": maxi(int(reward.get("keping", 0)), 0),
			"exp": maxi(int(reward.get("exp", 0)), 0),
			"items": reward_items,
		},
	}


## Item id -> count, every item must exist and every count must be positive.
static func _counts(npc_id: String, raw: Dictionary) -> Dictionary:
	var out := {}
	for id in raw:
		if not ItemDB.has_item(id):
			push_error("NpcDB: %s quest uses unknown item '%s'" % [npc_id, id])
			continue
		if int(raw[id]) <= 0:
			push_error("NpcDB: %s quest count for '%s' must be above 0" % [npc_id, id])
			continue
		out[id] = int(raw[id])
	return out


## Best drop chance in percent of any needed item (keys of `need`) from one monster.
static func drop_chance(monster_id: String, need: Dictionary) -> float:
	var best := 0.0
	for d: Array in MonsterDB.get_monster(monster_id).drops:
		if need.has(d[0]):
			best = maxf(best, float(d[1]))
	return best


## "Dari Bulbit (kemungkinan jatuh 50%)": which monsters drop the quest items and how often.
static func source_text(q: Dictionary) -> String:
	var parts: Array[String] = []
	for m: String in q.get("from", []):
		parts.append("%s (jatuh %d%%)" % [MonsterDB.get_monster(m).name, roundi(drop_chance(m, q.need))])
	return "Dari " + ", ".join(parts)
