class_name NpcSpec
## The numbers of the four service NPCs (Kalaya, Ratri, Empu Dharu, Mbah Kumis), read from
## res://npc/npc_spec.json: refine cost and odds, enchant table, storage size, gate prices. The
## JSON is the one place to tune them. Money in it is called Zel; the game's currency is Keping.

const PATH := "res://npc/npc_spec.json"

static var _spec: Dictionary = {}


static func all() -> Dictionary:
	if _spec.is_empty():
		_spec = DataFile.read(PATH)
	return _spec


## One NPC's block ("kalaya", "ratri", "dharu", "kumis").
static func npc(id: String) -> Dictionary:
	return all().npcs[id]


static func functions(id: String) -> Dictionary:
	return npc(id).functions


static func asset(id: String, key: String, index := 0) -> String:
	var v: Variant = npc(id).files[key]
	return "res://npc/" + str(v[index] if v is Array else v)
