class_name ItemDB
## Item data, loaded once from res://data/items.json.
## Items with a "ui_icon" field use that icon of the design page's item atlas (res://ui/); an old
## "icon" field still picks res://assets/sprites/items/icon_{icon}.svg; the rest are drawn as a colored box.
## Bag tab: "item" (Pakai), "equip" (Perlengkapan) or "etc" (Lain-lain); `tab` overrides the type default.

const PATH := "res://data/items.json"
const ICON_PATH := "res://assets/sprites/items/icon_%s.svg"

enum Type { USABLE, ETC, EQUIP }

## A piece of gear a smith or enchanter worked on is its own item id: "base+3" for a +3 weapon,
## "base+3#int2.str1" with two enchants ("<stat><value>": str agi vit int dex luk, hp = MaxHP %, aspd).
## Such an id behaves like any other: get_item() builds its data from the base item, so every
## window, save and fight reads the refined ATK/DEF and the enchant bonuses with no special case.
const REFINE_SEP := "+"
const ENCHANT_SEP := "#"
const ENCHANT_STATS := ["str", "agi", "vit", "int", "dex", "luk"]

static var _items: Dictionary = {}
static var _made: Dictionary = {}


static func get_item(id: String) -> Dictionary:
	var all := _all()
	if all.has(id):
		return all[id]
	if not _made.has(id):
		_made[id] = _make(id)
	return _made[id]


static func has_item(id: String) -> bool:
	return _all().has(id) or (_is_instance_id(id) and _all().has(base_id(id)) and _valid_refine(id) and not enchants_of(id).has("?"))


## The data item behind an id (the id itself for a plain item).
static func base_id(id: String) -> String:
	return id.get_slice(ENCHANT_SEP, 0).get_slice(REFINE_SEP, 0)


static func refine_of(id: String) -> int:
	var head := id.get_slice(ENCHANT_SEP, 0)
	return int(head.get_slice(REFINE_SEP, 1)) if head.contains(REFINE_SEP) else 0


## Enchant tokens of an id in slot order ("int2"); a malformed one shows up as "?".
static func enchants_of(id: String) -> Array[String]:
	var out: Array[String] = []
	if not id.contains(ENCHANT_SEP):
		return out
	for t in id.get_slice(ENCHANT_SEP, 1).split(".", false):
		out.append(t if _parse_enchant(t).size() == 2 else "?")
	return out


static func make_id(base: String, refine: int, enchants: Array) -> String:
	var out := base
	if refine > 0:
		out += REFINE_SEP + str(refine)
	if not enchants.is_empty():
		out += ENCHANT_SEP + ".".join(enchants)
	return out


static func _valid_refine(id: String) -> bool:
	var head := id.get_slice(ENCHANT_SEP, 0)
	return not head.contains(REFINE_SEP) or head.get_slice(REFINE_SEP, 1).is_valid_int()


static func _is_instance_id(id: String) -> bool:
	return id.contains(REFINE_SEP) or id.contains(ENCHANT_SEP)


## ["str", 2] for "str2", [] when it is not a valid enchant token.
static func _parse_enchant(token: String) -> Array:
	var key := token.rstrip("0123456789")
	var num := token.substr(key.length())
	if not num.is_valid_int() or not (key in ENCHANT_STATS or key == "hp" or key == "aspd"):
		return []
	return [key, int(num)]


static func _make(id: String) -> Dictionary:
	var item: Dictionary = _all()[base_id(id)].duplicate(true)
	var refine := refine_of(id)
	var texts: Array[String] = []
	if refine > 0:
		item.name = "%s +%d" % [item.name, refine]
		if item.weapon_type != "":
			item.atk += refine * Refine.atk_per_level(base_id(id))
		else:
			item.def += refine * Refine.def_per_level()
	for token in enchants_of(id):
		var e := _parse_enchant(token)
		var key: String = e[0]
		var value: int = e[1]
		var bonus_key: String = {"hp": "maxhp_pct", "aspd": "aspd"}.get(key, key)
		item.bonus[bonus_key] = int(item.bonus.get(bonus_key, 0)) + value
		texts.append(enchant_text(token))
	if not texts.is_empty():
		item.desc = "%s Pesona: %s." % [item.desc, ", ".join(texts)]
	return item


## "INT +2", "MaxHP +3%", "ASPD +1" for a token.
static func enchant_text(token: String) -> String:
	var e := _parse_enchant(token)
	if e.is_empty():
		return token
	match str(e[0]):
		"hp": return "MaxHP +%d%%" % e[1]
		"aspd": return "ASPD +%d" % e[1]
	return "%s +%d" % [str(e[0]).to_upper(), e[1]]


static func all_ids() -> Array:
	return _all().keys()


static func is_unidentified(id: String) -> bool:
	return not get_item(id).appraise.is_empty()


static func is_usable(id: String) -> bool:
	return get_item(id).type == Type.USABLE


static func is_equipment(id: String) -> bool:
	return get_item(id).type == Type.EQUIP


## Bag tab of an item: "item", "equip" or "etc".
static func tab(id: String) -> String:
	return get_item(id).tab


static func _all() -> Dictionary:
	if _items.is_empty():
		var raw := DataFile.read(PATH)
		for id in raw:
			_items[id] = _parse(raw[id])
	return _items


static func _parse(r: Dictionary) -> Dictionary:
	var type: Type = Type.USABLE if r.type == "usable" else (Type.EQUIP if r.type == "equip" else Type.ETC)
	var item := {
		"name": str(r.name),
		"type": type,
		"tab": str(r.get("tab", {Type.USABLE: "item", Type.EQUIP: "equip", Type.ETC: "etc"}[type])),
		"rarity": int(r.get("rarity", 0)),
		"weight": int(r.get("weight", 1)),
		## Equipment: slot, weapon type/ATK/delay, armor numbers, stat bonuses and the gear flag it grants.
		"slot": str(r.get("slot", "")),
		"weapon_type": str(r.get("weapon_type", "")),
		"atk": int(r.get("atk", 0)),
		"delay": float(r.get("delay", 0.0)),
		"def": int(r.get("def", 0)),
		"mdef": int(r.get("mdef", 0)),
		"bonus": r.get("bonus", {}),
		"gear": str(r.get("gear", "")),
		"cure": bool(r.get("cure", false)),
		"color": Color.html(r.color),
		"desc": str(r.get("desc", "")),
		## Keping an NPC pays for one of this item. 0 = cannot be sold.
		"sell": maxi(int(r.get("sell", 0)), 0),
		## [{item, chance}] an unidentified item turns into (Jeweler's Squint). Empty = nothing to appraise.
		"appraise": r.get("appraise", []),
	}
	if r.has("heal_hp"):
		item.heal_hp = int(r.heal_hp)
	if r.has("heal_sp"):
		item.heal_sp = int(r.heal_sp)
	item.icon = null
	if r.has("ui_icon"):
		item.icon = UiDB.item_icon(str(r.ui_icon))
		if item.icon == null:
			push_error("ItemDB: %s has an unknown ui_icon '%s'" % [r.name, r.ui_icon])
	elif r.has("icon"):
		item.icon = load(ICON_PATH % r.icon)
		if item.icon == null:
			push_error("ItemDB: %s has a missing icon '%s'" % [r.name, r.icon])
	return item
