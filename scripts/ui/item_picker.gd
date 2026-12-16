class_name ItemPicker
extends Control
## A scrolling grid of gear slots to pick one piece from (the bag first or what is worn first). The forge and the
## enchanter use it. An entry is {id, slot}: slot is "" for a piece in the bag, else the equipment slot it is worn in.

signal picked(entry: Dictionary)

const STEP := 45.0

var hud: Hud
var entries: Array[Dictionary] = []
var selected_entry: Dictionary = {}
var slots: Array[UiSlot] = []
var _cols := 8
var _scroll := ScrollContainer.new()
var _grid := Control.new()


func _init(h: Hud, columns: int, rows: int) -> void:
	hud = h
	_cols = columns
	custom_minimum_size = Vector2(columns * STEP + 6.0, rows * STEP)
	size = custom_minimum_size
	_scroll.size = size
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bar := _scroll.get_v_scroll_bar()
	bar.add_theme_stylebox_override("scroll", UiKit.box("scroll_track"))
	bar.add_theme_stylebox_override("grabber", UiKit.box("scroll_thumb"))
	bar.add_theme_stylebox_override("grabber_highlight", UiKit.box("scroll_thumb"))
	bar.add_theme_stylebox_override("grabber_pressed", UiKit.box("scroll_thumb"))
	add_child(_scroll)
	_grid.position = Vector2(3, 3)
	_scroll.add_child(_grid)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func same(a: Dictionary, b: Dictionary) -> bool:
	return not a.is_empty() and not b.is_empty() and a.id == b.id and a.slot == b.slot


## Shows these entries; the selection stays when its piece is still there, else it clears.
func set_entries(list: Array[Dictionary]) -> void:
	entries = list
	var keep := {}
	for e in entries:
		if same(e, selected_entry):
			keep = e
	selected_entry = keep
	_rebuild()


func select(entry: Dictionary) -> void:
	selected_entry = entry
	_rebuild()
	picked.emit(entry)


func select_index(i: int) -> bool:
	if i < 0 or i >= entries.size():
		return false
	select(entries[i])
	return true


func _rebuild() -> void:
	for s in slots:
		_grid.remove_child(s)
		s.queue_free()
	slots.clear()
	for i in entries.size():
		var e := entries[i]
		var d := ItemDB.get_item(e.id)
		var s := UiSlot.new()
		s.position = Vector2((i % _cols) * STEP, (i / _cols) * STEP)
		s.ref = e.id
		s.set_icon(d.icon)
		s.rarity = d.rarity
		s.refine = ItemDB.refine_of(e.id)
		s.equipped = e.slot != ""
		s.selected = same(e, selected_entry)
		s.qty = hud.player.inventory.count(e.id) if e.slot == "" else 1
		s.pressed.connect(func(button: int, _double: bool) -> void:
			if button == MOUSE_BUTTON_LEFT:
				select(e))
		s.hovered.connect(func(x: UiSlot) -> void: hud.show_tip(InventoryWindow.item_tip(e.id), x))
		s.unhovered.connect(func(x: UiSlot) -> void: hud.hide_tip(x))
		_grid.add_child(s)
		slots.append(s)
	var rows := ceili(entries.size() / float(_cols))
	_grid.custom_minimum_size = Vector2(_cols * STEP, maxi(rows, 1) * STEP)
	_grid.size = _grid.custom_minimum_size
