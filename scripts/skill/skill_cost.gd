class_name SkillCost
## What a cast uses up besides SP, from res://data/skill_costs.json (the "cost_extra" column of the
## skill design page in a form the game can check): catalyst items ("items", consumed), tools that
## stay in the bag ("keep"), one of several inks ("any_of"), HP ("hp"), Chi Pearls ("pearls", or one
## per skill level), and "free_with": a buff that waives the pearls. The cast refuses before it
## starts when something is missing; the cost is paid when the cast completes.

const PATH := "res://data/skill_costs.json"

static var _costs: Dictionary = {}


static func all() -> Dictionary:
	if _costs.is_empty():
		_costs = DataFile.read(PATH)
	return _costs


static func of(skill_id: String) -> Dictionary:
	return all().get(skill_id, {})


static func pearls_needed(p: Player, skill_id: String, lv: int) -> int:
	var c := of(skill_id)
	if c.has("free_with") and p.has_buff(str(c.free_with)):
		return 0
	if c.get("pearls_per_level", false):
		return lv
	return int(c.get("pearls", 0))


static func hp_needed(skill_id: String, lv: int) -> int:
	return int(of(skill_id).get("hp", 0))


## The ink (or any_of item) the cast would use: the first one in the bag, "" when none.
static func chosen_any(p: Player, skill_id: String) -> String:
	for id: String in of(skill_id).get("any_of", []):
		if p.inventory.count(id) > 0:
			return id
	return ""


## Why the cast cannot be paid, or "".
static func problem(p: Player, skill_id: String, lv: int) -> String:
	var c := of(skill_id)
	if c.is_empty():
		return ""
	for id: String in c.get("items", {}):
		if p.inventory.count(id) < int(c.items[id]):
			if not (c.get("first_time_only", false) and p.caster.stored_familiar):
				return "butuh %d %s" % [int(c.items[id]), ItemDB.get_item(id).name]
	for id: String in c.get("keep", {}):
		if p.inventory.count(id) < int(c.keep[id]):
			return "butuh %s" % ItemDB.get_item(id).name
	if c.has("any_of") and chosen_any(p, skill_id) == "":
		return "butuh salah satu tinta (%s)" % ", ".join((c.any_of as Array).map(func(i: String) -> String: return ItemDB.get_item(i).name))
	if hp_needed(skill_id, lv) > 0 and p.hp <= hp_needed(skill_id, lv):
		return "HP tidak cukup (butuh lebih dari %d)" % hp_needed(skill_id, lv)
	if p.pearls < pearls_needed(p, skill_id, lv):
		return "butuh %d Chi Pearl (punya %d)" % [pearls_needed(p, skill_id, lv), p.pearls]
	return ""


## Takes the catalysts, HP and pearls. Call after `problem` said "".
static func pay(p: Player, skill_id: String, lv: int) -> void:
	var c := of(skill_id)
	if c.is_empty():
		return
	var skip_items: bool = c.get("first_time_only", false) and p.caster.stored_familiar
	if not skip_items:
		for id: String in c.get("items", {}):
			p.inventory.remove(id, int(c.items[id]))
	if c.has("any_of"):
		p.inventory.remove(chosen_any(p, skill_id))
	p.hp = maxi(p.hp - hp_needed(skill_id, lv), 1)
	p.pearls -= pearls_needed(p, skill_id, lv)
	p.hp_changed.emit(p)
