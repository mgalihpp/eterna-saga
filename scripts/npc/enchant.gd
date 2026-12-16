class_name Enchant
## Mbah Kumis's whispers: up to three random bonuses per body armor, cloak, shoes or accessory.
## One try costs a Green Gem and Keping and works 85% of the time; a failure loses the gem (and the
## Keping) but keeps the piece and its old bonuses. Removing the enchants costs Keping and clears
## every slot. Numbers come from NpcSpec (kumis.functions.enchant).

const SLOT_TYPES := ["badan", "jubah", "sepatu", "aksesori"]


static func spec() -> Dictionary:
	return NpcSpec.functions("kumis").enchant


static func slots() -> int:
	return int(spec().slots_per_item)


static func gem() -> String:
	return str(spec().cost.item)


static func cost() -> int:
	return int(spec().cost.zel)


static func remove_cost() -> int:
	return int(spec().remove.zel)


static func success_percent() -> int:
	return int(spec().success_percent)


static func can_enchant(id: String) -> bool:
	return ItemDB.has_item(id) and ItemDB.is_equipment(id) and str(ItemDB.get_item(id).slot) in SLOT_TYPES


## Tokens ("int2") already on the piece, one per used slot.
static func used(id: String) -> Array[String]:
	return ItemDB.enchants_of(id)


## Rows of the table the window shows: [label, percent].
static func table() -> Array:
	return spec().bonus_table_percent


static func blocker(p: Player, id: String, slot := "") -> String:
	if not can_enchant(id):
		return "bukan badan, jubah, sepatu, atau aksesori"
	if not Refine.has_copy(p, id, slot):
		return "barangnya tidak ada"
	if used(id).size() >= slots():
		return "semua slot pesona sudah terisi"
	if p.inventory.count(gem()) < 1:
		return "butuh %s" % ItemDB.get_item(gem()).name
	if p.keping < cost():
		return "Keping kurang (butuh %s)" % UiKit.format_number(cost())
	if slot == "" and p.inventory.count(id) > 1 and not p.inventory.can_add(with_token(id, "str1")):
		return "tas penuh"
	return ""


static func with_token(id: String, token: String) -> String:
	var list := used(id)
	list.append(token)
	return ItemDB.make_id(ItemDB.base_id(id), ItemDB.refine_of(id), list)


## One random bonus token from the table: "int2", "hp3" or "aspd1".
static func roll_token(rng: RandomNumberGenerator) -> String:
	var rows := table()
	var pick := rng.randf() * 100.0
	var key := "str"
	for row in rows:
		pick -= float(row[1])
		if pick < 0.0:
			key = _key_of(str(row[0]))
			break
	if key == "rare":
		return "hp3" if rng.randf() < 0.5 else "aspd1"
	var v := rng.randf()
	return "%s%d" % [key, 1 if v < 0.6 else (2 if v < 0.9 else 3)]


static func _key_of(label: String) -> String:
	if label.begins_with("rare"):
		return "rare"
	return label.get_slice(" ", 0).to_lower()


## One try. Returns {ok, result, id, token}: result "blocked", "success" (id = enchanted piece,
## token = what was added) or "fail" (gem spent, piece unchanged).
static func attempt(p: Player, id: String, slot := "", rng: RandomNumberGenerator = null) -> Dictionary:
	var why := blocker(p, id, slot)
	if why != "":
		return {"ok": false, "result": "blocked", "why": why, "id": id, "token": ""}
	var r := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	p.inventory.remove(gem())
	p.keping -= cost()
	if r.randf() * 100.0 >= success_percent():
		p.stats_changed.emit()
		return {"ok": false, "result": "fail", "id": id, "token": ""}
	var token := roll_token(r)
	var made := with_token(id, token)
	p.replace_item(id, made, slot)
	p.stats_changed.emit()
	return {"ok": true, "result": "success", "id": made, "token": token}


static func remove_blocker(p: Player, id: String, slot := "") -> String:
	if not Refine.has_copy(p, id, slot):
		return "barangnya tidak ada"
	if used(id).is_empty():
		return "belum ada pesona"
	if p.keping < remove_cost():
		return "Keping kurang (butuh %s)" % UiKit.format_number(remove_cost())
	return ""


## Clears every enchant slot of the piece, keeping its refine level.
static func remove_all(p: Player, id: String, slot := "") -> Dictionary:
	var why := remove_blocker(p, id, slot)
	if why != "":
		return {"ok": false, "why": why, "id": id}
	var made := ItemDB.make_id(ItemDB.base_id(id), ItemDB.refine_of(id), [])
	p.keping -= remove_cost()
	p.replace_item(id, made, slot)
	p.stats_changed.emit()
	return {"ok": true, "id": made}
