class_name InventoryWindow
extends UiWindow
## Alt+E: the bag in three tabs (Pakai, Perlengkapan, Lain-lain), 10 columns of slots, weight and keping.
## Double-click or right-click uses a potion or wears a piece of gear; drag a usable item to the hotbar.

const TABS := [["item", "Pakai"], ["equip", "Perlengkapan"], ["etc", "Lain-lain"]]
const COLUMNS := 10
const STEP := 45.0

var hud: Hud
var tab := "item"
var tab_buttons := {}
var slots: Array[UiSlot] = []
var weight_bar: UiBar
var slot_label: Label
var keping_label: Label
var selected := ""
var _grid: Control
var _scroll: ScrollContainer
var _dirty := true
var _count_key := ""


func _init(h: Hud) -> void:
	super("Tas", Vector2(486, 330))
	hud = h


func mark_dirty() -> void:
	_dirty = true


func build() -> void:
	var x := 11.0
	for i in TABS.size():
		var b := Button.new()
		b.text = TABS[i][1]
		b.position = Vector2(x, 29)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", UiKit.fs(12))
		var tab_w := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(12)).x + 28.0
		b.size = Vector2(ceilf(tab_w), 24)
		x += b.size.x + 6.0
		b.pressed.connect(set_tab.bind(TABS[i][0]))
		b.name = "Tab" + TABS[i][0]
		add_child(b)
		tab_buttons[TABS[i][0]] = b
	_style_tabs()
	slot_label = UiKit.label(self, "", 11, "muted", Vector2(380, 34))
	slot_label.size = Vector2(96, 16)
	slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiKit.nine(self, "inset", Vector2(10, 54), Vector2(466, 232))
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(14, 59)
	_scroll.size = Vector2(458, 222)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bar := _scroll.get_v_scroll_bar()
	bar.add_theme_stylebox_override("scroll", UiKit.box("scroll_track"))
	bar.add_theme_stylebox_override("grabber", UiKit.box("scroll_thumb"))
	bar.add_theme_stylebox_override("grabber_highlight", UiKit.box("scroll_thumb"))
	bar.add_theme_stylebox_override("grabber_pressed", UiKit.box("scroll_thumb"))
	bar.custom_minimum_size = Vector2(8, 0)
	add_child(_scroll)
	_grid = Control.new()
	_grid.position = Vector2(2, 2)
	_scroll.add_child(_grid)
	UiKit.nine(self, "inset", Vector2(10, 293), Vector2(466, 28))
	var bag := TextureRect.new()
	bag.texture = UiDB.menu_icon("bag")
	bag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bag.position = Vector2(18, 299)
	bag.size = Vector2(16, 16)
	bag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bag)
	UiKit.label(self, "Berat 0", 11, "text", Vector2(40, 299)).name = "WeightText"
	weight_bar = UiBar.new("bar_fill_weight", Vector2(100, 11))
	weight_bar.position = Vector2(196, 301)
	add_child(weight_bar)
	keping_label = UiKit.label(self, "", 13, "gold_dk", Vector2(300, 298))
	keping_label.size = Vector2(168, 20)
	keping_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _style_tabs() -> void:
	for id: String in tab_buttons:
		var b: Button = tab_buttons[id]
		var frame := "tab_active" if id == tab else "tab_inactive"
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, UiKit.box(frame))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_color_override("font_color", UiDB.color("text") if id == tab else UiDB.color("muted"))
		b.add_theme_color_override("font_hover_color", UiDB.color("text"))
		b.add_theme_color_override("font_pressed_color", UiDB.color("text"))


func set_tab(id: String) -> void:
	tab = id
	selected = ""
	_style_tabs()
	_dirty = true
	hud.hide_tip()


## Item ids of the current tab, in the bag's order.
func tab_items() -> Array[String]:
	var out: Array[String] = []
	for id: String in hud.player.inventory.items:
		if ItemDB.tab(id) == tab:
			out.append(id)
	return out


func sync() -> void:
	if not visible or hud.player == null:
		return
	var p := hud.player
	weight_bar.set_values(p.weight(), p.max_weight(), "")
	(find_child("WeightText", false, false) as Label).text = "Berat %s / %s" % [UiKit.format_number(p.weight()), UiKit.format_number(p.max_weight())]
	slot_label.text = "%d / %d slot" % [p.inventory.items.size(), Inventory.MAX_SLOTS]
	keping_label.text = "%s Keping" % UiKit.format_number(p.keping)
	var key := JSON.stringify(p.inventory.items)
	if _dirty or key != _count_key:
		_count_key = key
		_dirty = false
		_rebuild()


func _rebuild() -> void:
	for s in slots:
		_grid.remove_child(s)
		s.queue_free()
	slots.clear()
	var ids := tab_items()
	var total := maxi(100, int(ceil(ids.size() / float(COLUMNS))) * COLUMNS)
	for i in total:
		var s := UiSlot.new()
		s.position = Vector2(1 + (i % COLUMNS) * STEP, (i / COLUMNS) * STEP)
		if i < ids.size():
			var id := ids[i]
			var d := ItemDB.get_item(id)
			s.ref = id
			s.set_icon(d.icon)
			s.qty = hud.player.inventory.count(id)
			s.show_qty = d.tab != "equip" or s.qty > 1
			s.rarity = d.rarity
			s.refine = ItemDB.refine_of(id)
			s.selected = id == selected
			s.pressed.connect(_pressed.bind(id))
			s.hovered.connect(func(x: UiSlot) -> void: hud.show_tip(item_tip(id), x))
			s.unhovered.connect(func(x: UiSlot) -> void: hud.hide_tip(x))
			s.drag_data = _drag
		_grid.add_child(s)
		slots.append(s)
	_grid.custom_minimum_size = Vector2(COLUMNS * STEP, ceil(total / float(COLUMNS)) * STEP)
	_grid.size = _grid.custom_minimum_size


## Use or wear: the double-click / right-click action. Returns whether anything happened.
func activate(id: String) -> bool:
	var p := hud.player
	if ItemDB.is_usable(id):
		if p.inventory.count(id) < 1:
			return false
		p.use_item(id)
		return true
	if ItemDB.is_equipment(id):
		return p.equip_item(id)
	return false


func _pressed(button: int, double: bool, id: String) -> void:
	if button == MOUSE_BUTTON_RIGHT or (button == MOUSE_BUTTON_LEFT and double):
		hud.hide_tip()
		activate(id)
		_dirty = true
	elif button == MOUSE_BUTTON_LEFT:
		selected = id
		_dirty = true


func _drag(slot: UiSlot) -> Variant:
	if slot.ref == "":
		return null
	hud.hide_tip()
	return {"kind": "item", "id": slot.ref}


## Tooltip data of an item: name, kind and rarity, numbers, description.
static func item_tip(id: String) -> Dictionary:
	var d := ItemDB.get_item(id)
	var kinds := {"item": "Pakai", "equip": "Perlengkapan", "etc": "Lain-lain"}
	var rarity: String = ["Biasa", "Bagus", "Langka", "Kartu"][clampi(int(d.rarity), 0, 3)]
	var rows: Array = []
	if d.atk > 0:
		rows.append(["ATK", str(d.atk)])
	if d.weapon_type != "":
		rows.append(["Jenis", d.weapon_type])
	if d.def > 0:
		rows.append(["DEF", str(d.def)])
	if d.mdef > 0:
		rows.append(["MDEF", str(d.mdef)])
	for k: String in d.bonus:
		match k:
			"maxhp_pct": rows.append(["MaxHP", "+%d%%" % int(d.bonus[k])])
			_: rows.append([k.to_upper(), "+%d" % int(d.bonus[k])])
	if d.get("heal_hp", 0) > 0:
		rows.append(["Pulihkan HP", str(d.heal_hp)])
	if d.get("heal_sp", 0) > 0:
		rows.append(["Pulihkan SP", str(d.heal_sp)])
	rows.append(["Berat", str(d.weight)])
	if d.sell > 0:
		rows.append(["Harga jual", "%d Keping" % d.sell])
	return {"icon": d.icon, "title": d.name, "sub": "%s / %s" % [kinds.get(d.tab, ""), rarity], "rows": rows, "body": d.desc}
