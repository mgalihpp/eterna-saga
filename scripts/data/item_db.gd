class_name ItemDB
## Item data, loaded once from res://data/items.json.
## Every item is drawn as a colored box until real art exists.

const PATH := "res://data/items.json"

enum Type { USABLE, ETC }

static var _items: Dictionary = {}


static func get_item(id: String) -> Dictionary:
	return _all()[id]


static func has_item(id: String) -> bool:
	return _all().has(id)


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
	}
	if r.has("heal_hp"):
		item.heal_hp = int(r.heal_hp)
	if r.has("heal_sp"):
		item.heal_sp = int(r.heal_sp)
	return item
