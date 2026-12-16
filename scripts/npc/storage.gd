class_name Storage
extends RefCounted
## Ratri's Pigeon Guild storage: 300 slots shared by every character of the account, so it lives in its
## own file (user://storage.json) and not in a character's save. Opening it costs OPEN_FEE Keping.
## Items are the same item ids as the bag (refined and enchanted ones too).

signal changed

const SLOTS := 300
const FILE_VERSION := 1

## Tests point this somewhere else so they never touch the real storage.
static var path := "user://storage.json"

var bag := Inventory.new()


func _init() -> void:
	bag.max_slots = SLOTS


static func open_fee() -> int:
	return int(NpcSpec.functions("ratri").storage.open_fee_zel)


## The account storage as the file holds it (empty when there is none yet).
static func load_account() -> Storage:
	var s := Storage.new()
	if not FileAccess.file_exists(path):
		return s
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary or int(d.get("version", 0)) != FILE_VERSION or not d.get("items") is Dictionary:
		push_warning("Storage: %s is unreadable, starting empty" % path)
		return s
	for id: String in d.items:
		var n: Variant = d.items[id]
		if (n is float or n is int) and int(n) > 0 and ItemDB.has_item(id):
			s.bag.add(id, int(n))
	return s


func save() -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Storage: cannot write %s" % tmp)
		return false
	f.store_string(JSON.stringify({"version": FILE_VERSION, "items": bag.items}, "\t"))
	f.close()
	return DirAccess.rename_absolute(tmp, path) == OK


func count(id: String) -> int:
	return bag.count(id)


func used_slots() -> int:
	return bag.items.size()


## Ids in this storage of one bag tab ("item", "equip" or "etc"), in the order they were stored.
func ids_in_tab(tab: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in bag.items:
		if ItemDB.tab(id) == tab:
			out.append(id)
	return out


## Why `amount` of an item cannot go into the storage, or "".
func deposit_blocker(p: Player, id: String, amount: int) -> String:
	if amount < 1 or p.inventory.count(id) < amount:
		return "tidak ada di tas"
	if not bag.can_add(id):
		return "gudang penuh"
	return ""


func deposit(p: Player, id: String, amount: int) -> bool:
	if deposit_blocker(p, id, amount) != "":
		return false
	p.inventory.remove(id, amount)
	bag.add(id, amount)
	changed.emit()
	return save()


func withdraw_blocker(p: Player, id: String, amount: int) -> String:
	if amount < 1 or bag.count(id) < amount:
		return "tidak ada di gudang"
	if not p.inventory.can_add(id):
		return "tas penuh"
	return ""


func withdraw(p: Player, id: String, amount: int) -> bool:
	if withdraw_blocker(p, id, amount) != "":
		return false
	bag.remove(id, amount)
	p.inventory.add(id, amount)
	changed.emit()
	return save()
