class_name RulesWindow
extends ServiceWindow
## "Aturan tempa": Empu Dharu's safe limits per kind of piece and the odds past them (from the spec).

const SIZE := Vector2(400, 300)
const INNER := SIZE.x - UiWindow.PAD * 2.0

var lines: Array[Label] = []


func _init(h: Hud) -> void:
	super(h, "Aturan tempa", SIZE)
	pos_key = "Aturan tempa"
	var ok := text("Sampai batas aman: pasti berhasil.", Vector2(UiWindow.PAD, 34), INNER, 13)
	ok.add_theme_color_override("font_color", Color.html("#2f7a2f"))
	var bad := text("Lewat batas aman: bisa gagal, barangnya hancur.", Vector2(UiWindow.PAD, 54), INNER, 13)
	bad.add_theme_color_override("font_color", Color.html("#a8301c"))
	var y := 84.0
	for k: String in Refine.spec().safe_limit:
		UiKit.nine(self, "inset", Vector2(UiWindow.PAD, y), Vector2(INNER, 26))
		var name_l := UiKit.label(self, _kind_text(k), 12, "text", Vector2(UiWindow.PAD + UiKit.GAP, y + 4))
		lines.append(name_l)
		var safe_l := UiKit.label(self, "aman sampai +%d" % Refine.safe_limit(k), 12, "text", Vector2(SIZE.x - UiWindow.PAD - UiKit.GAP - 160, y + 4))
		safe_l.size = Vector2(160, 18)
		safe_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		y += 30.0
	var odds := "Peluang di atas batas aman (senjata tingkat 4): "
	var k4 := "weapon_tier_4"
	var parts: Array[String] = []
	for lv in range(Refine.safe_limit(k4), Refine.max_level()):
		parts.append("+%d %d%%" % [lv + 1, Refine.chance(k4, lv)])
	# The odds line wraps over the full width; Tutup sits under it and the window ends one padding below.
	var note := text(odds + "  ".join(parts), Vector2(UiWindow.PAD, y + 4.0), INNER, 11, "muted")
	var font := note.get_theme_font("font")
	y += 4.0 + font.get_multiline_string_size(note.text, HORIZONTAL_ALIGNMENT_LEFT, INNER, note.get_theme_font_size("font_size")).y + UiKit.GAP
	button("Tutup", Vector2(SIZE.x - UiWindow.PAD - 98, y), Vector2(98, UiKit.BTN_H), close)
	resize_window(Vector2(SIZE.x, y + UiKit.BTN_H + UiWindow.PAD))


static func _kind_text(k: String) -> String:
	return "Senjata tingkat %s" % k.get_slice("_", 2) if k.begins_with("weapon") else "Zirah dan aksesori"
