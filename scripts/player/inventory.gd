class_name Inventory
extends RefCounted
## Item id -> amount. Stackable, keeps pickup order (Dictionary is ordered).

signal changed

const MAX_SLOTS := 20

var items: Dictionary[String, int] = {}


func add(id: String, amount := 1) -> bool:
	if not items.has(id) and items.size() >= MAX_SLOTS:
		return false
	items[id] = items.get(id, 0) + amount
	changed.emit()
	return true


func remove(id: String, amount := 1) -> bool:
	if count(id) < amount:
		return false
	items[id] -= amount
	if items[id] <= 0:
		items.erase(id)
	changed.emit()
	return true


func clear() -> void:
	items.clear()
	changed.emit()


func count(id: String) -> int:
	return items.get(id, 0)
