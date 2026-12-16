class_name Refine
## Empu Dharu's smithing: +1, +2 ... on weapons and armor. Up to the safe limit it always works.
## Past it the spec's odds apply, and a failure destroys the piece; the ore and the Keping are spent
## either way. All numbers come from NpcSpec (dharu.functions.refine), weapons are sorted into the
## tiers of the spec by their base ATK.

const SLOT_ARMOR := ["kepala_atas", "kepala_tengah", "kepala_bawah", "badan", "jubah", "tangan_kiri", "sepatu", "aksesori"]
## Base ATK up to each weapon tier (tier 4 is everything above the last one).
const TIER_ATK := [24, 34, 49]


static func spec() -> Dictionary:
	return NpcSpec.functions("dharu").refine


static func max_level() -> int:
	return int(spec().max)


static func material() -> String:
	return str(spec().material_weapon)


## "weapon_tier_1" .. "weapon_tier_4", "armor", or "" for what cannot be refined.
static func kind(id: String) -> String:
	if not ItemDB.has_item(id) or not ItemDB.is_equipment(id):
		return ""
	var d := ItemDB.get_item(ItemDB.base_id(id))
	if d.weapon_type != "":
		for i in TIER_ATK.size():
			if d.atk <= TIER_ATK[i]:
				return "weapon_tier_%d" % (i + 1)
		return "weapon_tier_%d" % (TIER_ATK.size() + 1)
	return "armor" if str(d.slot) in SLOT_ARMOR else ""


static func tier_text(id: String) -> String:
	var k := kind(id)
	return "Senjata tingkat %s" % k.get_slice("_", 2) if k.begins_with("weapon") else "Zirah dan aksesori"


static func safe_limit(k: String) -> int:
	return int(spec().safe_limit[k])


static func cost(k: String) -> int:
	return int(spec().cost_zel[k])


## ATK a weapon gains per level (the id may be refined already).
static func atk_per_level(id: String) -> int:
	return int(spec().atk_per_level.get(kind(ItemDB.base_id(id)), 0))


static func def_per_level() -> int:
	return int(spec().def_per_level_armor)


## Percent chance that +from becomes +from+1.
static func chance(k: String, from: int) -> int:
	if from < safe_limit(k):
		return 100
	return int(spec().chance_over_safe_percent[k][clampi(from, 0, max_level() - 1)])


## True when the next step is past the safe limit (it can fail and destroy the piece).
static func risky(id: String) -> bool:
	return chance(kind(id), ItemDB.refine_of(id)) < 100


## Why `id` cannot be refined by this player now, or "".
static func blocker(p: Player, id: String, slot := "") -> String:
	var k := kind(id)
	if k == "":
		return "bukan senjata atau zirah"
	if ItemDB.refine_of(id) >= max_level():
		return "sudah +%d, tidak bisa lebih tinggi" % max_level()
	if not has_copy(p, id, slot):
		return "barangnya tidak ada"
	if p.inventory.count(material()) < 1:
		return "butuh %s" % ItemDB.get_item(material()).name
	if p.keping < cost(k):
		return "Keping kurang (butuh %s)" % UiKit.format_number(cost(k))
	if slot == "" and p.inventory.count(id) > 1 and not p.inventory.can_add(next_id(id)):
		return "tas penuh"
	return ""


static func next_id(id: String) -> String:
	return ItemDB.make_id(ItemDB.base_id(id), ItemDB.refine_of(id) + 1, ItemDB.enchants_of(id))


static func has_copy(p: Player, id: String, slot: String) -> bool:
	return (p.equipment.get(slot, "") == id) if slot != "" else p.inventory.count(id) > 0


## One forging try. `roll` is 0..99.99 (a test passes its own). Returns {ok, result, id}:
## result is "blocked" (nothing spent), "success" (id = the new piece) or "fail" (the piece is gone).
static func attempt(p: Player, id: String, slot := "", roll := -1.0) -> Dictionary:
	var why := blocker(p, id, slot)
	if why != "":
		return {"ok": false, "result": "blocked", "why": why, "id": id}
	var k := kind(id)
	var odds := chance(k, ItemDB.refine_of(id))
	p.inventory.remove(material())
	p.keping -= cost(k)
	var r := randf() * 100.0 if roll < 0.0 else roll
	if r < odds:
		var made := next_id(id)
		p.replace_item(id, made, slot)
		p.stats_changed.emit()
		AudioManager.ui("ui_equip")
		return {"ok": true, "result": "success", "id": made}
	p.destroy_item(id, slot)
	p.stats_changed.emit()
	return {"ok": false, "result": "fail", "id": id}
