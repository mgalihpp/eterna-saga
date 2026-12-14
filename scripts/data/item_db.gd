class_name ItemDB
## Item data for the preview. Moves to a JSON loader in Fase 2.
## Every item is drawn as a colored box until real art exists.

enum Type { USABLE, ETC }

const ITEMS := {
	"red_potion": {"name": "Red Potion", "type": Type.USABLE, "color": Color(0.9, 0.2, 0.2),
		"heal_hp": 45, "desc": "Pulihkan 45 HP"},
	"blue_potion": {"name": "Blue Potion", "type": Type.USABLE, "color": Color(0.25, 0.45, 1.0),
		"heal_sp": 15, "desc": "Pulihkan 15 SP"},
	"jelloo_gel": {"name": "Lendir Jelloo", "type": Type.ETC, "color": Color(0.6, 0.85, 1.0),
		"desc": "Bahan quest, bisa dijual"},
	"grubby_silk": {"name": "Benang Grubby", "type": Type.ETC, "color": Color(0.75, 0.95, 0.6),
		"desc": "Bahan quest, bisa dijual"},
	"hopkin_horn": {"name": "Tanduk Hopkin", "type": Type.ETC, "color": Color(0.95, 0.9, 0.7),
		"desc": "Bahan quest, bisa dijual"},
	"snarlhog_tusk": {"name": "Taring Snarlhog", "type": Type.ETC, "color": Color(0.95, 0.95, 0.9),
		"desc": "Bahan quest, bisa dijual"},
}


static func get_item(id: String) -> Dictionary:
	return ITEMS[id]


static func is_usable(id: String) -> bool:
	return ITEMS[id].type == Type.USABLE
