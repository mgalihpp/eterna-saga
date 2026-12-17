class_name ForgeWindow
extends ServiceWindow
## "Tempa Empu Dharu": pick a weapon or armor, see +N -> +N+1 with the ore, the Keping and the odds, then forge.
## Under the safe limit it always works; past it a red warning says the piece breaks on failure.

const SIZE := Vector2(400, 480)

var picker: ItemPicker
var name_label: Label
var step_label: Label
var effect_label: Label
var tier_label: Label
var material_label: Label
var cost_label: Label
var chance_label: Label
var warning_box: Control
var warning_label: Label
var result_label: Label
var forge_button: Button
var chance_fill: ColorRect
var _icon: UiSlot
var _material_icon: UiSlot
var _chance_bar: ColorRect


func _init(h: Hud) -> void:
	super(h, "Tempa Empu Dharu", SIZE)
	pos_key = "Tempa"
	UiKit.label(self, "Pilih barang dari tas", 12, "muted", Vector2(14, 32))
	picker = ItemPicker.new(h, 8, 2)
	picker.position = Vector2(12, 52)
	add_child(picker)
	picker.picked.connect(func(_e: Dictionary) -> void: refresh())
	UiKit.nine(self, "inset", Vector2(12, 150), Vector2(376, 92))
	_icon = UiSlot.new(48.0)
	_icon.position = Vector2(22, 168)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	name_label = UiKit.label(self, "", 14, "text", Vector2(82, 160))
	step_label = UiKit.label(self, "", 20, "gold_dk", Vector2(82, 182))
	effect_label = UiKit.label(self, "", 11, "muted", Vector2(250, 190))
	tier_label = UiKit.label(self, "", 11, "muted", Vector2(82, 218))
	UiKit.label(self, "Bahan", 12, "muted", Vector2(16, 256))
	_material_icon = UiSlot.new(30.0)
	_material_icon.position = Vector2(76, 252)
	_material_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_material_icon)
	material_label = UiKit.label(self, "", 12, "text", Vector2(116, 258))
	UiKit.label(self, "Biaya", 12, "muted", Vector2(16, 290))
	cost_label = UiKit.label(self, "", 13, "gold_dk", Vector2(76, 289))
	UiKit.label(self, "Peluang berhasil", 12, "muted", Vector2(16, 316))
	chance_label = UiKit.label(self, "", 14, "gold_dk", Vector2(300, 314))
	chance_label.size = Vector2(88, 20)
	chance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_chance_bar = ColorRect.new()
	_chance_bar.color = Color(UiDB.color("line"), 0.25)
	_chance_bar.position = Vector2(14, 338)
	_chance_bar.size = Vector2(372, 12)
	_chance_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_chance_bar)
	chance_fill = ColorRect.new()
	chance_fill.color = Color.html("#e0a030")
	chance_fill.position = Vector2(1, 1)
	chance_fill.size = Vector2(370, 10)
	chance_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chance_bar.add_child(chance_fill)
	warning_box = Control.new()
	warning_box.position = Vector2(12, 358)
	warning_box.size = Vector2(376, 52)
	warning_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(warning_box)
	var back := ColorRect.new()
	back.color = Color.html("#f6d9d2")
	back.size = warning_box.size
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	warning_box.add_child(back)
	warning_label = UiKit.label(warning_box, "", 11, "text", Vector2(8, 4))
	wrap_label(warning_label, 360.0)
	warning_label.size.y = 44.0
	warning_label.text = "Udah lewat batas aman. Kalau gagal, barangnya hancur beserta kartunya. Bahan dan Keping tetap kepakai."
	warning_label.add_theme_color_override("font_color", Color.html("#a8301c"))
	result_label = UiKit.label(self, "", 12, "text", Vector2(14, 416))
	result_label.size = Vector2(372, 18)
	button("Batal", Vector2(196, 442), Vector2(90, 28), close)
	forge_button = button("Tempa", Vector2(294, 442), Vector2(94, 28), forge, "primary")
	forge_button.name = "ForgeButton"
	player.stats_changed.connect(refresh)
	player.inventory.changed.connect(refresh)


func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot in Player.EQUIP_SLOTS:
		var id: String = player.equipment.get(slot, "")
		if id != "" and Refine.kind(id) != "":
			out.append({"id": id, "slot": slot})
	for id: String in player.inventory.items:
		if Refine.kind(id) != "":
			out.append({"id": id, "slot": ""})
	return out


func refresh() -> void:
	if not visible or player == null:
		return
	picker.set_entries(entries())
	var e := picker.selected_entry
	var has := not e.is_empty()
	forge_button.disabled = not has
	warning_box.visible = false
	for l: Label in [name_label, step_label, effect_label, tier_label, material_label, cost_label, chance_label]:
		l.text = ""
	_icon.set_icon(null)
	_icon.refine = 0
	_material_icon.set_icon(ItemDB.get_item(Refine.material()).icon)
	chance_fill.size.x = 0
	if not has:
		name_label.text = "Pilih barang yang mau ditempa"
		return
	var id: String = e.id
	var k := Refine.kind(id)
	var lv := ItemDB.refine_of(id)
	var d := ItemDB.get_item(ItemDB.base_id(id))
	_icon.set_icon(d.icon)
	_icon.rarity = d.rarity
	_icon.refine = lv
	name_label.text = d.name
	tier_label.text = "%s, batas aman +%d" % [Refine.tier_text(id), Refine.safe_limit(k)]
	if lv >= Refine.max_level():
		step_label.text = "+%d (maksimal)" % lv
		forge_button.disabled = true
		return
	step_label.text = "+%d  >  +%d" % [lv, lv + 1]
	if k.begins_with("weapon"):
		effect_label.text = "ATK +%d" % Refine.atk_per_level(id)
	else:
		effect_label.text = "DEF +%d" % Refine.def_per_level()
	material_label.text = "%s x1 (punya %d)" % [ItemDB.get_item(Refine.material()).name, player.inventory.count(Refine.material())]
	cost_label.text = "%s Keping" % UiKit.format_number(Refine.cost(k))
	var odds := Refine.chance(k, lv)
	chance_label.text = "%d%%" % odds
	chance_fill.size.x = 370.0 * odds / 100.0
	warning_box.visible = odds < 100
	forge_button.disabled = Refine.blocker(player, id, e.slot) != ""


func select_id(id: String, slot := "") -> bool:
	for e in picker.entries:
		if e.id == id and e.slot == slot:
			picker.select(e)
			return true
	return false


## The Tempa button. `roll` 0..99.99 fixes the dice for a test; the default is a random one.
func forge(roll := -1.0) -> Dictionary:
	var e := picker.selected_entry
	if e.is_empty():
		return {"ok": false, "result": "blocked", "why": "pilih barang dulu"}
	var out := Refine.attempt(player, e.id, e.slot, roll)
	match out.result:
		"success":
			say(result_label, "Berhasil! %s" % ItemDB.get_item(out.id).name)
			picker.selected_entry = {"id": out.id, "slot": e.slot}
		"fail":
			say(result_label, "Gagal... %s hancur." % ItemDB.get_item(e.id).name, false)
			picker.selected_entry = {}
		_:
			say(result_label, str(out.why).capitalize(), false)
	refresh()
	return out
