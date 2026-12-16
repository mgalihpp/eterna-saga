class_name ElementDB
## Element table, loaded once from res://data/elements.json. Five elements form one ring:
## each one beats the next ("beats"), so every element is strong against one and weak
## against another. Holy and ghost stand outside the ring as a pair that beat each other
## and meet the other five as neutral. "netral" (neutral) never gains or loses against anything.
##
## Damage multiplier for an attack of element A hitting a defender of element D at level L:
## - A beats D: 1 + (strong_pct - level_step_pct * (L - 1)) / 100, never a negative bonus.
## - D beats A: 1 - (weak_pct - level_step_pct * (L - 1)) / 100, never below 0 penalty.
## - Anything else, including the same element: 1.0.
## A higher defender level therefore shrinks both the bonus and the penalty, so a
## high-level monster resists elements better. Level 1 gives x1.4 / x0.6.

const PATH := "res://data/elements.json"
const NEUTRAL := "netral"

static var _elements: Dictionary = {}
static var _rules: Dictionary = {}


static func has(id: String) -> bool:
	return _all().has(id)


static func name_of(id: String) -> String:
	return _all()[id].name


static func all_ids() -> Array:
	return _all().keys()


static func max_level() -> int:
	_all()
	return int(_rules.max_level)


static func beats(attacker: String, defender: String) -> bool:
	return has(attacker) and _all()[attacker].get("beats", "") == defender


## Damage factor for one hit. Unknown ids count as neutral (1.0).
static func multiplier(attacker: String, defender: String, defender_level := 1) -> float:
	if not has(attacker) or not has(defender) or attacker == defender:
		return 1.0
	var step := int(_rules.level_step_pct) * (clampi(defender_level, 1, max_level()) - 1)
	if beats(attacker, defender):
		return 1.0 + maxf(int(_rules.strong_pct) - step, 0.0) / 100.0
	if beats(defender, attacker):
		return 1.0 - maxf(int(_rules.weak_pct) - step, 0.0) / 100.0
	return 1.0


static func _all() -> Dictionary:
	if _elements.is_empty():
		var raw := DataFile.read(PATH)
		_rules = raw.get("rules", {})
		for id in raw:
			if id == "rules":
				continue
			_elements[id] = _parse(id, raw[id])
		_validate()
	return _elements


static func _parse(id: String, r: Dictionary) -> Dictionary:
	return {
		"id": id,
		"name": str(r.get("name", id)),
		"color": Color.html(str(r.get("color", "#ffffff"))),
		"beats": str(r.get("beats", "")),
	}


static func _validate() -> void:
	if not _elements.has(NEUTRAL):
		push_error("ElementDB: %s must define '%s'" % [PATH, NEUTRAL])
	for id in _elements:
		var target: String = _elements[id].beats
		if target == "":
			continue
		if target == id or not _elements.has(target):
			push_error("ElementDB: %s beats unknown or own element '%s'" % [id, target])
	if not _rules.has("max_level") or int(_rules.max_level) < 1:
		push_error("ElementDB: %s rules.max_level must be at least 1" % PATH)
