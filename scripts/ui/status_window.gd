class_name StatusWindow
extends UiWindow
## Alt+A: the six stats with a + button each (the cost is shown), the points left, and the derived numbers.

const ROWS := ["str", "agi", "vit", "int", "dex", "luk"]
const NAMES := {"str": "STR", "agi": "AGI", "vit": "VIT", "int": "INT", "dex": "DEX", "luk": "LUK"}
const HINTS := {
	"str": "Menambah ATK jarak dekat dan daya angkut.",
	"agi": "Menambah FLEE dan kecepatan serang.",
	"vit": "Menambah HP, DEF dan pemulihan HP.",
	"int": "Menambah MATK, SP dan MDEF.",
	"dex": "Menambah HIT, ATK jarak jauh dan mempercepat cast.",
	"luk": "Menambah CRIT dan lolos sempurna.",
}

## Width, where the text starts (inside the inset) and the width of one of the two derived-stat columns.
const W := 290.0
const TEXT_X := 22.0
const COL := (W - TEXT_X * 2.0) / 2.0 + UiKit.GAP

var hud: Hud
var values := {}
var plus_buttons := {}
var points_label: Label
var derived_labels: Array[Label] = []
var _dirty := true


func _init(h: Hud) -> void:
	super("Status", Vector2(W, 330))
	hud = h


func mark_dirty() -> void:
	_dirty = true


func build() -> void:
	UiKit.nine(self, "inset", Vector2(UiWindow.PAD, 31), Vector2(W - UiWindow.PAD * 2.0, 164))
	for i in ROWS.size():
		var s: String = ROWS[i]
		var y := 38.0 + i * 26.0
		var name_l := UiKit.label(self, NAMES[s], 13, "text", Vector2(TEXT_X, y))
		name_l.add_theme_constant_override("outline_size", 0)
		var v := UiKit.label(self, "", 14, "text", Vector2(40, y - 1))
		v.size = Vector2(50, 20)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		values[s] = v
		var bonus := UiKit.label(self, "", 11, "good", Vector2(95, y + 2))
		bonus.name = "Bonus" + s
		var b := UiKit.tiny_button(self, "btn_plus", Vector2(129, y + 1), func() -> void: hud.player.raise_stat(s))
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.mouse_entered.connect(func() -> void: hud.show_tip({"title": NAMES[s], "body": HINTS[s], "rows": [["Biaya naik", "%d poin" % hud.player.stat_cost(s)]]}, b))
		b.mouse_exited.connect(func() -> void: hud.hide_tip(b))
		plus_buttons[s] = b
		var cost := UiKit.label(self, "", 11, "muted", Vector2(153, y + 2))
		cost.name = "Cost" + s
	var names := ["ATK", "MATK", "HIT", "FLEE", "CRIT", "DEF", "MDEF", "ASPD"]
	for i in names.size():
		var col := i % 2
		var row := i / 2
		var y := 204.0 + row * 19.0
		# Two columns, each name then its value right-aligned, with a clear gap before the next column.
		UiKit.label(self, names[i], 11, "text", Vector2(TEXT_X + col * COL, y))
		var vl := UiKit.label(self, "", 11, "text", Vector2(TEXT_X + 34 + col * COL, y))
		vl.size = Vector2(COL - 34 - UiKit.GAP * 2.0, 16)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		derived_labels.append(vl)
	var rule := ColorRect.new()
	rule.color = Color(UiDB.color("line"), 0.35)
	rule.position = Vector2(TEXT_X, 286)
	rule.size = Vector2(W - TEXT_X * 2.0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rule)
	UiKit.label(self, "Poin status", 11, "muted", Vector2(TEXT_X, 297))
	points_label = UiKit.label(self, "", 14, "gold_dk", Vector2(W - TEXT_X - 96, 295))
	points_label.size = Vector2(96, 20)
	points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func sync() -> void:
	if not visible or hud.player == null:
		return
	var p := hud.player
	points_label.text = str(p.stat_points)
	for s: String in ROWS:
		(values[s] as Label).text = str(p.stats[s])
		var extra: int = p.stat(s) - int(p.stats[s])
		(find_child("Bonus" + s, false, false) as Label).text = "+%d" % extra if extra > 0 else ""
		var b: TextureButton = plus_buttons[s]
		b.disabled = p.stat_points < p.stat_cost(s)
		(find_child("Cost" + s, false, false) as Label).text = "%d poin" % p.stat_cost(s)
	var vals := [
		"%d ~ %d" % [p.atk_min, p.atk_max], "%d ~ %d" % [p.matk_min(), p.matk_max()], str(p.hit),
		"%d +%d" % [p.flee, int(p.perfect_dodge)], "%.1f%%" % p.crit, str(p.def), str(int(p.mod("mdef"))),
		"%d" % int(p.aspd),
	]
	for i in vals.size():
		derived_labels[i].text = vals[i]
