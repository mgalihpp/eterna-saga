class_name NpcDB
## NPC data, loaded once from res://data/npcs.json. An NPC stands on one tile of its map
## ("map" = scene path), says a few lines and may offer one quest and a shop.
## Quest "need" maps item id -> count to hand in; "reward" holds keping, exp and items;
## "from" lists the monster ids that drop the needed items, so the dialog and the HUD can say
## where to get them (each one must exist and drop at least one needed item).
## Shop entries are {item, price}: the price is what the NPC charges, not the sell value.
## An NPC with a "sheet" (kalaya, ratri, dharu, kumis) uses the art of res://npc (see NpcSpec) instead of an SVG
## and a "role" that says what its dialog offers: "tester" (Kalaya, only when Lontar.available()), "service"
## (Ratri), "refine" (Empu Dharu) or "enchant" (Mbah Kumis).

const PATH := "res://data/npcs.json"
const SPRITE_PATH := "res://assets/sprites/npc/%s.svg"
## Dialog portrait of a townsfolk NPC (bust, 168x220 = 2x the 84x110 picture in the dialog slot), by NPC id.
const PORTRAIT_PATH := "res://assets/sprites/npc/portraits/%s.png"
## Square face of that portrait for the minimap marker (pixels of the 168x220 picture).
const PORTRAIT_HEAD := Rect2(12, 8, 144, 144)
## Townsfolk without art of their own stand in the idle sheet of a job ("arcanist_f": job, gender) from the player sprites.
const JOB_SHEET := "res://assets/sprites/player/%s/%s_idle.png"
## Lines every NPC with a quest must have, one per quest state.
const QUEST_LINES := ["greet", "offer", "hint", "progress", "ready", "done"]

static var _npcs: Dictionary = {}


static func get_npc(id: String) -> Dictionary:
	return _all()[id]


static func has_npc(id: String) -> bool:
	return _all().has(id)


## Ids of the NPCs standing on the given scene, in file order. An NPC may stand on more maps ("also": scene -> cell, facing).
static func ids_on(map_path: String) -> Array:
	var out: Array = []
	for id in _all():
		if _all()[id].map == map_path or _all()[id].also.has(map_path):
			out.append(id)
	return out


## The NPC's data as it stands on one map: cell and facing of that map.
static func placed(id: String, map_path: String) -> Dictionary:
	var d: Dictionary = get_npc(id).duplicate()
	var at: Dictionary = d.also.get(map_path, {})
	if not at.is_empty():
		d.cell = Vector2i(int(at.cell[0]), int(at.cell[1]))
		d.facing = str(at.get("facing", d.facing))
	return d


## False for an NPC that does not stand in this build (Kalaya outside debug builds and tester mode).
static func is_present(id: String) -> bool:
	return get_npc(id).role != "tester" or Lontar.available()


## Cut-in of a sheet NPC, or null for the others.
static func cut_in(id: String) -> Texture2D:
	return _sheet_art(id, "cut_in", 0)


## Dialog portrait: the sheet NPCs' own, else the townsfolk portrait of PORTRAIT_PATH, or null (Liora: the dialog
## crops her SVG).
static func portrait(id: String) -> Texture2D:
	var sheet := _sheet_art(id, "portrait", 1)
	if sheet != null:
		return sheet
	return _portrait_art(id)


## Minimap face: the sheet NPCs' bare head, else the face of the townsfolk portrait, or null.
static func minimap_head(id: String) -> Texture2D:
	var sheet := _sheet_art(id, "minimap_head", 2)
	if sheet != null:
		return sheet
	var key := "head:" + id
	if not _art.has(key):
		var tex := _portrait_art(id)
		var at: AtlasTexture = null
		if tex != null:
			at = AtlasTexture.new()
			at.atlas = tex
			at.region = PORTRAIT_HEAD
		_art[key] = at
	return _art[key]


## True when the NPC has a townsfolk portrait file.
static func has_portrait_file(id: String) -> bool:
	return ResourceLoader.exists(PORTRAIT_PATH % id)


## Loaded sheet art by path: the minimap asks for the heads every frame.
static var _art: Dictionary = {}


static func _sheet_art(id: String, key: String, index: int) -> Texture2D:
	if not has_npc(id) or get_npc(id).sheet == "":
		return null
	var path := NpcSpec.asset(get_npc(id).sheet, key, index)
	if not _art.has(path):
		_art[path] = load(path)
	return _art[path]


static func _portrait_art(id: String) -> Texture2D:
	if not has_npc(id):
		return null
	var path := PORTRAIT_PATH % id
	if not _art.has(path):
		_art[path] = load(path) if ResourceLoader.exists(path) else null
	return _art[path]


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
	var sheet := str(r.get("sheet", ""))
	var job_sprite := str(r.get("job_sprite", ""))
	if job_sprite != "":
		if not ResourceLoader.exists(JOB_SHEET % [job_sprite.rsplit("_", true, 1)[0], job_sprite]):
			push_error("NpcDB: %s has a missing job sprite '%s'" % [id, job_sprite])
		if not ResourceLoader.exists(PORTRAIT_PATH % id):
			push_error("NpcDB: %s has no portrait (%s)" % [id, PORTRAIT_PATH % id])
	elif sheet != "":
		for key in ["idle_s", "cut_in", "portrait", "minimap_head", "marker"]:
			if not ResourceLoader.exists(NpcSpec.asset(sheet, key)):
				push_error("NpcDB: %s has a missing %s art for sheet '%s'" % [id, key, sheet])
	elif not ResourceLoader.exists(SPRITE_PATH % sprite):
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
	var also: Dictionary = r.get("also", {})
	for scene: String in also:
		if also[scene].get("cell", []).size() != 2:
			push_error("NpcDB: %s needs a cell for %s" % [id, scene])
			also[scene] = {"cell": [0, 0]}
	return {
		"id": id,
		"job_sprite": job_sprite,
		"facing": str(r.get("facing", "S")),
		"also": also,
		"world_teleport": r.get("world_teleport", []),
		"name": str(r.get("name", id)),
		"title": str(r.get("title", "")),
		"map": str(r.get("map", "")),
		"sprite": sprite,
		"sheet": sheet,
		"role": str(r.get("role", "")),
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
