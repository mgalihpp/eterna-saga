class_name Inventory
extends RefCounted
## Item id -> amount. Stackable, keeps pickup order (Dictionary is ordered).

signal changed

const MAX_SLOTS := 100

## Slots this bag holds (the Pigeon Guild storage uses a bigger one).
var max_slots := MAX_SLOTS

var items: Dictionary[String, int] = {}


func add(id: String, amount := 1) -> bool:
	if not items.has(id) and items.size() >= max_slots:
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


## Room for one more of this item (a new slot, or a stack that already exists).
func can_add(id: String) -> bool:
	return items.has(id) or items.size() < max_slots


## True when the bag can take `add` after `remove` leaves it: a trade or a quest turn-in
## never half-applies when the bag is full. Both maps are item id -> amount.
func can_add_all(remove: Dictionary, add: Dictionary) -> bool:
	var after: Dictionary = items.duplicate()
	for id in remove:
		after[id] = after.get(id, 0) - int(remove[id])
		if after[id] <= 0:
			after.erase(id)
	for id in add:
		after[id] = 1
	return after.size() <= max_slots
