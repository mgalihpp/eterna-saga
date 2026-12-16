class_name ItemDB
## Item data, loaded once from res://data/items.json.
## Items with a "ui_icon" field use that icon of the design page's item atlas (res://ui/); an old
## "icon" field still picks res://assets/sprites/items/icon_{icon}.svg; the rest are drawn as a colored box.
## Bag tab: "item" (Pakai), "equip" (Perlengkapan) or "etc" (Lain-lain); `tab` overrides the type default.

const PATH := "res://data/items.json"
const ICON_PATH := "res://assets/sprites/items/icon_%s.svg"

enum Type { USABLE, ETC, EQUIP }

static var _items: Dictionary = {}


static func get_item(id: String) -> Dictionary:
	return _all()[id]


static func has_item(id: String) -> bool:
	return _all().has(id)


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
