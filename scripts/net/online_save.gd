class_name OnlineSave
extends RefCounted
## Turns the client's save dictionary (what SaveGame.write builds) into the server's Progress message and back.
## Money, level, stats, skills, bag and worn gear have columns and tables on the server; the rest of the save
## (quests, hotbar, visited maps, weapon, gear) travels as one JSON text in `extra_json`.
## Where a character stands is not part of this: the server owns the position.

const EXTRA_KEYS := ["weapon", "gear", "visited", "quest_skills_open", "quests", "bare_weapon", "hotbar", "respawn", "respawn_map", "version"]


static func to_progress(d: Dictionary) -> Dictionary:
	var stats: Dictionary = d.get("stats", {})
	var p := {
		"base_level": int(d.get("level", 1)), "job_level": int(d.get("job_level", 1)),
		"base_exp": int(d.get("exp", 0)), "job_exp": int(d.get("job_exp", 0)),
		"str": int(stats.get("str", 1)), "agi": int(stats.get("agi", 1)), "vit": int(stats.get("vit", 1)),
		"int": int(stats.get("int", 1)), "dex": int(stats.get("dex", 1)), "luk": int(stats.get("luk", 1)),
		"stat_points": int(d.get("stat_points", 0)), "skill_points": int(d.get("skill_points", 0)),
		"zel": int(d.get("keping", 0)), "hp": int(d.get("hp", 1)), "sp": int(d.get("sp", 0)),
		"hp_max": int(d.get("max_hp", 1)), "sp_max": int(d.get("max_sp", 0)), "job_id": str(d.get("job", "fledgling")),
		"skills": [], "items": [],
	}
	var respawn_map := WorldData.id_of(str(d.get("respawn_map", "")))
	var respawn: Variant = d.get("respawn", [])
	if respawn_map != "" and respawn is Array and respawn.size() == 2:
		p["save_map"] = respawn_map
		p["save_x"] = int(respawn[0])
		p["save_y"] = int(respawn[1])
	var skills: Dictionary = d.get("skills", {})
	for id: String in skills:
		if int(skills[id]) > 0:
			p.skills.append({"id": id, "amount": int(skills[id])})
	var bag: Dictionary = d.get("inventory", {})
	for id: String in bag:
		if int(bag[id]) > 0:
			p.items.append({"item_id": id, "amount": int(bag[id]), "equipped_slot": ""})
	var worn: Dictionary = d.get("equipment", {})
	for slot: String in worn:
		p.items.append({"item_id": str(worn[slot]), "amount": 1, "equipped_slot": slot})
	var extra := {}
	for k: String in EXTRA_KEYS:
		if d.has(k):
			extra[k] = d[k]
	p["extra_json"] = JSON.stringify(extra)
	return p


## The save dictionary of a character the server sent (EnterWorldRes), as SaveGame.load_into reads it.
## `ch` is the converted character entry; the position comes from the server, on the map it says.
static func to_save(progress: Dictionary, ch: Dictionary) -> Dictionary:
	var d := {"version": SaveGame.VERSION, "gender": ch.gender, "hair_style": ch.hair_style, "hair_color": ch.hair_color,
		"map": ch.map, "cell": [int(ch.x), int(ch.y)]}
	if progress.is_empty():
		d["fresh"] = true
		return d  # a new character: the game starts it from its own defaults, standing where the server put it
	d["level"] = int(progress.base_level)
	d["exp"] = int(progress.base_exp)
	d["job"] = str(progress.job_id)
	d["job_level"] = int(progress.job_level)
	d["job_exp"] = int(progress.job_exp)
	d["max_hp"] = int(progress.hp_max)
	d["max_sp"] = int(progress.sp_max)
	d["hp"] = int(progress.hp)
	d["sp"] = int(progress.sp)
	d["stats"] = {"str": progress.str, "agi": progress.agi, "vit": progress.vit, "int": progress.int, "dex": progress.dex, "luk": progress.luk}
	d["stat_points"] = int(progress.stat_points)
	d["skill_points"] = int(progress.skill_points)
	d["keping"] = int(progress.zel)
	var skills := {}
	for s: Dictionary in progress.skills:
		skills[str(s.id)] = int(s.amount)
	d["skills"] = skills
	var bag := {}
	var worn := {}
	for it: Dictionary in progress.items:
		if str(it.equipped_slot) == "":
			bag[str(it.item_id)] = int(bag.get(str(it.item_id), 0)) + int(it.amount)
		else:
			worn[str(it.equipped_slot)] = str(it.item_id)
	d["inventory"] = bag
	d["equipment"] = worn
	var extra: Variant = JSON.parse_string(str(progress.get("extra_json", "{}")))
	if extra is Dictionary:
		for k: String in extra:
			d[k] = extra[k]
	d["version"] = SaveGame.VERSION
	if str(progress.get("save_map", "")) != "" and not d.has("respawn_map"):
		d["respawn_map"] = WorldData.scene_of(str(progress.save_map))
		d["respawn"] = [int(progress.save_x), int(progress.save_y)]
	return d
