class_name SkillDB
## Skill and job data, loaded once from res://data/skills/ (skills_all.json + index.json,
## both from the skill design page). Per-level numbers live in each skill's "lv" block as
## arrays; at_level() picks one entry, clamping to the last when an array is shorter than max_lv.
## Elements in the data use the design page's names; ELEMENT_MAP turns them into ElementDB ids.

const PATH := "res://data/skills/skills_all.json"
const INDEX_PATH := "res://data/skills/index.json"

## Design-page element -> ElementDB id. "weapon" and null mean "use the attacker's element" (""),
## holy and ghost are their own pair (each beats the other) outside the five-element ring.
const ELEMENT_MAP := {
	"fire": "ember", "water": "arus", "wind": "angin", "earth": "batu", "poison": "spora",
	"neutral": "netral", "holy": "holy", "ghost": "ghost", "weapon": "",
}
## The first learnable skill of a fresh Fledgling gates changing job at this level.
const BASIC_TRAINING := "fl_basic_training"
const BASIC_TRAINING_NEEDED := 9

static var _skills: Dictionary = {}
static var _jobs: Dictionary = {}
static var _job_order: Array[String] = []


static func get_skill(id: String) -> Dictionary:
	return _all()[id]


static func has_skill(id: String) -> bool:
	return _all().has(id)


static func all_ids() -> Array:
	return _all().keys()


static func ids_for_job(job: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in _all():
		if _all()[id].job == job:
			out.append(id)
	return out


## Every job id in index.json order (Fledgling first).
static func job_ids() -> Array[String]:
	_all()
	return _job_order


static func has_job(job: String) -> bool:
	_all()
	return _jobs.has(job)


## {job, name, tier, parent} of a job. parent is "" for Fledgling.
static func job_info(job: String) -> Dictionary:
	_all()
	return _jobs[job]


## The job and every job it grew out of, oldest first (warden -> [fledgling, vanguard, warden]).
static func job_chain(job: String) -> Array[String]:
	_all()
	var chain: Array[String] = []
	var j := job
	while j != "" and _jobs.has(j):
		chain.push_front(j)
		j = _jobs[j].parent
	return chain


static func children_of(job: String) -> Array[String]:
	_all()
	var out: Array[String] = []
	for j in _job_order:
		if _jobs[j].parent == job:
			out.append(j)
	return out


## The ElementDB id for a data element name, "" meaning the caster's own element.
static func element_id(raw: Variant) -> String:
	if raw == null:
		return ""
	return ELEMENT_MAP.get(str(raw), "")


## One entry of a per-level array of the skill ("sp", "power", ...), 0 when the skill lacks it.
static func level_value(id: String, key: String, lv: int) -> float:
	var arr: Array = get_skill(id).lv.get(key, [])
	if arr.is_empty():
		return 0.0
	return float(arr[clampi(lv - 1, 0, arr.size() - 1)])


## One entry of a per-level array (clamped to the last), or the value itself when it is not an array.
static func pick(v: Variant, lv: int) -> Variant:
	if v is Array:
		return v[clampi(lv - 1, 0, v.size() - 1)] if not v.is_empty() else 0.0
	return v


## The numeric modifiers of the skill's "buff" block at one level: key -> float. Text entries
## (weapon_element) are left out, see buff_text().
static func buff_stats(id: String, lv: int) -> Dictionary:
	var out := {}
	var b: Variant = get_skill(id).buff
	if not b is Dictionary:
		return out
	for key: String in b.get("stats", {}):
		var v: Variant = pick(b.stats[key], lv)
		if v is float or v is int:
			out[key] = float(v)
	return out


## A text entry of the "buff" block at one level ("weapon_element" -> "fire"), or "".
static func buff_text(id: String, key: String, lv: int) -> String:
	var b: Variant = get_skill(id).buff
	if not b is Dictionary or not b.get("stats", {}).has(key):
		return ""
	var v: Variant = pick(b.stats[key], lv)
	return v if v is String else ""


## Seconds the buff lasts at a level: the buff block's dur_ms, else the skill's own.
static func dur_sec(id: String, lv: int) -> float:
	var b: Variant = get_skill(id).buff
	if b is Dictionary and b.has("dur_ms"):
		return float(pick(b.dur_ms, lv)) / 1000.0
	return level_value(id, "dur_ms", lv) / 1000.0


## {type, chance, dur_ms} of the skill's status at a level, or {} when it has none.
static func status_at(id: String, lv: int) -> Dictionary:
	var st: Variant = get_skill(id).status
	if not st is Dictionary:
		return {}
	return {"type": str(st.type), "chance": float(pick(st.chance, lv)), "dur_ms": float(pick(st.get("dur_ms", 0), lv))}


## The numbers one cast needs at a given skill level.
static func at_level(id: String, lv: int) -> Dictionary:
	var s := get_skill(id)
	return {
		"id": id,
		"name": s.name,
		"level": lv,
		"handler": s.handler,
		"target": s.target,
		"range": s.range,
		"element": element_id(s.element),
		"sp": int(level_value(id, "sp", lv)),
		"cast_ms": level_value(id, "cast_ms", lv),
		"delay_ms": level_value(id, "delay_ms", lv),
		"cd_ms": level_value(id, "cd_ms", lv),
		"power": level_value(id, "power", lv),
		"hits": maxi(int(level_value(id, "hits", lv)), 1),
		"heal": level_value(id, "heal", lv) if s.lv.has("heal") else level_value(id, "value", lv),
		"value": level_value(id, "value", lv),
		"aoe": s.aoe,
		"anim": s.anim,
	}


static func _all() -> Dictionary:
	if _skills.is_empty():
		var raw := DataFile.read(PATH)
		for id: String in raw:
			_skills[id] = _parse(id, raw[id])
		_load_jobs()
	return _skills


static func _load_jobs() -> void:
	_jobs.clear()
	_job_order.clear()
	var index := DataFile.read(INDEX_PATH)
	for j: Dictionary in index.get("jobs", []):
		_jobs[j.job] = {"job": str(j.job), "name": str(j.name), "tier": int(j.tier), "parent": str(j.get("parent", "") if j.get("parent") != null else "")}
		_job_order.append(str(j.job))


static func _parse(id: String, r: Dictionary) -> Dictionary:
	var skill := {
		"id": id,
		"name": str(r.name),
		"desc": str(r.get("desc", "")),
		"type": str(r.type),
		"job": str(r.job),
		"max_level": int(r.max_lv),
		"requires": _requires(r, "requires"),
		## Either-or prerequisites: one of these is enough (only two Troubadour skills use it).
		"requires_any": _requires(r, "requires_any"),
		"tree": r.get("tree", [0, 0]),
		"quest": bool(r.get("quest", false)),
		"target": str(r.target),
		"range": int(r.range),
		"element": r.get("element"),
		"handler": str(r.handler),
		"weapon_req": _strings(r.get("weapon_req", [])),
		"weapon_forbid": _strings(r.get("weapon_forbid", [])),
		"gear_req": _strings(r.get("gear_req", [])),
		"aoe": r.get("aoe"),
		"lv": r.lv,
		"status": r.get("status"),
		"buff": r.get("buff"),
		"interrupt": bool(r.get("interrupt", false)),
		"anim": r.anim,
	}
	var elem: Variant = skill.element
	if elem != null and not ELEMENT_MAP.has(str(elem)):
		push_error("SkillDB: %s has unknown element '%s'" % [id, elem])
	if element_id(elem) != "" and not ElementDB.has(element_id(elem)):
		push_error("SkillDB: %s maps to unknown ElementDB id '%s'" % [id, element_id(elem)])
	return skill


## Prerequisites as [{skill, level}] from the given key.
static func _requires(r: Dictionary, key: String) -> Array:
	var out: Array = []
	for q: Dictionary in r.get(key, []):
		out.append({"skill": str(q.skill), "level": int(q.level)})
	return out


static func _strings(values: Array) -> Array[String]:
	var out: Array[String] = []
	for v in values:
		out.append(str(v))
	return out
