class_name AutoWindow
extends UiWindow
## The Auto Serang window (auto_attack_spec.json "window" and "settings"): five tabs Target, Jangkauan, Skill,
## Aman and Loot, every option with its default, and the footer with the state, Atur ulang and Mulai / Stop
## Auto. Every control writes straight into AutoAttack.settings (saved at once).

const W := 360.0
const H := 420.0
const X0 := 16.0
const RIGHT := 344.0

var auto: AutoAttack
var hud: Hud
var tab := 0
var tabs: Array[Control] = []
var page: Control
var _footer: Control
var _mini_btn: TextureButton
var _mini := false
var _sig := ""
## Footer parts, built once and only re-labelled: a button that is rebuilt between press and release
## would lose the click (Stop Auto did, while auto drank potions in a fight).
var _dot: DotMark
var _status: Label
var _ctrl: Label
var _main_btn: Button
var _main_label: Label
var _studs: Array[TextureRect] = []


func _init(a: AutoAttack, h: Hud) -> void:
	super("Auto Serang", Vector2(W, H))
	auto = a
	hud = h
	name = "AutoWindow"
	for x in [4.0, W - 4.0]:
		var stud := TextureRect.new()
		stud.texture = UiDB.frame("stud")
		stud.position = Vector2(x - 4.0, H - 6.0 - 4.0)
		stud.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(stud)
		_studs.append(stud)
	_mini_btn = UiKit.tiny_button(self, "btn_mini", Vector2(W - 39, 5), toggle_mini)
	auto.changed.connect(_on_auto_changed)
	page = Control.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(page)
	_footer = Control.new()
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_footer)
	var spec: Dictionary = AutoAttack.spec().window.tabs
	var x: float = spec.x
	for i in spec.names.size():
		var t := AutoTab.new(str(spec.names[i]), float(spec.widths[i]), select_tab.bind(i))
		t.position = Vector2(x, spec.y)
		add_child(t)
		tabs.append(t)
		x += float(spec.widths[i]) + float(spec.gap)
	rebuild()


func toggle_mini() -> void:
	_mini = not _mini
	resize_window(Vector2(W, HEADER if _mini else H))
	page.visible = not _mini
	_footer.visible = not _mini
	for t in tabs:
		t.visible = not _mini
	for st in _studs:
		st.visible = not _mini
	_mini_btn.position = Vector2(W - 39, 5)
	queue_redraw()


func select_tab(i: int) -> void:
	tab = i
	AudioManager.ui("ui_click")
	rebuild()


func _on_auto_changed() -> void:
	if not visible:
		return
	_refresh_footer()
	# Rebuild the page only when a setting shown on it changed (the chip ticks every frame), and never
	# while a mouse button is down: that would free the control being clicked.
	if _page_sig() != _sig and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		rebuild()


## A rebuild held back while the mouse button was down happens right after it comes up.
func _process(_delta: float) -> void:
	if visible and _page_sig() != _sig and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		rebuild()


func _page_sig() -> String:
	return "%s|%s|%s|%s" % [auto.is_running(), auto.settings, auto.monsters, _bag_sig()]


func _bag_sig() -> String:
	return "%d,%d" % [hud.player.inventory.count(auto.shown_potion("hp")), hud.player.inventory.count(auto.shown_potion("sp"))]


func open() -> void:
	super()
	rebuild()


## Draws the whole content again from the settings.
func rebuild() -> void:
	_sig = _page_sig()
	for c in page.get_children():
		page.remove_child(c)
		c.queue_free()
	if _main_btn == null:
		_build_footer()
	_refresh_footer()
	for i in tabs.size():
		(tabs[i] as AutoTab).set_active(i == tab)
	# The line the tabs stand on.
	var base := ColorRect.new()
	base.color = AutoKit.color("line2")
	base.position = Vector2(8, 53.5)
	base.size = Vector2(W - 16, 1)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(base)
	for i in tabs.size():
		if i == tab:
			(tabs[i] as Control).move_to_front()
	match tab:
		0: _page_target()
		1: _page_range()
		2: _page_skill()
		3: _page_safe()
		4: _page_loot()
	if _mini:
		page.visible = false
		_footer.visible = false


# --- widgets ------------------------------------------------------------------------------

## Text with its baseline at y (design units).
func _t(parent: Control, s: String, size: float, weight: Variant, col: Variant, x: float, baseline: float, width := 0.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var asc := AutoKit.ascent(size, weight)
	var l := AutoKit.text(parent, s, size, weight, col, Vector2(x, baseline - asc), Vector2(width if width > 0.0 else 600.0, asc * 1.6), align)
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return l


func _section(s: String, baseline: float) -> Label:
	return _t(page, s, 12.5, "fredoka", "header", X0, baseline)


func _seg(options: Array, selected: int, rect: Rect2, on_pick: Callable, disabled := false) -> Control:
	var c := Control.new()
	c.position = rect.position
	c.size = rect.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(c)
	var m: Array = AutoAttack.spec().window.widgets.segmented.bg_margins
	AutoKit.nine(c, "widgets/seg_bg_disabled" if disabled else "widgets/seg_bg", m, Vector2(-1, -1), rect.size + Vector2(2, 4))
	var n := options.size()
	var ow := (rect.size.x - 4.0) / n
	for i in n:
		var ox := 2.0 + i * ow
		if i == selected:
			AutoKit.nine(c, "widgets/seg_selected_disabled" if disabled else "widgets/seg_selected", [6, 6, 6, 6], Vector2(ox, 2), Vector2(ow - 3.0 if i == 0 else (ow - 3.0 if i < n - 1 else ow - 1.0), rect.size.y - 4.0))
		elif i > 0 and i - 1 != selected:
			var d := ColorRect.new()
			d.color = Color(AutoKit.color("line2"), 0.6)
			d.position = Vector2(ox - 0.5, 6)
			d.size = Vector2(1, rect.size.y - 12.0)
			d.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.add_child(d)
		var sel := i == selected
		var col: Variant = "title" if sel else "text"
		if disabled:
			col = Color(AutoKit.color("title"), 0.85) if sel else Color(AutoKit.color("text"), 0.35)
		_t(c, str(options[i]), 11, 700 if sel else 600, col, ox, rect.size.y / 2.0 + 4.0, ow - (3.0 if sel else 0.0), HORIZONTAL_ALIGNMENT_CENTER)
		if not disabled:
			AutoKit.hit(c, Vector2(ox, 0), Vector2(ow, rect.size.y), on_pick.bind(i))
	return c


func _check(s: String, on: bool, pos: Vector2, cb: Callable, sub := "", disabled := false, width := 0.0, size := 11.5) -> Label:
	var name_tex := "widgets/checkbox_%s%s" % ["on" if on else "off", "_disabled" if disabled else ""]
	AutoKit.pic(page, name_tex, pos - Vector2(1, 1), Vector2(17, 17))
	var col: Variant = Color(AutoKit.color("text"), 0.35) if disabled else "text"
	var l := _t(page, s, size, 600, col, pos.x + 22.0, pos.y + 11.5)
	if sub != "":
		_t(page, sub, 10, 500, Color(AutoKit.color("muted"), 0.5) if disabled else "muted", pos.x + 22.0, pos.y + 25.5)
	if not disabled:
		var w := width if width > 0.0 else 22.0 + AutoKit.text_width(s, size, 600) + 4.0
		AutoKit.hit(page, pos - Vector2(2, 2), Vector2(w, 19), func() -> void: cb.call(not on))
	return l


func _value_box(s: String, rect: Rect2) -> void:
	AutoKit.nine(page, "widgets/value_box", [6, 6, 6, 6], rect.position - Vector2(1, 1), rect.size + Vector2(2, 2))
	_t(page, s, 11, "fredoka", "text", rect.position.x, rect.position.y + rect.size.y / 2.0 + 4.0, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)


func _small_button(s: String, rect: Rect2, cb: Callable) -> void:
	AutoKit.nine(page, "widgets/small_btn", [6, 6, 6, 8], rect.position - Vector2(1, 1), rect.size + Vector2(2, 4))
	_t(page, s, 10.5, 600, "text", rect.position.x, rect.position.y + rect.size.y / 2.0 + 4.0, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	AutoKit.hit(page, rect.position, rect.size, cb)


## A percent slider: track, gold fill up to the value, sun thumb. Drag or click sets 0..100 in steps of 5.
func _slider(rect: Rect2, pct: int, key: String) -> void:
	var s := PercentSlider.new(rect.size.x, pct, func(v: int) -> void: auto.set_value(key, v))
	s.position = rect.position
	page.add_child(s)


# --- pages --------------------------------------------------------------------------------

func _page_target() -> void:
	var st: Dictionary = auto.settings
	var spec: Dictionary = AutoAttack.spec().settings.Target
	_section(spec.target_mode.label, 74.5)
	_seg(spec.target_mode.options, AutoAttack.TARGET_MODES.find(str(st.target_mode)), Rect2(X0, 82, RIGHT - X0, 26),
		func(i: int) -> void: auto.set_value("target_mode", AutoAttack.TARGET_MODES[i]))
	_check(spec.retaliate_first.label, st.retaliate_first, Vector2(X0, 120), func(v: bool) -> void: auto.set_value("retaliate_first", v))
	_check(spec.assist_party.label, st.assist_party, Vector2(X0, 144), func(v: bool) -> void: auto.set_value("assist_party", v))
	_section(str(spec.monster_list.label).replace("{map_name}", map_name()), 187.5)
	_small_button(str(spec.monster_list.buttons[0]), Rect2(228, 172, 52, 20), auto.set_all_hunted.bind(true))
	_small_button(str(spec.monster_list.buttons[1]), Rect2(286, 172, 58, 20), auto.set_all_hunted.bind(false))
	var list := MonsterList.new(self)
	list.position = Vector2(X0, 198)
	page.add_child(list)


func _page_range() -> void:
	var st: Dictionary = auto.settings
	var spec: Dictionary = AutoAttack.spec().settings.Jangkauan
	_section(spec.range.label, 74.5)
	var r: Variant = auto.range_tiles()
	_t(page, auto.range_label(), 19, "fredoka", "header", X0, 101.5)
	var sub: String = spec.range.subtitles.tiles.replace("{n}", str(r)) if r is int else str(spec.range.subtitles[r])
	_t(page, sub, 10.5, 400, "muted", X0, 118.5)
	var stops := RangeSlider.new(int(st.range), func(i: int) -> void: auto.set_value("range", i))
	stops.position = Vector2(X0, 128)
	page.add_child(stops)
	_section(spec.center.label, 188)
	var whole: bool = not (r is int) and str(r) == "map"
	_seg(spec.center.options, AutoAttack.CENTERS.find(str(st.center)), Rect2(X0, 196, RIGHT - X0, 26),
		func(i: int) -> void: auto.set_value("center", AutoAttack.CENTERS[i]), whole)
	var y := 250.0
	if whole:
		_t(page, spec.center.disabled_note, 10.5, 400, "muted", X0, 236)
	_check(spec.hold_position.label, st.hold_position, Vector2(X0, y), func(v: bool) -> void: auto.set_value("hold_position", v), spec.hold_position.sub)
	var prev := RangePreview.new(auto)
	prev.position = Vector2(X0, 290)
	page.add_child(prev)


func _page_skill() -> void:
	var st: Dictionary = auto.settings
	var spec: Dictionary = AutoAttack.spec().settings.Skill
	_section("Serangan", 74.5)
	_t(page, spec.basic_attack.label, 11.5, 600, "text", X0, 98)
	_t(page, spec.basic_attack.sub, 10, 500, "muted", X0, 112.5)
	AutoKit.pic(page, "widgets/toggle_on" if st.basic_attack else "widgets/toggle_off", Vector2(RIGHT - 35, 84), Vector2(36, 20))
	AutoKit.hit(page, Vector2(RIGHT - 34, 85), Vector2(34, 18), func() -> void: auto.set_value("basic_attack", not st.basic_attack))
	_section(spec.skill_set.label, 146.5)
	var sets: Array = spec.skill_set.options
	_seg(sets.map(func(v: Variant) -> String: return str(int(v))), int(st.skill_set) - 1, Rect2(X0, 154, 140, 26),
		func(i: int) -> void: auto.set_value("skill_set", i + 1))
	_t(page, "Set %d dipakai urut kiri ke kanan" % int(st.skill_set), 10, 500, "muted", 166, 171.5)
	var slots := SetSlots.new(hud, int(st.skill_set) - 1)
	slots.position = Vector2(X0, 190)
	page.add_child(slots)
	_check(spec.min_sp.label, st.min_sp_on, Vector2(X0, 239), func(v: bool) -> void: auto.set_value("min_sp_on", v), "", false, 0.0, 11.0)
	_value_box("%d%%" % int(st.min_sp), Rect2(298, 237, 46, 20))
	_check(spec.rebuff.label, st.rebuff, Vector2(X0, 266), func(v: bool) -> void: auto.set_value("rebuff", v), spec.rebuff.sub, false, 0.0, 11.0)
	_check(spec.switch_target.label, st.switch_target, Vector2(X0, 306), func(v: bool) -> void: auto.set_value("switch_target", v), "Biar gak nyangkut di monster yang kehalang", false, 0.0, 11.0)


func _page_safe() -> void:
	var st: Dictionary = auto.settings
	var spec: Dictionary = AutoAttack.spec().settings.Aman
	_section("Ramuan otomatis", 74.5)
	for i in 2:
		var kind := "hp" if i == 0 else "sp"
		var y := 84.0 + i * 44.0
		var slot := PotionSlot.new(auto, kind)
		slot.position = Vector2(X0, y)
		page.add_child(slot)
		_t(page, spec[kind + "_potion"].label, 11.5, 600, "text", 58, y + 14.0)
		_slider(Rect2(60, y + 23.0, 230, 7), int(st[kind + "_potion"]), kind + "_potion")
		_value_box("%d%%" % int(st[kind + "_potion"]), Rect2(298, y, 46, 20))
	_section("Kapan berhenti", 192.5)
	_t(page, spec.stop_hp.label, 11.5, 600, "text", X0, 215)
	_slider(Rect2(100, 207, 190, 7), int(st.stop_hp), "stop_hp")
	_value_box("%d%%" % int(st.stop_hp), Rect2(298, 201, 46, 20))
	var y := 230.0
	for k in ["skip_boss", "stop_on_mvp", "stop_on_weight", "stop_on_ammo"]:
		_check(spec[k].label, st[k], Vector2(X0, y), func(v: bool) -> void: auto.set_value(k, v), "", false, 0.0, 11.0)
		y += 22.0
	_section(spec.on_stop.label, 334)
	_seg(spec.on_stop.options, AutoAttack.ON_STOP.find(str(st.on_stop)), Rect2(X0, 342, RIGHT - X0, 26),
		func(i: int) -> void:
			if i == 1 and not auto.can_go_home():
				return
			auto.set_value("on_stop", AutoAttack.ON_STOP[i]))


func _page_loot() -> void:
	var st: Dictionary = auto.settings
	var spec: Dictionary = AutoAttack.spec().settings.Loot
	_section(spec.mode.label, 74.5)
	_seg(spec.mode.options, AutoAttack.LOOT_MODES.find(str(st.loot_mode)), Rect2(X0, 82, RIGHT - X0, 26),
		func(i: int) -> void: auto.set_value("loot_mode", AutoAttack.LOOT_MODES[i]))
	_section(spec.pick_rarity.label, 134.5)
	var off: bool = st.loot_mode != AutoAttack.LOOT_MODES[1]
	var y := 144.0
	var picks: Dictionary = st.pick
	for r: String in AutoAttack.RARITIES:
		var l := _check(r, bool(picks.get(r, false)), Vector2(X0, y), func(v: bool) -> void:
			var p: Dictionary = (auto.settings.pick as Dictionary).duplicate()
			p[r] = v
			auto.set_value("pick", p), "", off)
		var dot := DotMark.new(AutoKit.color(str(spec.pick_rarity.dot_colors[r])), off)
		dot.position = Vector2(X0 + 22.0 + AutoKit.text_width(r, 11.5, 600) + 18.4, y + 7.5)
		page.add_child(dot)
		y += 22.0
	_check(spec.pick_consumables.label, st.pick_consumables, Vector2(X0, y), func(v: bool) -> void: auto.set_value("pick_consumables", v), "", off)
	_t(page, "Pilihan di atas aktif kalau lo pilih Pilihan.", 10, 400, "muted", X0, 266.5)
	_check(spec.stop_loot_weight.label, st.stop_loot_weight, Vector2(X0, 282), func(v: bool) -> void: auto.set_value("stop_loot_weight", v))
	_check(spec.rare_first.label, st.rare_first, Vector2(X0, 306), func(v: bool) -> void: auto.set_value("rare_first", v))


func _build_footer() -> void:
	var line := ColorRect.new()
	line.color = Color(AutoKit.color("line2"), 0.55)
	line.position = Vector2(8, H - 50)
	line.size = Vector2(W - 16, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.add_child(line)
	_dot = DotMark.new(Color.html("#b8ac98"), false)
	_dot.position = Vector2(21, 392)
	_footer.add_child(_dot)
	_status = _t(_footer, "", 11, 600, "muted", 30, 396)
	_ctrl = _t(_footer, "Ctrl+A", 9.5, "fredoka", "muted", 30, 396)
	_button("Atur ulang", "normal", Rect2(146, 380, 84, 28), auto.reset)
	_main_btn = _button("Mulai Auto", "primary", Rect2(238, 380, 110, 28), auto.toggle)
	_main_label = _main_btn.get_child(_main_btn.get_child_count() - 1) as Label


## State dot, state text and the Mulai / Stop Auto label, in place.
func _refresh_footer() -> void:
	if _main_btn == null:
		return
	var running := auto.is_running()
	var texts: Array = AutoAttack.spec().window.footer.status_text
	var st := str(texts[0] if running else texts[1])
	if _status.text != st:
		_status.text = st
		_ctrl.position.x = 30 + AutoKit.text_width(st, 11, 600) + 6.0
		_dot.col = Color.html("#5cc84a") if running else Color.html("#b8ac98")
		_dot.queue_redraw()
	_main_label.text = "Stop Auto" if running else "Mulai Auto"


func _button(s: String, kind: String, rect: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	b.name = s.replace(" ", "")
	UiKit.style_button(b, kind)
	b.position = rect.position
	b.size = rect.size
	# On the press, like the AUTO button: a lost release must not eat a Stop Auto.
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	b.pressed.connect(cb)
	_footer.add_child(b)
	var l := _t(b, s, 12, 700, "title" if kind == "primary" else "text", 0, rect.size.y / 2.0 + 4.5, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	b.button_down.connect(func() -> void: l.position.y += 1.0)
	b.button_up.connect(func() -> void: l.position.y -= 1.0)
	return b


func map_name() -> String:
	return TitleScreen.map_name(hud.map.scene_file_path)


## Nothing in the window walks the player: the window is UI.
func place_default(vp: Vector2, hotbar_top: float) -> void:
	if not has_saved_position():
		position = Vector2(vp.x - 8.0 - W, hotbar_top - 8.0 - H)


# --- parts ---------------------------------------------------------------------------------

## One tab: tab_active (bold dark ink, gold underline) or tab_inactive (muted), warm glow under the mouse.
class AutoTab extends Control:
	var title := ""
	var active := false
	var _hover := false
	var _frame: NinePatchRect
	var _label: Label
	var _under: TextureRect
	var _w := 0.0

	func _init(t: String, w: float, cb: Callable) -> void:
		title = t
		_w = w
		size = Vector2(w, 22)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_frame = UiKit.nine(self, "tab_inactive", Vector2.ZERO, size)
		_under = AutoKit.pic(self, "widgets/tab_underline", Vector2.ZERO, Vector2(12, 3))
		gui_input.connect(func(ev: InputEvent) -> void:
			var mb := ev as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				cb.call()
				accept_event())
		mouse_entered.connect(func() -> void:
			_hover = true
			_style())
		mouse_exited.connect(func() -> void:
			_hover = false
			_style())

	func set_active(on: bool) -> void:
		active = on
		_style()

	func _style() -> void:
		if _label != null:
			remove_child(_label)
			_label.queue_free()
		# tab_inactive.png carries its 3 px drop in transparent top rows, so both frames start at 0.
		_frame.texture = UiDB.frame("tab_active" if active else "tab_inactive")
		_frame.modulate = UiKit.HOVER_GLOW if _hover and not active else Color.WHITE
		_frame.position = Vector2.ZERO
		_frame.size = Vector2(_w, 23.0)
		var sz := 11.5 if active else 11.0
		var weight := 700 if active else 600
		var asc := AutoKit.ascent(sz, weight)
		var base := 15.5 if active else 17.0
		_label = AutoKit.text(self, title, sz, weight, "text" if active or _hover else "muted", Vector2(0, base - asc), Vector2(_w, asc * 1.6), HORIZONTAL_ALIGNMENT_CENTER)
		_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_under.visible = active
		var tw := AutoKit.text_width(title, sz, weight)
		_under.position = Vector2((_w - tw) / 2.0, 18.0)
		_under.size = Vector2(tw, 2.2)


## Round coloured dot with a dark ring (rarity dots, footer status).
class DotMark extends Control:
	var col: Color
	var dim := false

	func _init(c: Color, off: bool) -> void:
		col = c
		dim = off
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var a := 0.45 if dim else 1.0
		draw_circle(Vector2.ZERO, 4.6, Color(AutoKit.color("line"), a * 0.85))
		draw_circle(Vector2.ZERO, 3.6, Color(col, a))


## The monster list of the Target tab: one row per monster of the map, 5 rows high, scrolling past that.
class MonsterList extends Control:
	var win: AutoWindow

	func _init(w: AutoWindow) -> void:
		win = w
		size = Vector2(328, 152)
		mouse_filter = Control.MOUSE_FILTER_PASS
		clip_contents = false
		UiKit.nine(self, "inset", Vector2.ZERO, size)
		var ids := win.auto.map_monster_ids()
		ids.sort_custom(func(a: String, b: String) -> bool: return int(MonsterDB.get_monster(a).level) < int(MonsterDB.get_monster(b).level))
		var y := 2.5
		for i in ids.size():
			if i >= 5:
				break
			_row(ids[i], y, i < ids.size() - 1 and i < 4)
			y += 29.0

	func _row(id: String, y: float, line: bool) -> void:
		var d := MonsterDB.get_monster(id)
		var on := win.auto.hunted(id)
		var boss: bool = bool(d.get("boss", false)) or bool(d.get("mvp", false))
		var skipped: bool = not on and boss and bool(win.auto.settings.skip_boss)
		AutoKit.pic(self, "widgets/mob_row_ring", Vector2(9, y + 1.0), Vector2(27, 27))
		var face := RoundPic.new(_portrait(id), 11.0)
		face.position = Vector2(22.5, y + 14.5)
		add_child(face)
		var base := y + 18.5
		var nm := str(d.name)
		AutoKit.text(self, nm, 12, 700, "muted" if not on and boss else "text", Vector2(42, base - AutoKit.font(700).get_ascent(24) / 2.0)).vertical_alignment = VERTICAL_ALIGNMENT_TOP
		var x := 42.0 + AutoKit.text_width(nm, 12, 700) + 7.0
		var lv := "Lv %d" % int(d.level)
		AutoKit.text(self, lv, 10.5, 600, "muted", Vector2(x, base - AutoKit.font(600).get_ascent(21) / 2.0)).vertical_alignment = VERTICAL_ALIGNMENT_TOP
		x += AutoKit.text_width(lv, 10.5, 600) + 8.0
		var tag := ""
		if bool(d.get("mvp", false)):
			tag = "MVP"
		elif boss:
			tag = "Bos kecil"
		elif bool(d.get("aggressive", false)):
			tag = "Agresif"
		if tag != "":
			var tw := AutoKit.text_width(tag, 9.5, 700)
			AutoKit.pill(self, AutoKit.color(str(AutoAttack.spec().window.widgets.monster_row.tag[tag])), Vector2(x, y + 7.5), Vector2(tw + 12.0, 13), 6.5)
			AutoKit.text(self, tag, 9.5, 700, "title", Vector2(x, y + 7.5), Vector2(tw + 12.0, 13), HORIZONTAL_ALIGNMENT_CENTER)
		if skipped:
			AutoKit.text(self, str(AutoAttack.spec().window.widgets.monster_row.skipped_note), 10.5, 600, "muted", Vector2(0, y), Vector2(297, 29), HORIZONTAL_ALIGNMENT_RIGHT)
		AutoKit.pic(self, "widgets/checkbox_on" if on else "widgets/checkbox_off", Vector2(302, y + 6.0), Vector2(17, 17))
		AutoKit.hit(self, Vector2(0, y), Vector2(328, 29), func() -> void: win.auto.set_hunted(id, not on))
		if line:
			var l := ColorRect.new()
			l.color = Color(AutoKit.color("line2"), 0.45)
			l.position = Vector2(9, y + 29.0 - 0.5)
			l.size = Vector2(310, 1)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(l)

	static func _portrait(id: String) -> Texture2D:
		if str(MonsterDB.get_monster(id).get("sprite", "")) == "":
			return null
		var m := Monster.new()
		m.setup(MonsterDB.get_monster(id))
		var t := Minimap.monster_portrait(m)
		m.free()
		return t


## A picture cut to a circle of radius r around the control's origin (monster faces in the list).
class RoundPic extends Control:
	var tex: Texture2D
	var r := 11.0

	func _init(t: Texture2D, radius: float) -> void:
		tex = t
		r = radius
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if tex == null:
			return
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		var region := Rect2(Vector2.ZERO, tex.get_size())
		var atlas := tex
		if tex is AtlasTexture:
			region = (tex as AtlasTexture).region
			atlas = (tex as AtlasTexture).atlas
		var full := atlas.get_size()
		for i in 48:
			var a := TAU * i / 48.0
			var u := Vector2(cos(a), sin(a))
			pts.append(u * r)
			uvs.append((region.position + region.size * (u * 0.5 + Vector2(0.5, 0.5))) / full)
		draw_colored_polygon(pts, Color.WHITE, uvs, atlas)


## The six range stops of the Jangkauan tab: track, gold fill, ticks, labels and the sun thumb.
class RangeSlider extends Control:
	const LABELS := ["5", "10", "15", "20", "Layar", "Peta"]
	const X0 := 10.0
	const X1 := 318.0
	var value := 0
	var cb: Callable
	var _drag := false

	func _init(v: int, on_pick: Callable) -> void:
		value = v
		cb = on_pick
		size = Vector2(328, 36)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		AutoKit.nine(self, "widgets/slider_track", [4, 4, 4, 4], Vector2(X0 - 1, 5), Vector2(X1 - X0 + 2, 9))
		var fx := _x(value)
		AutoKit.nine(self, "widgets/slider_fill", [2, 2, 2, 2], Vector2(X0, 7), Vector2(maxf(fx - X0, 4.0), 5))
		for i in 6:
			var t := ColorRect.new()
			t.color = AutoKit.color("line2")
			t.position = Vector2(_x(i) - 0.6, 15)
			t.size = Vector2(1.2, 4)
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(t)
			var sel := i == value
			var w := 40.0
			var l := AutoKit.text(self, LABELS[i], 10, 700 if sel else 600, "header" if sel else "muted", Vector2(_x(i) - w / 2.0, 20.5), Vector2(w, 14), HORIZONTAL_ALIGNMENT_CENTER)
			l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		AutoKit.pic(self, "widgets/slider_thumb", Vector2(fx - 10.0, -0.5), Vector2(20, 20))

	func _x(i: int) -> float:
		return X0 + (X1 - X0) * i / 5.0

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
			_drag = mb.pressed
			if mb.pressed:
				_pick(mb.position.x)
			accept_event()
		elif event is InputEventMouseMotion and _drag:
			_pick((event as InputEventMouseMotion).position.x)
			accept_event()

	func _pick(x: float) -> void:
		var i := clampi(roundi((x - X0) / ((X1 - X0) / 5.0)), 0, 5)
		if i != value:
			value = i
			cb.call(i)


## A 0..100 percent slider (Aman tab).
class PercentSlider extends Control:
	var value := 0
	var cb: Callable
	var w := 0.0
	var _drag := false
	var _fill: NinePatchRect
	var _thumb: TextureRect

	func _init(width: float, v: int, on_set: Callable) -> void:
		w = width
		value = v
		cb = on_set
		size = Vector2(width, 7)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		AutoKit.nine(self, "widgets/slider_track", [4, 4, 4, 4], Vector2(-1, -1), Vector2(width + 2, 9))
		_fill = AutoKit.nine(self, "widgets/slider_fill", [2, 2, 2, 2], Vector2(1, 1), Vector2(4, 5))
		_thumb = AutoKit.pic(self, "widgets/slider_thumb", Vector2.ZERO, Vector2(20, 20))
		_show()

	func _has_point(p: Vector2) -> bool:
		return Rect2(-10, -8, w + 20, 23).has_point(p)

	func _show() -> void:
		var x := w * value / 100.0
		AutoKit.resize_nine(_fill, Vector2(maxf(x - 1.0, 4.0), 5))
		_thumb.position = Vector2(x - 10.0, -6.5)

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
			_drag = mb.pressed
			if mb.pressed:
				_pick(mb.position.x)
			else:
				cb.call(value)
			accept_event()
		elif event is InputEventMouseMotion and _drag:
			_pick((event as InputEventMouseMotion).position.x)
			accept_event()

	func _pick(x: float) -> void:
		var v := clampi(roundi(x / w * 20.0) * 5, 0, 100)
		if v != value:
			value = v
			_show()
			if not _drag:
				cb.call(v)


## The potion picked for an Aman slider: slot frame, icon and how many are in the bag. Drop a potion from
## the bag onto it to choose another.
class PotionSlot extends UiSlot:
	var auto: AutoAttack
	var kind := ""

	func _init(a: AutoAttack, k: String) -> void:
		super(34.0)
		auto = a
		kind = k
		var id := auto.shown_potion(kind)
		ref = id
		if id != "":
			set_icon(ItemDB.get_item(id).icon)
			qty = auto.player.inventory.count(id)
			show_qty = true
		can_drop_cb = func(_s: UiSlot, data: Variant) -> bool:
			return data is Dictionary and str(data.get("kind", "")) == "item" and ItemDB.get_item(str(data.get("id", ""))).has("heal_" + kind)
		drop_cb = func(_s: UiSlot, data: Variant) -> void:
			auto.set_value(kind + "_item", str(data.get("id", "")))


## The nine slots of the chosen hotbar set (Skill tab), numbered 1-9.
class SetSlots extends Control:
	func _init(hud: Hud, set_i: int) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(328, 33)
		var slots: Array = hud.hotbar_sets[set_i]
		for i in 9:
			var s := UiSlot.new(33.0)
			s.position = Vector2(i * 36.0, 0)
			s.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var slot: Dictionary = slots[i]
			if slot.has("skill"):
				s.set_icon(UiDB.skill_icon(str(slot.skill)))
			elif slot.has("item"):
				s.set_icon(ItemDB.get_item(str(slot.item)).icon)
			s.key_text = str(i + 1)
			add_child(s)


## The small map strip of the Jangkauan tab: grass, the road, the monsters as red dots, the player's arrow,
## and the range: a dashed gold ellipse, or a dashed gold frame for the whole map.
class RangePreview extends Control:
	const SIZE := Vector2(328, 70)
	var auto: AutoAttack

	func _init(a: AutoAttack) -> void:
		auto = a
		size = SIZE
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, SIZE)
		var frame := StyleBoxFlat.new()
		frame.bg_color = Color.html("#9ccd76")
		frame.border_color = AutoKit.color("line2")
		frame.set_border_width_all(1)
		frame.set_corner_radius_all(4)
		draw_style_box(frame, r)
		var inner := r.grow(-2.0)
		# Dirt road across the strip.
		var top := PackedVector2Array()
		var bot := PackedVector2Array()
		for i in 33:
			var x := inner.position.x + inner.size.x * i / 32.0
			var y := 39.0 + sin(i / 32.0 * TAU * 0.9 + 0.4) * 2.5 - i * 0.05
			top.append(Vector2(x, y - 3.5))
			bot.append(Vector2(x, y + 4.0))
		bot.reverse()
		draw_colored_polygon(top + bot, Color.html("#dcb77a"))
		var px := 4.0
		var c := Vector2(SIZE.x / 2.0 + 9.0, 33.0)
		var center := auto.range_center() if auto.is_running() else auto.player.cell
		for m in auto.alive_monsters():
			var d := Vector2(m.cell - center)
			var p := c + Vector2(d.x - d.y, (d.x + d.y) * 0.5) * px * 0.75
			if inner.grow(-4).has_point(p):
				draw_circle(p, 3.6, AutoKit.color("line"))
				draw_circle(p, 2.8, Color.html("#e0503a"))
		var pp := c + (Vector2(auto.player.cell - center).x - Vector2(auto.player.cell - center).y) * Vector2(px * 0.75, 0)
		var arrow := PackedVector2Array([pp + Vector2(0, -6), pp + Vector2(4.5, 5), pp + Vector2(0, 2.5), pp + Vector2(-4.5, 5)])
		draw_colored_polygon(arrow, Color.WHITE)
		draw_polyline(arrow + PackedVector2Array([arrow[0]]), Color.html("#1e1216"), 1.2, true)
		var gold := Color.html("#f2c14e")
		var t: Variant = auto.range_tiles()
		if t is int:
			var rx := 3.2 * float(t) + 4.0
			var ry := rx * 0.55
			draw_colored_polygon(_ellipse(c, rx, ry), Color(gold, 0.22))
			_dash_loop(_ellipse(c, rx, ry), Color.html("#d08a2a"), 1.4)
		elif str(t) == "screen":
			var rx := 80.0
			draw_colored_polygon(_ellipse(c, rx, 30.0), Color(gold, 0.22))
			_dash_loop(_ellipse(c, rx, 30.0), Color.html("#d08a2a"), 1.4)
		else:
			_dash_loop(_rect_pts(inner.grow(-3.0)), gold, 2.0)

	func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 64:
			var a := TAU * i / 64.0
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
		return pts

	func _rect_pts(r: Rect2) -> PackedVector2Array:
		return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])

	func _dash_loop(pts: PackedVector2Array, col: Color, width: float) -> void:
		var all := pts + PackedVector2Array([pts[0]])
		var dash := 5.0
		var gap := 3.5
		var on := true
		var left := dash
		for i in all.size() - 1:
			var a := all[i]
			var b := all[i + 1]
			var seg := a.distance_to(b)
			var dir := (b - a).normalized()
			var p := a
			while seg > 0.0:
				var step := minf(left, seg)
				var q := p + dir * step
				if on:
					draw_line(p, q, col, width, true)
				p = q
				seg -= step
				left -= step
				if left <= 0.0:
					on = not on
					left = dash if on else gap
