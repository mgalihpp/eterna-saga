class_name ItemDB
## Item data, loaded once from res://data/items.json.
## Items with an "icon" field show res://assets/sprites/items/icon_{icon}.svg on the ground
## and in the bag; the rest are still drawn as a colored box.

const PATH := "res://data/items.json"
const ICON_PATH := "res://assets/sprites/items/icon_%s.svg"

enum Type { USABLE, ETC }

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


static func _all() -> Dictionary:
	if _items.is_empty():
		var raw := DataFile.read(PATH)
		for id in raw:
			_items[id] = _parse(raw[id])
	return _items


static func _parse(r: Dictionary) -> Dictionary:
	var item := {
		"name": str(r.name),
		"type": Type.USABLE if r.type == "usable" else Type.ETC,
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
	if r.has("icon"):
		item.icon = load(ICON_PATH % r.icon)
		if item.icon == null:
			push_error("ItemDB: %s has a missing icon '%s'" % [r.name, r.icon])
	return item
