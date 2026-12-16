class_name SkillDB
## Skill data, loaded once from res://data/skills.json. Per-level arrays (sp, atk_pct)
## are indexed by skill level - 1 and must hold exactly max_level entries.
## Power Strike follows the GDD sample (vg_power_strike): 130% ATK at Lv1, +30% per level.

const PATH := "res://data/skills.json"

static var _skills: Dictionary = {}


static func get_skill(id: String) -> Dictionary:
	return _all()[id]


static func has_skill(id: String) -> bool:
	return _all().has(id)


static func all_ids() -> Array:
	return _all().keys()


## The numbers one cast needs at a given skill level.
static func at_level(id: String, lv: int) -> Dictionary:
	var s := get_skill(id)
	return {
		"id": id,
		"name": s.name,
		"level": lv,
		"sp": s.sp[lv - 1],
		"atk_pct": s.atk_pct[lv - 1],
		"range": s.range,
		"hit_bonus": s.hit_bonus,
		"after_delay_ms": s.after_delay_ms,
		"element": s.element,
	}


static func _all() -> Dictionary:
	if _skills.is_empty():
		var raw := DataFile.read(PATH)
		for id in raw:
			_skills[id] = _parse(id, raw[id])
	return _skills


static func _parse(id: String, r: Dictionary) -> Dictionary:
	var skill := {
		"id": id,
		"name": str(r.name),
		"max_level": int(r.max_level),
		"sp": DataFile.ints(r.sp),
		"atk_pct": DataFile.ints(r.atk_pct),
		"range": int(r.range),
		"hit_bonus": int(r.get("hit_bonus", 0)),
		## Delay after the cast before the next attack or skill.
		"after_delay_ms": float(r.get("after_delay_ms", 0)),
		## Element of the hit (ElementDB). Empty = the caster's attack element (the weapon's).
		"element": str(r.get("element", "")),
	}
	if skill.element != "" and not ElementDB.has(skill.element):
		push_error("SkillDB: %s has unknown element '%s'" % [id, skill.element])
		skill.element = ""
	for key in ["sp", "atk_pct"]:
		if skill[key].size() != skill.max_level:
			push_error("SkillDB: %s.%s has %d entries, max_level is %d" % [id, key, skill[key].size(), skill.max_level])
	return skill
