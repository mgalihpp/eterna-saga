class_name RulesWindow
extends ServiceWindow
## "Aturan tempa": Empu Dharu's safe limits per kind of piece and the odds past them (from the spec).

const SIZE := Vector2(400, 300)

var lines: Array[Label] = []


func _init(h: Hud) -> void:
	super(h, "Aturan tempa", SIZE)
	pos_key = "Aturan tempa"
	var ok := text("Sampai batas aman: pasti berhasil.", Vector2(14, 34), 372, 13)
	ok.add_theme_color_override("font_color", Color.html("#2f7a2f"))
	var bad := text("Lewat batas aman: bisa gagal, barangnya hancur.", Vector2(14, 54), 372, 13)
	bad.add_theme_color_override("font_color", Color.html("#a8301c"))
	var y := 84.0
	for k: String in Refine.spec().safe_limit:
		UiKit.nine(self, "inset", Vector2(12, y), Vector2(376, 26))
		var name_l := UiKit.label(self, _kind_text(k), 12, "text", Vector2(20, y + 4))
		lines.append(name_l)
		var safe_l := UiKit.label(self, "aman sampai +%d" % Refine.safe_limit(k), 12, "text", Vector2(250, y + 4))
		safe_l.size = Vector2(130, 18)
		safe_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		y += 30.0
	var odds := "Peluang di atas batas aman (senjata tingkat 4): "
	var k4 := "weapon_tier_4"
	var parts: Array[String] = []
	for lv in range(Refine.safe_limit(k4), Refine.max_level()):
		parts.append("+%d %d%%" % [lv + 1, Refine.chance(k4, lv)])
	text(odds + "  ".join(parts), Vector2(14, y + 6.0), 372, 11, "muted")
	button("Tutup", Vector2(290, SIZE.y - 42.0), Vector2(98, 28), close)


static func _kind_text(k: String) -> String:
	return "Senjata tingkat %s" % k.get_slice("_", 2) if k.begins_with("weapon") else "Zirah dan aksesori"
