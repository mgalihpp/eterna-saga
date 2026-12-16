class_name NpcDialog
extends Control
## Talk window of an NPC (greeting, quest offer and hand-in, options) and the shop window beside it
## (Beli / Jual tabs, a cart, Total). The map opens it when the player reaches the NPC. It closes on Esc,
## when the player walks more than CLOSE_DIST tiles away, or when the player dies. Built in code like the HUD.
## Number keys 1-9 pick the options while it is open.

const WIDTH := 500.0
const CLOSE_DIST := 3
const ROW_H := 34.0
const SHOP_SIZE := Vector2(330, 347)
const PORTRAIT := Vector2(92, 118)
## Where the head and hat sit in the 200 x 294 art of an NPC (art units, the art starts at y = -14).
const HEAD_ART := Rect2(18, -10, 164, 212)

var npc: Npc
var _player: Player
var _win: UiWindow
var _box := VBoxContainer.new()
var _options: Array[Button] = []
## Shop: "buy" or "sell", and what is in the cart (item id -> amount).
var _shop_tab := "buy"
var _cart: Dictionary = {}
var _shop_win: UiWindow
var _tab_heads := {}
var _list_box := VBoxContainer.new()
var _cart_box := VBoxContainer.new()
var _total_label: Label
var _money_label: Label
var _checkout: Button
var _clear: Button
var _arrow: Texture2D
var _portrait: TextureRect
## Cut-in of a service NPC, bottom right of the screen while the dialog is open.
var _cut_in: TextureRect
## A line the service NPC added to what it said (the answer to "what bonuses can come out?").
var _info := ""


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func setup(p: Player) -> void:
	_player = p
	_win = UiWindow.new("", Vector2(WIDTH, 200))
	_win.pos_key = "Dialog"
	add_child(_win)
	_win.closed.connect(close)
	var frame := UiKit.nine(_win.content, "slot", Vector2.ZERO, PORTRAIT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait = TextureRect.new()
	_portrait.position = Vector2(4, 4)
	_portrait.size = PORTRAIT - Vector2(8, 8)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win.content.add_child(_portrait)
	_box.position = Vector2(PORTRAIT.x + 10.0, 0)
	_box.size = _win.content.size - Vector2(PORTRAIT.x + 10.0, 0)
	_box.add_theme_constant_override("separation", 6)
	_win.content.add_child(_box)
	_build_shop()
	_cut_in = TextureRect.new()
	_cut_in.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cut_in.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	_cut_in.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cut_in.visible = false
	add_child(_cut_in)
	move_child(_cut_in, 0)
	_player.inventory.changed.connect(_refresh)
	_player.stats_changed.connect(_refresh)
	var img := Image.create(8, 10, false, Image.FORMAT_RGBA8)
	for y in 10:
		for x in 8:
			if x <= (4 - absi(y - 5)):
				img.set_pixel(x, y, UiDB.color("header"))
	_arrow = ImageTexture.create_from_image(img)


func open(n: Npc) -> void:
	npc = n
	_info = ""
	_shop_tab = "buy"
	_cart.clear()
	visible = true
	if n.is_sheet():
		n.look_at_cell(_player.map, _player.cell)
	_shop_win.visible = false
	AudioManager.ui("ui_dialog")
	_render()
	_place()


func close() -> void:
	visible = false
	if is_instance_valid(npc) and npc.is_sheet():
		npc.face(0)
	_cut_in.visible = false
	npc = null
	_win.visible = false
	_shop_win.visible = false
	_clear_box()


func is_open() -> bool:
	return visible and is_instance_valid(npc)


func shop_open() -> bool:
	return is_open() and _shop_win.visible


func _process(_delta: float) -> void:
	if is_open() and (_player.dead or _distance() > CLOSE_DIST):
		close()


func _place() -> void:
	var vp := get_viewport_rect().size
	if npc != null and npc.is_sheet():
		var sz: Vector2 = Vector2(NpcSpec.npc(npc.id).cut_in_size[0], NpcSpec.npc(npc.id).cut_in_size[1])
		_cut_in.size = sz
		_cut_in.position = Vector2(vp.x - sz.x - 8.0, vp.y - sz.y + 4.0)
	if _win.has_saved_position():
		_win.position = GameSettings.panel_positions[_win.pos_key]
	else:
		var x := roundf((vp.x - WIDTH) / 2.0 - 18.0)
		if npc != null and npc.role != "":
			x = maxf(x, 508.0)  # The service windows open on the left; keep the talk clear of them.
		_win.global_position = Vector2(x, roundf(vp.y * 0.38))
	if _shop_win.has_saved_position():
		_shop_win.position = GameSettings.panel_positions[_shop_win.pos_key]
	else:
		_shop_win.global_position = Vector2(24, 181)


func _distance() -> int:
	return maxi(absi(npc.cell.x - _player.cell.x), absi(npc.cell.y - _player.cell.y))


func _refresh() -> void:
	if is_open():
		_render()
		if _shop_win.visible:
			_render_shop()


## Picks the option at this 1-based position, like clicking it. Returns whether there was one.
func pick(number: int) -> bool:
	if number < 1 or number > _options.size():
		return false
	_options[number - 1].pressed.emit()
	return true


func _render() -> void:
	_clear_box()
	if not is_open():
		return
	_win.set_title(npc.display_name)
	_set_portrait()
	# Only open it once: _render() also runs after every purchase, and re-opening would lift the dialog over the shop.
	if not _win.visible:
		_win.open()
	_text(npc.lines.greet)
	if npc.role != "":
		_render_service()
		_fit.call_deferred()
		return
	if npc.has_quest():
		var q: Dictionary = npc.quest
		var state := _player.quest_state(q.id)
		if state == "":
			_text(npc.lines.offer)
			_text(npc.lines.hint)
			_objective(q)
			_option("Terima quest: %s" % q.title, _accept)
		elif state == Player.QUEST_ACCEPTED:
			if _player.quest_ready(q):
				_text(npc.lines.ready)
				_option("Serahkan %s" % q.title, _turn_in)
			else:
				_text(npc.lines.progress)
				_text(npc.lines.hint)
			_objective(q)
		else:
			_text(npc.lines.done)
	if not npc.shop.is_empty():
		_option("Toko", _open_shop)
	_option("Tutup", close)
	_fit.call_deferred()


## The head of the NPC's own art, cut out of its sprite.
func _set_portrait() -> void:
	var art := NpcDB.portrait(npc.id)
	_cut_in.visible = art != null
	if art != null:
		_portrait.texture = art
		_cut_in.texture = load(NpcSpec.asset(NpcDB.get_npc(npc.id).sheet, "cut_in_2x"))
		return
	var path: String = NpcDB.SPRITE_PATH % npc.id
	if not ResourceLoader.exists(path):
		_portrait.texture = null
		return
	var tex: Texture2D = load(path)
	var k := tex.get_width() / Npc.ART_WIDTH
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(HEAD_ART.position.x * k, (HEAD_ART.position.y + 14.0) * k, HEAD_ART.size.x * k, HEAD_ART.size.y * k)
	_portrait.texture = at


## Grows or shrinks the window to its content once the labels have wrapped.
func _fit() -> void:
	if _win == null or not _win.visible:
		return
	UiKit.calm_text(_box)
	_box.reset_size()
	var h := maxf(_box.get_combined_minimum_size().y, PORTRAIT.y)
	_win.resize_window(Vector2(WIDTH, h + UiWindow.HEADER + 6.0 + UiWindow.PAD + 4.0))
	# Never over the hotbar at the bottom or the info panel at the top.
	var vp := get_viewport_rect().size
	_win.global_position.y = clampf(_win.global_position.y, 8.0, maxf(8.0, vp.y - 84.0 - _win.size.y))


## What to do, how many, where to get it and the current count.
func _objective(q: Dictionary) -> void:
	_section("Tujuan: %s" % q.title)
	for line in _player.quest_progress_lines(q):
		_text("- Kumpulkan " + line)
	_text("- " + NpcDB.source_text(q))


func _accept() -> void:
	_player.accept_quest(npc.quest)
	_render()


func _turn_in() -> void:
	_player.turn_in_quest(npc.quest)
	_render()


func _clear_box() -> void:
	_options.clear()
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()


func _section(s: String) -> void:
	var l := _label(s)
	l.add_theme_color_override("font_color", UiDB.color("gold_dk"))
	_box.add_child(l)


func _text(s: String) -> void:
	_box.add_child(_label(s))


func _label(s: String) -> Label:
	var l := Label.new()
	l.text = s
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(WIDTH - 2.0 * UiWindow.PAD - PORTRAIT.x - 18.0, 0)
	l.add_theme_color_override("font_color", UiDB.color("text"))
	l.add_theme_font_size_override("font_size", UiKit.fs(13))
	return l


## A dialog option: a flat row with an arrow; the first one is highlighted gold.
func _option(s: String, on_press: Callable) -> void:
	var b := Button.new()
	b.text = s
	b.icon = _arrow
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 28)
	b.add_theme_font_size_override("font_size", UiKit.fs(13))
	b.add_theme_constant_override("h_separation", 8)
	var hi := StyleBoxFlat.new()
	hi.bg_color = Color(UiDB.color("gold"), 0.6)
	hi.set_corner_radius_all(4)
	hi.set_content_margin_all(5)
	var flat := hi.duplicate() as StyleBoxFlat
	flat.bg_color = Color(0, 0, 0, 0)
	var first := _options.is_empty()
	b.add_theme_stylebox_override("normal", hi if first else flat)
	b.add_theme_stylebox_override("hover", hi)
	b.add_theme_stylebox_override("pressed", hi)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, UiDB.color("text"))
	b.pressed.connect(on_press)
	_box.add_child(b)
	_options.append(b)


# --- service NPCs -----------------------------------------------------------------------------

## What a service NPC offers, from the option lines of its spec: [label, Callable] in order. Money is Keping here.
func service_options() -> Array[Dictionary]:
	var spec_lines: Array = NpcSpec.npc(npc.id).options
	var out: Array[Dictionary] = []
	var close_row := {"text": str(spec_lines[spec_lines.size() - 1]), "act": close}
	match npc.role:
		"tester":
			for i in 5:
				out.append({"text": spec_lines[i], "act": _open_service.bind("lontar", i)})
			out.append({"text": spec_lines[5], "act": _heal})
			out.append({"text": "Dunia: senjata, spawn, teleport", "act": _open_service.bind("lontar", 5)})
		"service":
			out.append({"text": spec_lines[0], "act": _open_service.bind("storage", 0)})
			out.append({"text": spec_lines[1], "act": _open_service.bind("save", 0)})
			out.append({"text": spec_lines[2], "act": _open_service.bind("gate", 0)})
		"refine":
			out.append({"text": spec_lines[0], "act": _open_service.bind("forge", 0)})
			out.append({"text": spec_lines[1], "act": _open_service.bind("rules", 0)})
		"enchant":
			out.append({"text": spec_lines[0], "act": _open_service.bind("enchant", 0)})
			out.append({"text": spec_lines[1], "act": _open_service.bind("enchant", 0)})
			out.append({"text": spec_lines[2], "act": _show_bonuses})
	out.append(close_row)
	for row in out:
		row.text = str(row.text).replace("Zel", "Keping")
	return out


func _render_service() -> void:
	if _info != "":
		_text(_info)
	for row in service_options():
		_option(row.text, row.act)


func _open_service(kind: String, page: int) -> void:
	var services := (get_parent() as Hud).services()
	if kind == "lontar":
		(services.window("lontar") as LontarWindow).set_page(page)
	services.open(kind, npc)


func _heal() -> void:
	Lontar.full_restore(_player)
	(get_parent() as Hud).add_message("HP dan SP dipulihkan")


func _show_bonuses() -> void:
	var lines: Array[String] = []
	for row: Array in Enchant.table():
		lines.append("%s: %d%%" % [str(row[0]).replace("..", " sampai +").replace("rare: ", "Langka: ").replace(" or ", " atau "), int(row[1])])
	_info = "Bonus yang bisa keluar:\n" + "\n".join(lines)
	_render()


# --- shop -------------------------------------------------------------------------------------

func _open_shop() -> void:
	if not _shop_win.has_saved_position():
		_shop_win.global_position = Vector2(24, 181)
	_shop_win.open()
	_render_shop()


func _build_shop() -> void:
	_shop_win = UiWindow.new("Toko", SHOP_SIZE)
	add_child(_shop_win)
	_shop_win.closed.connect(func() -> void: _cart.clear())
	var x := 12.0
	for pair in [["Beli", "buy"], ["Jual", "sell"]]:
		var tab := PanelContainer.new()
		tab.position = Vector2(x, 31)
		tab.size = Vector2(70, 24)
		tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var l := Label.new()
		l.text = pair[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", UiKit.fs(12))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tab.add_child(l)
		var kind: String = pair[1]
		tab.gui_input.connect(func(ev: InputEvent) -> void:
			var mb := ev as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				set_shop_tab(kind))
		_shop_win.add_child(tab)
		_tab_heads[kind] = tab
		x += 74.0
	_money_label = UiKit.label(_shop_win, "", 11, "gold_dk", Vector2(150, 36))
	_money_label.size = Vector2(168, 16)
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiKit.nine(_shop_win, "inset", Vector2(10, 58), Vector2(310, 146))
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(14, 62)
	scroll.size = Vector2(302, 138)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bar := scroll.get_v_scroll_bar()
	bar.add_theme_stylebox_override("scroll", UiKit.box("scroll_track"))
	bar.add_theme_stylebox_override("grabber", UiKit.box("scroll_thumb"))
	bar.add_theme_stylebox_override("grabber_highlight", UiKit.box("scroll_thumb"))
	bar.add_theme_stylebox_override("grabber_pressed", UiKit.box("scroll_thumb"))
	_shop_win.add_child(scroll)
	_list_box.add_theme_constant_override("separation", 0)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list_box)
	UiKit.label(_shop_win, "Keranjang", 11, "muted", Vector2(14, 212))
	var cart_scroll := ScrollContainer.new()
	cart_scroll.position = Vector2(14, 230)
	cart_scroll.size = Vector2(302, 52)
	cart_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_shop_win.add_child(cart_scroll)
	_cart_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cart_scroll.add_child(_cart_box)
	var rule := ColorRect.new()
	rule.color = Color(UiDB.color("line"), 0.35)
	rule.position = Vector2(14, 286)
	rule.size = Vector2(302, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop_win.add_child(rule)
	UiKit.label(_shop_win, "Total", 13, "text", Vector2(14, 290))
	_total_label = UiKit.label(_shop_win, "", 13, "gold_dk", Vector2(150, 290))
	_total_label.size = Vector2(166, 18)
	_total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clear = UiKit.button(_shop_win, "Kosongkan", "normal", clear_cart)
	_clear.position = Vector2(12, 312)
	_clear.size = Vector2(110, 28)
	_checkout = UiKit.button(_shop_win, "Beli", "primary", checkout)
	_checkout.position = Vector2(206, 312)
	_checkout.size = Vector2(112, 28)


func set_shop_tab(kind: String) -> void:
	_shop_tab = kind
	_cart.clear()
	_render_shop()


## Puts one more of the item in the cart (buying up to a stack of 99, selling up to what the bag holds).
func cart_add(id: String) -> bool:
	if not is_open():
		return false
	var held := 99 if _shop_tab == "buy" else _player.inventory.count(id)
	if int(_cart.get(id, 0)) >= held or (_shop_tab == "sell" and ItemDB.get_item(id).sell <= 0):
		return false
	_cart[id] = int(_cart.get(id, 0)) + 1
	_render_shop()
	return true


func cart_remove(id: String) -> void:
	if _cart.has(id):
		_cart[id] -= 1
		if _cart[id] <= 0:
			_cart.erase(id)
		_render_shop()


func clear_cart() -> void:
	_cart.clear()
	_render_shop()


func cart_total() -> int:
	var total := 0
	for id: String in _cart:
		total += _unit_price(id) * int(_cart[id])
	return total


func _unit_price(id: String) -> int:
	if _shop_tab == "sell":
		return ItemDB.get_item(id).sell
	for entry: Dictionary in npc.shop:
		if entry.item == id:
			return int(entry.price)
	return 0


## Buys or sells everything in the cart, item by item, until the money or the bag says stop.
func checkout() -> void:
	if not is_open():
		return
	for id: String in _cart.keys():
		for i in int(_cart[id]):
			var ok: bool = _player.buy_item(id, _unit_price(id)) if _shop_tab == "buy" else _player.sell_item(id)
			if not ok:
				break
	_cart.clear()
	_render_shop()


func _render_shop() -> void:
	if not is_open():
		return
	_shop_win.set_title("Toko %s" % npc.display_name)
	for kind: String in _tab_heads:
		var tab: PanelContainer = _tab_heads[kind]
		tab.add_theme_stylebox_override("panel", UiKit.box("tab_active" if kind == _shop_tab else "tab_inactive"))
		(tab.get_child(0) as Label).add_theme_color_override("font_color", UiDB.color("text") if kind == _shop_tab else UiDB.color("muted"))
	_money_label.text = "%s Keping" % UiKit.format_number(_player.keping)
	for c in _list_box.get_children():
		_list_box.remove_child(c)
		c.queue_free()
	if _shop_tab == "buy":
		for entry: Dictionary in npc.shop:
			_row(entry.item, "%s Keping" % UiKit.format_number(int(entry.price)))
	else:
		var any := false
		for id: String in _player.inventory.items:
			var sell: int = ItemDB.get_item(id).sell
			if sell > 0:
				any = true
				_row(id, "x%d  +%s" % [_player.inventory.count(id), UiKit.format_number(sell)])
		if not any:
			var l := _label("Tidak ada barang yang bisa dijual.")
			l.custom_minimum_size = Vector2(280, 0)
			_list_box.add_child(l)
	for c in _cart_box.get_children():
		_cart_box.remove_child(c)
		c.queue_free()
	for id: String in _cart:
		var line := HBoxContainer.new()
		_cart_box.add_child(line)
		var name_l := UiKit.label(line, "%s × %d" % [ItemDB.get_item(id).name, _cart[id]], 11, "text")
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var price_l := UiKit.label(line, UiKit.format_number(_unit_price(id) * int(_cart[id])), 11, "text")
		price_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price_l.custom_minimum_size = Vector2(70, 0)
	_total_label.text = "%s Keping" % UiKit.format_number(cart_total())
	_checkout.text = "Beli" if _shop_tab == "buy" else "Jual"
	_checkout.disabled = _cart.is_empty() or (_shop_tab == "buy" and cart_total() > _player.keping)
	_clear.disabled = _cart.is_empty()


## One list row: icon, name, price on the right. Click adds one to the cart, right-click takes one out.
func _row(id: String, price_text: String) -> void:
	var d := ItemDB.get_item(id)
	var row := Control.new()
	row.custom_minimum_size = Vector2(290, ROW_H)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	var hl := ColorRect.new()
	hl.color = Color(UiDB.color("gold"), 0.6)
	hl.set_anchors_preset(Control.PRESET_FULL_RECT)
	hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hl.visible = _cart.has(id)
	row.add_child(hl)
	var pic := TextureRect.new()
	pic.texture = d.icon
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.position = Vector2(6, 5)
	pic.size = Vector2(24, 24)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pic)
	UiKit.label(row, d.name, 12, "text", Vector2(38, 8))
	var pr := UiKit.label(row, price_text, 12, "gold_dk", Vector2(150, 8))
	pr.size = Vector2(134, 18)
	pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var hud := get_parent() as Hud
	row.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				cart_add(id)
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				cart_remove(id))
	if hud != null:
		row.mouse_entered.connect(func() -> void: hud.show_tip(InventoryWindow.item_tip(id), row))
		row.mouse_exited.connect(func() -> void: hud.hide_tip(row))
	_list_box.add_child(row)
