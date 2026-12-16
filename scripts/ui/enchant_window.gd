class_name EnchantWindow
extends ServiceWindow
## "Pesona Mbah Kumis": pick body armor, a cloak, shoes or an accessory, see its three enchant slots and the table of
## bonuses a try can roll, then whisper one more (85%, Green Gem + Keping) or clear them all.

const SIZE := Vector2(412, 524)

var picker: ItemPicker
var name_label: Label
var slots_label: Label
var chip_labels: Array[Label] = []
var cost_label: Label
var odds_label: Label
var result_label: Label
var enchant_button: Button
var remove_button: Button
var _icon: UiSlot
var _gem_icon: UiSlot
## A fixed dice for a test (null = random).
var rng: RandomNumberGenerator


func _init(h: Hud) -> void:
	super(h, "Pesona Mbah Kumis", SIZE)
	pos_key = "Pesona"
	UiKit.label(self, "Pilih barang dari tas", 12, "muted", Vector2(14, 32))
	picker = ItemPicker.new(h, 8, 1)
	picker.position = Vector2(12, 52)
	add_child(picker)
	picker.picked.connect(func(_e: Dictionary) -> void: refresh())
	UiKit.nine(self, "inset", Vector2(12, 104), Vector2(388, 86))
	_icon = UiSlot.new(48.0)
	_icon.position = Vector2(22, 122)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	name_label = UiKit.label(self, "", 14, "text", Vector2(82, 112))
	slots_label = UiKit.label(self, "", 11, "muted", Vector2(82, 134))
	for i in Enchant.slots():
		var chip := PanelContainer.new()
		chip.position = Vector2(82 + i * 104, 156)
		chip.size = Vector2(98, 24)
		chip.add_theme_stylebox_override("panel", UiKit.box("tab_inactive"))
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(chip)
		var l := Label.new()
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", UiKit.fs(12))
		l.add_theme_color_override("font_color", UiDB.color("text"))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(l)
		chip_labels.append(l)
	UiKit.label(self, "Bonus acak yang bisa keluar di slot", 12, "muted", Vector2(14, 200))
	var y := 220.0
	for row: Array in Enchant.table():
		var t := UiKit.label(self, _row_text(str(row[0])), 12, "text", Vector2(20, y))
		t.name = "Row" + str(int(y))
		var pct := UiKit.label(self, "%d%%" % int(row[1]), 12, "text", Vector2(340, y))
		pct.size = Vector2(50, 18)
		pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		y += 20.0
	UiKit.label(self, "Biaya", 12, "muted", Vector2(16, y + 14.0))
	_gem_icon = UiSlot.new(30.0)
	_gem_icon.position = Vector2(66, y + 8.0)
	_gem_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gem_icon)
	cost_label = UiKit.label(self, "", 12, "text", Vector2(106, y + 8.0))
	cost_label.size = Vector2(290, 34)
	odds_label = UiKit.label(self, "", 11, "muted", Vector2(14, y + 52.0))
	wrap_label(odds_label, 384.0)
	odds_label.size.y = 34.0
	result_label = UiKit.label(self, "", 12, "text", Vector2(14, y + 92.0))
	result_label.size = Vector2(384, 18)
	remove_button = button("Hapus pesona", Vector2(12, y + 118.0), Vector2(124, 28), remove_all)
	button("Batal", Vector2(196, y + 118.0), Vector2(90, 28), close)
	enchant_button = button("Pesona", Vector2(294, y + 118.0), Vector2(106, 28), enchant, "primary")
	enchant_button.name = "EnchantButton"
	player.stats_changed.connect(refresh)
	player.inventory.changed.connect(refresh)


## "STR +1 sampai +3", "Langka: MaxHP +3% atau ASPD +1".
func _row_text(label: String) -> String:
	if label.begins_with("rare"):
		return "Langka: " + label.get_slice(": ", 1).replace(" or ", " atau ")
	return label.replace("..", " sampai +")


func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot in Player.EQUIP_SLOTS:
		var id: String = player.equipment.get(slot, "")
		if id != "" and Enchant.can_enchant(id):
			out.append({"id": id, "slot": slot})
	for id: String in player.inventory.items:
		if Enchant.can_enchant(id):
			out.append({"id": id, "slot": ""})
	return out


func refresh() -> void:
	if not visible or player == null:
		return
	picker.set_entries(entries())
	var e := picker.selected_entry
	var has := not e.is_empty()
	_gem_icon.set_icon(ItemDB.get_item(Enchant.gem()).icon)
	cost_label.text = "%s x1 + %s Keping\n(punya %d)" % [ItemDB.get_item(Enchant.gem()).name, UiKit.format_number(Enchant.cost()), player.inventory.count(Enchant.gem())]
	odds_label.text = "Peluang berhasil %d%%. Kalau gagal, permatanya hilang; barang dan bonus lama aman. Hapus pesona: %s Keping." % [Enchant.success_percent(), UiKit.format_number(Enchant.remove_cost())]
	_icon.set_icon(null)
	_icon.refine = 0
	for l in chip_labels:
		l.text = "kosong"
		l.add_theme_color_override("font_color", UiDB.color("muted"))
	if not has:
		name_label.text = "Pilih barang yang mau dipesona"
		slots_label.text = ""
		enchant_button.disabled = true
		remove_button.disabled = true
		return
	var d := ItemDB.get_item(e.id)
	_icon.set_icon(d.icon)
	_icon.rarity = d.rarity
	_icon.refine = ItemDB.refine_of(e.id)
	name_label.text = ItemDB.get_item(ItemDB.base_id(e.id)).name
	var used := Enchant.used(e.id)
	slots_label.text = "Slot pesona: %d dari %d terisi" % [used.size(), Enchant.slots()]
	for i in used.size():
		chip_labels[i].text = ItemDB.enchant_text(used[i])
		chip_labels[i].add_theme_color_override("font_color", UiDB.color("text"))
	enchant_button.disabled = Enchant.blocker(player, e.id, e.slot) != ""
	remove_button.disabled = Enchant.remove_blocker(player, e.id, e.slot) != ""


func select_id(id: String, slot := "") -> bool:
	for e in picker.entries:
		if e.id == id and e.slot == slot:
			picker.select(e)
			return true
	return false


## The Pesona button.
func enchant() -> Dictionary:
	var e := picker.selected_entry
	if e.is_empty():
		return {"ok": false, "result": "blocked", "why": "pilih barang dulu"}
	var out := Enchant.attempt(player, e.id, e.slot, rng)
	match out.result:
		"success":
			say(result_label, "Berhasil! %s" % ItemDB.enchant_text(out.token))
			picker.selected_entry = {"id": out.id, "slot": e.slot}
		"fail":
			say(result_label, "Gagal... permatanya hilang, barangmu aman.", false)
		_:
			say(result_label, str(out.why).capitalize(), false)
	refresh()
	return out


## The Hapus pesona button.
func remove_all() -> Dictionary:
	var e := picker.selected_entry
	if e.is_empty():
		return {"ok": false, "why": "pilih barang dulu"}
	var out := Enchant.remove_all(player, e.id, e.slot)
	if out.ok:
		say(result_label, "Semua pesona dihapus.")
		picker.selected_entry = {"id": out.id, "slot": e.slot}
	else:
		say(result_label, str(out.why).capitalize(), false)
	refresh()
	return out
