class_name NpcDialog
extends PanelContainer
## Talk window of an NPC: greeting, quest offer and hand-in, and the shop (buy and sell).
## The map opens it when the player reaches the NPC. It closes on Esc, when the player
## walks more than CLOSE_DIST tiles away, or when the player dies. Built in code like the HUD.

const WIDTH := 380.0
const ICON_SIZE := 28.0
const CLOSE_DIST := 3
## Distance from the top of the screen, in pixels.
const TOP := 16.0
## Height of the scrolling item lists of the shop page.
const SHOP_HEIGHT := 300.0
const BG := Color(0.08, 0.09, 0.12, 0.94)
const BORDER := Color(0.5, 0.55, 0.65)

var npc: Npc
var _player: Player
var _page := "main"
var _box := VBoxContainer.new()


func _init() -> void:
	visible = false
	add_child(_box)


func setup(p: Player) -> void:
	_player = p
	custom_minimum_size = Vector2(WIDTH, 0)
	add_theme_stylebox_override("panel", _style())
	_player.inventory.changed.connect(_refresh)
	_player.stats_changed.connect(_refresh)


func open(n: Npc) -> void:
	npc = n
	_page = "main"
	visible = true
	_render()


func close() -> void:
	visible = false
	npc = null
	_clear()


func is_open() -> bool:
	return visible and is_instance_valid(npc)


func _process(_delta: float) -> void:
	if is_open() and (_player.dead or _distance() > CLOSE_DIST):
		close()
	if visible:
		_place()


## Top centre of the screen, between the HUD panels on the left and right.
func _place() -> void:
	position = Vector2(roundf((get_viewport_rect().size.x - size.x) / 2.0), TOP)


func _distance() -> int:
	return maxi(absi(npc.cell.x - _player.cell.x), absi(npc.cell.y - _player.cell.y))


func _refresh() -> void:
	if is_open():
		_render()


func _render() -> void:
	_clear()
	if not is_open():
		return
	_title("%s  -  %s" % [npc.display_name, npc.title])
	if _page == "shop":
		_render_shop()
	else:
		_render_main()
	reset_size()  # Shrink or grow to the new content.
	_place()


func _render_main() -> void:
	_text(npc.lines.greet)
	if npc.has_quest():
		var q: Dictionary = npc.quest
		var state := _player.quest_state(q.id)
		if state == "":
			_text(npc.lines.offer)
			_text(npc.lines.hint)
			_objective(q)
			_button("Terima quest: %s" % q.title, _accept)
		elif state == Player.QUEST_ACCEPTED:
			if _player.quest_ready(q):
				_text(npc.lines.ready)
				_button("Serahkan %s" % q.title, _turn_in)
			else:
				_text(npc.lines.progress)
				_text(npc.lines.hint)
			_objective(q)
		else:
			_text(npc.lines.done)
	if not npc.shop.is_empty():
		_button("Toko", _open_shop)
	_button("Tutup", close)


## What to do, how many, where to get it and the current count.
func _objective(q: Dictionary) -> void:
	_section("Tujuan: %s" % q.title)
	for line in _player.quest_progress_lines(q):
		_text("- Kumpulkan " + line)
	_text("- " + NpcDB.source_text(q))


func _render_shop() -> void:
	_text("Keping kamu: %d" % _player.keping)
	# The long lists scroll so the page stays on screen however many items the shop has.
	var outer := _box
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, SHOP_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_box)
	_section("Beli")
	for entry in npc.shop:
		_item_row(entry.item, "%d Keping" % entry.price, "Beli", _buy.bind(entry.item, entry.price))
	_section("Jual")
	var sellable := false
	for id in _player.inventory.items:
		var sell: int = ItemDB.get_item(id).sell
		if sell > 0:
			sellable = true
			_item_row(id, "x%d  |  +%d Keping" % [_player.inventory.count(id), sell], "Jual 1", _sell.bind(id))
	if not sellable:
		_text("Tidak ada barang yang bisa dijual.")
	_box = outer
	_button("Kembali", _back)


func _accept() -> void:
	_player.accept_quest(npc.quest)
	_render()


func _turn_in() -> void:
	_player.turn_in_quest(npc.quest)
	_render()


func _open_shop() -> void:
	_page = "shop"
	_render()


func _back() -> void:
	_page = "main"
	_render()


func _buy(item_id: String, price: int) -> void:
	_player.buy_item(item_id, price)
	_render()


func _sell(item_id: String) -> void:
	_player.sell_item(item_id)
	_render()


func _clear() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()


func _title(s: String) -> void:
	var l := _label(s)
	l.add_theme_font_size_override("font_size", 18)
	_box.add_child(l)


func _section(s: String) -> void:
	var l := _label(s)
	l.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	_box.add_child(l)


func _text(s: String) -> void:
	_box.add_child(_label(s))


func _label(s: String) -> Label:
	var l := Label.new()
	l.text = s
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(WIDTH - 32, 0)
	return l


func _button(s: String, on_press: Callable) -> void:
	_box.add_child(_make_button(s, on_press))


func _item_row(item_id: String, detail: String, button_text: String, on_press: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_child(_icon(item_id))
	var info := _label("%s\n%s" % [ItemDB.get_item(item_id).name, detail])
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	row.add_child(_make_button(button_text, on_press))
	_box.add_child(row)


func _make_button(s: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = s
	b.focus_mode = Control.FOCUS_NONE  # Keep number keys for the hotbar.
	b.pressed.connect(on_press)
	return b


## The item's icon from the art set, or a colored box for items without one.
func _icon(item_id: String) -> Control:
	var data := ItemDB.get_item(item_id)
	if data.icon != null:
		var tr := TextureRect.new()
		tr.texture = data.icon
		tr.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		return tr
	var box := ColorRect.new()
	box.color = data.color
	box.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	return box


func _style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = BG
	s.border_color = BORDER
	s.set_border_width_all(2)
	s.set_corner_radius_all(10)
	s.set_content_margin_all(14)
	return s
