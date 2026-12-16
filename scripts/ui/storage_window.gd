class_name StorageWindow
extends ServiceWindow
## "Gudang Merpati": the 300 slot storage shared by every character (see Storage). Three tabs like the bag.
## The upper grid is the storage, the lower one is your bag. Click moves one of a stack, right click or double
## click moves the whole stack; dragging a bag item onto the storage moves it all too.

const SIZE := Vector2(486, 486)
const TABS := [["item", "Pakai"], ["equip", "Perlengkapan"], ["etc", "Lain-lain"]]
const COLUMNS := 10
const STEP := 45.0

var tab := "item"
var storage: Storage
var tab_buttons := {}
var store_slots: Array[UiSlot] = []
var bag_slots: Array[UiSlot] = []
var count_label: Label
var status_label: Label
var _store_grid := Control.new()
var _bag_grid := Control.new()


func _init(h: Hud) -> void:
	super(h, "Gudang Merpati", SIZE)
	pos_key = "Gudang"
	var x := 11.0
	for t: Array in TABS:
		var b := Button.new()
		b.text = t[1]
		b.position = Vector2(x, 29)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", UiKit.fs(12))
		b.size = Vector2(ceilf(b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(12)).x + 28.0), 24)
		x += b.size.x + 6.0
		b.pressed.connect(set_tab.bind(t[0]))
		b.name = "Tab" + t[0]
		add_child(b)
		tab_buttons[t[0]] = b
	count_label = UiKit.label(self, "", 11, "muted", Vector2(380, 34))
	count_label.size = Vector2(96, 16)
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_store_grid = _scroll_grid(Vector2(10, 54), Vector2(466, 188))
	UiKit.label(self, "Tasmu (klik buat nitip)", 11, "muted", Vector2(14, 248))
	_bag_grid = _scroll_grid(Vector2(10, 266), Vector2(466, 100))
	status_label = UiKit.label(self, "", 12, "text", Vector2(14, 376))
	status_label.size = Vector2(458, 18)
	text("Klik: satu barang. Klik kanan atau dua kali: semuanya. Seret dari tas juga bisa. Gudang dipakai bareng semua karakter. Buka: %d Keping." % Storage.open_fee(), Vector2(14, 396), 350, 11, "muted")
	button("Tutup", Vector2(378, 444), Vector2(98, 30), close)
	_style_tabs()
	player.inventory.changed.connect(refresh)
	closed.connect(func() -> void: storage = null)


func _scroll_grid(pos: Vector2, sz: Vector2) -> Control:
	UiKit.nine(self, "inset", pos, sz)
	var scroll := ScrollContainer.new()
	scroll.position = pos + Vector2(4, 4)
	scroll.size = sz - Vector2(8, 8)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bar := scroll.get_v_scroll_bar()
	bar.add_theme_stylebox_override("scroll", UiKit.box("scroll_track"))
	bar.add_theme_stylebox_override("grabber", UiKit.box("scroll_thumb"))
	bar.add_theme_stylebox_override("grabber_highlight", UiKit.box("scroll_thumb"))
	bar.add_theme_stylebox_override("grabber_pressed", UiKit.box("scroll_thumb"))
	add_child(scroll)
	var grid := Control.new()
	grid.position = Vector2(2, 2)
	scroll.add_child(grid)
	return grid


func _style_tabs() -> void:
	for id: String in tab_buttons:
		var b: Button = tab_buttons[id]
		var frame := "tab_active" if id == tab else "tab_inactive"
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, UiKit.box(frame))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_color_override("font_color", UiDB.color("text") if id == tab else UiDB.color("muted"))


func set_tab(id: String) -> void:
	tab = id
	_style_tabs()
	refresh()


## Opens the storage: pays the fee and loads the account's file. False (with the reason said) when the player cannot pay.
func open_storage(n: Npc) -> bool:
	var fee := Storage.open_fee()
	if player.keping < fee:
		hud.add_message("Keping kurang buat buka gudang (butuh %d)" % fee)
		return false
	player.keping -= fee
	player.stats_changed.emit()
	storage = Storage.load_account()
	open_for(n)
	return true


func ids_in_bag() -> Array[String]:
	var out: Array[String] = []
	for id: String in player.inventory.items:
		if ItemDB.tab(id) == tab:
			out.append(id)
	return out


func refresh() -> void:
	if not visible or storage == null:
		return
	count_label.text = "%d / %d slot" % [storage.used_slots(), Storage.SLOTS]
	_fill(_store_grid, store_slots, storage.ids_in_tab(tab), true)
	_fill(_bag_grid, bag_slots, ids_in_bag(), false)


func _fill(grid: Control, list: Array[UiSlot], ids: Array[String], in_storage: bool) -> void:
	for s in list:
		grid.remove_child(s)
		s.queue_free()
	list.clear()
	var total := maxi(COLUMNS * 2, ceili(ids.size() / float(COLUMNS)) * COLUMNS)
	for i in total:
		var s := UiSlot.new()
		s.position = Vector2(1 + (i % COLUMNS) * STEP, (i / COLUMNS) * STEP)
		if in_storage:
			s.drop_cb = func(_slot: UiSlot, data: Variant) -> void:
				if data is Dictionary and data.get("kind", "") == "item":
					deposit(str(data.id), player.inventory.count(str(data.id)))
			s.can_drop_cb = func(_slot: UiSlot, data: Variant) -> bool: return data is Dictionary and data.get("kind", "") == "item"
		if i < ids.size():
			var id := ids[i]
			var d := ItemDB.get_item(id)
			s.ref = id
			s.set_icon(d.icon)
			s.rarity = d.rarity
			s.refine = ItemDB.refine_of(id)
			s.qty = storage.count(id) if in_storage else player.inventory.count(id)
			s.show_qty = d.tab != "equip" or s.qty > 1
			s.pressed.connect(func(button: int, double: bool) -> void:
				var all := button == MOUSE_BUTTON_RIGHT or double
				var n := s.qty if all else 1
				if in_storage:
					withdraw(id, n)
				else:
					deposit(id, n))
			s.hovered.connect(func(x: UiSlot) -> void: hud.show_tip(InventoryWindow.item_tip(id), x))
			s.unhovered.connect(func(x: UiSlot) -> void: hud.hide_tip(x))
			if not in_storage:
				s.drag_data = func(slot: UiSlot) -> Variant:
					hud.hide_tip()
					return {"kind": "item", "id": slot.ref}
		grid.add_child(s)
		list.append(s)
	grid.custom_minimum_size = Vector2(COLUMNS * STEP, ceili(total / float(COLUMNS)) * STEP)
	grid.size = grid.custom_minimum_size


func deposit(id: String, amount: int) -> bool:
	if storage == null:
		return false
	var why := storage.deposit_blocker(player, id, amount)
	if why != "":
		say(status_label, why.capitalize(), false)
		return false
	storage.deposit(player, id, amount)
	say(status_label, "Dititip: %s x%d" % [ItemDB.get_item(id).name, amount])
	refresh()
	return true


func withdraw(id: String, amount: int) -> bool:
	if storage == null:
		return false
	var why := storage.withdraw_blocker(player, id, amount)
	if why != "":
		say(status_label, why.capitalize(), false)
		return false
	storage.withdraw(player, id, amount)
	say(status_label, "Diambil: %s x%d" % [ItemDB.get_item(id).name, amount])
	refresh()
	return true
