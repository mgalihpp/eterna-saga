extends RefCounted
## Text contrast of every button, tab, check box, drop-down and list row in every window, in every state a button
## draws (normal, hover, pressed, hover while pressed, disabled, focus). The colour under the text is worked out from
## the state's stylebox: a frame's centre pixels, a flat box over the cream panel, or the panel itself.
## `r` is run_tests.gd.

## WCAG AA for body text; disabled text only has to stay legible.
const MIN_RATIO := 4.5
const MIN_DISABLED := 3.0
const STATES := [
	["normal", "font_color"], ["hover", "font_hover_color"], ["pressed", "font_pressed_color"],
	["hover_pressed", "font_hover_pressed_color"], ["disabled", "font_disabled_color"], ["normal", "font_focus_color"],
]

var r: Object
var _avg_cache := {}


func run(runner: Object) -> void:
	r = runner
	await r._new_map(r.GRASSLAND)
	var hud: Hud = r.map.hud
	var p: Player = r.player
	p.keping = 5000
	p.inventory.add("jelloo_gel", 3)
	hud.toggle_skills()
	hud.skill_win.sync()
	for kind in ["lontar", "storage", "gate", "save", "forge", "rules", "enchant"]:
		hud.services().window(kind)
	await r.process_frame
	_sweep(hud, "every window")
	await _tabs(hud)
	await _shop(hud)
	_options(hud)
	await _real_hover(hud)
	for w in hud.get_tree().get_nodes_in_group("ui_windows"):
		(w as UiWindow).close()
	hud.npc_dialog().close()


func check(ok: bool, what: String) -> void:
	r.check(ok, what)


# --- colour maths ---------------------------------------------------------------------------------

static func luminance(c: Color) -> float:
	var ch := func(v: float) -> float: return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * ch.call(c.r) + 0.7152 * ch.call(c.g) + 0.0722 * ch.call(c.b)


static func ratio(a: Color, b: Color) -> float:
	var la := luminance(a)
	var lb := luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


static func over(top: Color, under: Color) -> Color:
	return Color(lerpf(under.r, top.r, top.a), lerpf(under.g, top.g, top.a), lerpf(under.b, top.b, top.a))


## The colour text sits on for a stylebox drawn over `under`.
func bg(sb: StyleBox, under: Color) -> Color:
	if sb is StyleBoxTexture:
		var t := sb as StyleBoxTexture
		var c := _avg(t.texture)
		var m := t.modulate_color
		c = Color(clampf(c.r * m.r, 0, 1), clampf(c.g * m.g, 0, 1), clampf(c.b * m.b, 0, 1), c.a * m.a)
		return over(c, under) if t.draw_center else under
	if sb is StyleBoxFlat:
		var f := sb as StyleBoxFlat
		return over(f.bg_color, under) if f.draw_center else under
	return under


## Average of a texture's middle half (where the label sits), read from the PNG so it works headless.
func _avg(tex: Texture2D) -> Color:
	if tex == null:
		return Color(0, 0, 0, 0)
	var key := tex.resource_path
	if _avg_cache.has(key):
		return _avg_cache[key]
	var img := Image.load_from_file(ProjectSettings.globalize_path(key)) if key.ends_with(".png") else tex.get_image()
	if img == null or img.is_empty():
		return Color(0, 0, 0, 0)
	img.decompress()
	var w := img.get_width()
	var h := img.get_height()
	var sum := Color(0, 0, 0, 0)
	var n := 0
	for y in range(h / 4, maxi(h / 4 + 1, 3 * h / 4)):
		for x in range(w / 4, maxi(w / 4 + 1, 3 * w / 4)):
			var px := img.get_pixel(x, y)
			sum += Color(px.r * px.a, px.g * px.a, px.b * px.a, px.a)
			n += 1
	var a := sum.a / n
	var out := Color(sum.r / sum.a, sum.g / sum.a, sum.b / sum.a, a) if sum.a > 0.0 else Color(0, 0, 0, 0)
	_avg_cache[key] = out
	return out


## Every text state of a button that is readable, as failure strings ("" list = all good).
func button_failures(b: Button, under := UiDB.color("panel")) -> Array[String]:
	var out: Array[String] = []
	if b.text == "":
		return out
	for st: Array in STATES:
		# Like Button: hover-while-pressed falls back to the pressed box when there is none of its own.
		var box_name: String = st[0] if st[0] != "hover_pressed" or b.has_theme_stylebox("hover_pressed") else "pressed"
		var back := bg(b.get_theme_stylebox(box_name), under)
		var fg := b.get_theme_color(st[1])
		var need := MIN_DISABLED if st[0] == "disabled" else MIN_RATIO
		var k := ratio(fg, back)
		if k < need:
			out.append("%s '%s' %s: %s on %s = %.2f" % [_where(b), b.text, st[1], fg.to_html(false), back.to_html(false), k])
	return out


func _where(c: Node) -> String:
	var n := c.get_parent()
	while n != null and not n is UiWindow:
		n = n.get_parent()
	return (n as UiWindow).title if n != null else c.get_parent().name


## Every Button, check box and drop-down under `root`, and every enabled one shows hover feedback.
func _sweep(root: Node, what: String, at_least := 20) -> void:
	var fails: Array[String] = []
	var no_hover: Array[String] = []
	var n := 0
	for c in root.find_children("*", "Button", true, false):
		var b := c as Button
		n += 1
		fails.append_array(button_failures(b))
		if b.text != "" and not b.disabled and not b is CheckBox and not b.get_meta("tab_active", false):
			var under := UiDB.color("panel")
			if bg(b.get_theme_stylebox("hover"), under).is_equal_approx(bg(b.get_theme_stylebox("normal"), under)):
				no_hover.append("%s '%s'" % [_where(b), b.text])
		if b is OptionButton:
			fails.append_array(_popup_failures(b as OptionButton))
	for c in root.find_children("*", "SpinBox", true, false):
		var le := (c as SpinBox).get_line_edit()
		var back := bg(le.get_theme_stylebox("normal"), UiDB.color("panel"))
		var k := ratio(le.get_theme_color("font_color"), back)
		if k < MIN_RATIO:
			fails.append("%s spin box: %.2f" % [_where(c), k])
		# The up/down arrows sit on the panel beside the field.
		var arrows := ratio((c as SpinBox).get_theme_color("up_icon_modulate"), UiDB.color("panel"))
		if arrows < MIN_DISABLED:
			fails.append("%s spin box arrows: %.2f" % [_where(c), arrows])
	check(n >= at_least and fails.is_empty(), "contrast: %s, %d buttons readable in every state %s" % [what, n, fails.slice(0, 6)])
	check(no_hover.is_empty(), "contrast: %s, every enabled button changes on hover %s" % [what, no_hover.slice(0, 6)])


func _popup_failures(o: OptionButton) -> Array[String]:
	var out: Array[String] = []
	var pm := o.get_popup()
	var panel := bg(pm.get_theme_stylebox("panel"), UiDB.color("panel"))
	for pair: Array in [["font_color", panel], ["font_hover_color", bg(pm.get_theme_stylebox("hover"), panel)]]:
		var k := ratio(pm.get_theme_color(pair[0]), pair[1])
		if k < MIN_RATIO:
			out.append("%s drop-down list %s: %.2f" % [_where(o), pair[0], k])
	return out


## A tab row: the active tab reads, stands apart from the others, and an inactive one lights up on hover.
func _tab_row(tabs: Array, active: Button, what: String) -> void:
	var under := UiDB.color("panel")
	var fails: Array[String] = []
	for b: Button in tabs:
		fails.append_array(button_failures(b))
	var on := bg(active.get_theme_stylebox("normal"), under)
	var apart := true
	var lights := true
	for b: Button in tabs:
		if b == active or b.disabled:
			continue
		var off := bg(b.get_theme_stylebox("normal"), under)
		apart = apart and absf(luminance(on) - luminance(off)) > 0.05
		lights = lights and luminance(bg(b.get_theme_stylebox("hover"), under)) > luminance(off) + 0.03
	check(fails.is_empty(), "contrast: %s tabs readable in every state %s" % [what, fails.slice(0, 4)])
	check(apart and active.get_meta("tab_active", false), "contrast: %s, the active tab '%s' stands out from the others" % [what, active.text])
	check(lights, "contrast: %s, an inactive tab lights up under the mouse" % what)


# --- the tabbed windows ---------------------------------------------------------------------------

func _tabs(hud: Hud) -> void:
	var inv := hud.inventory_win
	for id: String in inv.tab_buttons:
		inv.set_tab(id)
		_tab_row(inv.tab_buttons.values(), inv.tab_buttons[id], "Tas/%s" % id)
	inv.set_tab("item")
	var st: StorageWindow = hud.services().window("storage")
	for id: String in st.tab_buttons:
		st.set_tab(id)
		_tab_row(st.tab_buttons.values(), st.tab_buttons[id], "Gudang/%s" % id)
	var sk := hud.skill_win
	var row := sk.tab_buttons.values() + sk._tabs_box.get_children().filter(func(b: Node) -> bool: return b is Button and (b as Button).disabled)
	for id: String in sk.tab_buttons:
		sk.show_job(id)
		_tab_row(row, sk.tab_buttons[id], "Skill/%s" % id)
	var lo: LontarWindow = hud.services().window("lontar")
	for i in lo.tab_buttons.size():
		lo.set_page(i)
		_tab_row(lo.tab_buttons, lo.tab_buttons[i], "Lontar/%d" % i)
	var se: SettingsWindow = hud.options_win
	for i in se.page_buttons.size():
		se.show_page(i)
		_tab_row(se.page_buttons, se.page_buttons[i], "Pengaturan/%d" % i)
	se.show_page(0)
	await r.process_frame


func _shop(hud: Hud) -> void:
	var d := hud.npc_dialog()
	var npc: Npc = null
	for u in r.map.units.get_children():
		if u is Npc and (u as Npc).id == "liora":
			npc = u
	check(npc != null, "contrast: Liora is on the map for the shop")
	if npc == null:
		return
	r.player.teleport_to(npc.cell + Vector2i(1, 0))
	hud.open_npc(npc)
	await r.process_frame
	_sweep(d, "NPC dialog options", 2)
	d._open_shop()
	await r.process_frame
	for kind: String in ["buy", "sell"]:
		d.set_shop_tab(kind)
		await r.process_frame
		var tabs: Array = d._tab_heads.values()
		check(tabs.all(func(t: Variant) -> bool: return t is Button), "contrast: the shop tabs are real buttons (hover, click sound)")
		if tabs.all(func(t: Variant) -> bool: return t is Button):
			_tab_row(tabs, d._tab_heads[kind], "Toko/%s" % kind)
		_sweep(d, "shop (%s)" % kind, 6)
	d.set_shop_tab("buy")
	await r.process_frame
	var row := d._list_box.get_child(0) as Control
	var band := row.get_node_or_null("HoverBand") as ColorRect
	check(band != null and not band.visible, "contrast: a shop row has a hover band, hidden at rest")
	if band != null:
		row.mouse_entered.emit()  # Headless: the viewport sends no mouse_entered itself.
		var back := over(band.color, UiDB.color("inset"))
		var name_l: Label = row.find_children("*", "Label", false, false)[0]
		var k := ratio(name_l.get_theme_color("font_color"), back)
		check(band.visible and k >= MIN_RATIO, "contrast: under the mouse a shop row lights up and its name reads (%.2f)" % k)
		row.mouse_exited.emit()
		check(not band.visible, "contrast: the row's light goes off when the mouse leaves")
	d.close()


## Lontar's drop-downs and check boxes, which the default theme draws white on cream.
func _options(hud: Hud) -> void:
	var lo: LontarWindow = hud.services().window("lontar")
	lo.set_page(5)
	var fails: Array[String] = []
	for c: CheckBox in lo.gear_checks.values():
		fails.append_array(button_failures(c))
		c.set_pressed_no_signal(true)
		fails.append_array(button_failures(c))
		c.set_pressed_no_signal(false)
	for o: OptionButton in [lo.weapon_pick, lo.monster_pick]:
		fails.append_array(button_failures(o))
		fails.append_array(_popup_failures(o))
	check(fails.is_empty(), "contrast: Lontar check boxes and drop-downs readable %s" % [fails.slice(0, 4)])


## The mouse entering an inactive tab: the button draws its hover state and that text still reads.
func _real_hover(hud: Hud) -> void:
	for w in hud.get_tree().get_nodes_in_group("ui_windows"):
		(w as UiWindow).close()
	var st: StorageWindow = hud.services().window("storage")
	st.open()
	st.set_tab("item")
	await r.process_frame
	var b: Button = null
	for id: String in st.tab_buttons:
		if id != "item":
			b = st.tab_buttons[id]
	# Headless has no mouse inside the window, so the viewport never sends MOUSE_ENTER itself: send it.
	b.notification(Control.NOTIFICATION_MOUSE_ENTER)
	await r.process_frame
	var k := ratio(b.get_theme_color("font_hover_color"), bg(b.get_theme_stylebox("hover"), UiDB.color("panel")))
	check(b.get_draw_mode() == BaseButton.DRAW_HOVER and k >= MIN_RATIO, "contrast: mouse over the storage tab '%s' draws hover with readable text (mode %d, %.2f)" % [b.text, b.get_draw_mode(), k])
	b.notification(Control.NOTIFICATION_MOUSE_EXIT)
	st.close()
