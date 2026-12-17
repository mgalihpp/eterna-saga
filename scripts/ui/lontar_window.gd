class_name LontarWindow
extends ServiceWindow
## "Lontar Uji": Kalaya's window, the home of every old cheat-panel function (see Lontar). Tabs Job, Level, Stat, Skill,
## Barang and Dunia (weapon and gear, spawns, teleport). Every button applies at once and the numbers on show refresh.
## Buttons are kept by key in `buttons` so a test can press them.

const SIZE := Vector2(460, 452)
## Page width inside the padding; rows of buttons split it into equal columns GAP apart.
const W := SIZE.x - UiWindow.PAD * 2.0
const PAGES := ["Job", "Level", "Stat", "Skill", "Barang", "Dunia"]
const PAGE_Y := 66.0
const GRID_COLS := 8

var pages: Array[Control] = []
var page := 0
var tab_buttons: Array[Button] = []
## key -> Button for every action ("job:arcanist", "level:+10", "stat:str:-1", "skill_points:+10" ...).
var buttons: Dictionary = {}
var labels: Dictionary = {}
var selected_job := ""
var selected_item := ""
var search: LineEdit
var amount: SpinBox
var status_label: Label
var item_slots: Array[UiSlot] = []
var weapon_pick: OptionButton
var monster_pick: OptionButton
var tp_x: SpinBox
var tp_y: SpinBox
var gear_checks := {}
var _item_grid := Control.new()
var _job_buttons := {}


func _init(h: Hud) -> void:
	super(h, "Lontar Uji", SIZE)
	pos_key = "Lontar Uji"
	for i in PAGES.size():
		var b := UiKit.tab(self, PAGES[i], set_page.bind(i))
		b.name = "Page" + PAGES[i]
		tab_buttons.append(b)
		var pg := Control.new()
		pg.position = Vector2(UiWindow.PAD, PAGE_Y)
		pg.size = Vector2(W, SIZE.y - PAGE_Y - 44.0)
		pg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pg)
		pages.append(pg)
	UiKit.layout_tabs(tab_buttons, Vector2(UiWindow.PAD, 31), W)
	_build_job()
	_build_level()
	_build_stat()
	_build_skill()
	_build_items()
	_build_world()
	status_label = UiKit.label(self, "", 12, "text", Vector2(UiWindow.PAD, SIZE.y - UiWindow.PAD - 23.0))
	status_label.size = Vector2(W - 110.0, 18)
	button("Tutup", Vector2(SIZE.x - UiWindow.PAD - 98.0, SIZE.y - UiWindow.PAD - UiKit.BTN_H), Vector2(98, UiKit.BTN_H), close)
	player.stats_changed.connect(refresh)
	player.inventory.changed.connect(refresh)
	set_page(0)


func set_page(i: int) -> void:
	page = clampi(i, 0, pages.size() - 1)
	for j in pages.size():
		pages[j].visible = j == page
		UiKit.set_tab_active(tab_buttons[j], j == page)
	refresh()


# --- builders -------------------------------------------------------------------------------

func _label(pg: int, key: String, s: String, pos: Vector2, size := 12, color := "text") -> Label:
	var l := UiKit.label(pages[pg], s, size, color, pos)
	labels[key] = l
	return l


func _btn(pg: int, key: String, s: String, pos: Vector2, sz: Vector2, act: Callable, kind := "normal") -> Button:
	var b := UiKit.button(pages[pg], s, kind, act)
	b.position = pos
	b.size = sz
	b.name = "Btn_" + key.replace(":", "_")
	buttons[key] = b
	return b


## "-10 - [value] + +10": a number with step buttons. `get_v` reads it, `set_v` writes the new value.
func _stepper(pg: int, key: String, title: String, y: float, get_v: Callable, set_v: Callable, note: String) -> void:
	_row_label(pg, key + ":title", title, y)
	var x := 88.0
	for step in [-10, -1]:
		_btn(pg, "%s:%+d" % [key, step], "%+d" % step if step != -1 else "-", Vector2(x, y), Vector2(40 if step == -10 else 32, UiKit.BTN_H), func() -> void: set_v.call(int(get_v.call()) + step))
		x += (40.0 if step == -10 else 32.0) + UiKit.GAP_XS
	var val := _row_label(pg, key + ":value", "", y, 13)
	val.position.x = x
	val.size = Vector2(56, 20)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	x += 56.0 + UiKit.GAP_XS
	for step in [1, 10]:
		_btn(pg, "%s:%+d" % [key, step], "+" if step == 1 else "+10", Vector2(x, y), Vector2(32 if step == 1 else 40, UiKit.BTN_H), func() -> void: set_v.call(int(get_v.call()) + step))
		x += (32.0 if step == 1 else 40.0) + UiKit.GAP_XS
	_row_label(pg, key + ":note", note, y, 11, "muted").position.x = x + UiKit.GAP


## A label centred on a BTN_H row that starts at y.
func _row_label(pg: int, key: String, s: String, y: float, size := 12, color := "text") -> Label:
	var l := _label(pg, key, s, Vector2(0, y), size, color)
	l.size.y = UiKit.BTN_H
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


## Equal-width buttons across the page from x 0 at y: [[key, text, action, kind?], ...].
func _btn_row(pg: int, y: float, specs: Array, cols := 0) -> void:
	var n := cols if cols > 0 else specs.size()
	var w := (W - UiKit.GAP * (n - 1)) / n
	for i in specs.size():
		var sp: Array = specs[i]
		_btn(pg, sp[0], sp[1], Vector2((i % n) * (w + UiKit.GAP), y + (i / n) * UiKit.ROW), Vector2(w, UiKit.BTN_H), sp[2], sp[3] if sp.size() > 3 else "normal")


func _build_job() -> void:
	_label(0, "job_now", "", Vector2(0, 0), 13)
	var y := 28.0
	var specs := []
	for job: String in SkillDB.job_ids():
		specs.append(["job:" + job, SkillDB.job_info(job).name, select_job.bind(job)])
	_btn_row(0, y, specs, 3)
	for job: String in SkillDB.job_ids():
		_job_buttons[job] = buttons["job:" + job]
	var rows := ceili(specs.size() / 3.0)
	var note := _label(0, "job_note", "", Vector2(0, y + rows * UiKit.ROW + 2.0), 11, "muted")
	ServiceWindow.wrap_label(note, W)
	note.text = "Syarat job dilewati. Skill lama disimpan; job level mulai dari 1."
	_btn(0, "job:apply", "Ganti job", Vector2(W - 170.0, y + rows * UiKit.ROW + 30.0), Vector2(170, UiKit.BTN_H), apply_job, "primary")


func _build_level() -> void:
	_stepper(1, "base", "Base Lv", 0, func() -> int: return player.level, func(v: int) -> void: Lontar.set_base_level(player, v), "maks %d" % Lontar.MAX_BASE_LEVEL)
	_stepper(1, "joblv", "Job Lv", UiKit.ROW, func() -> int: return player.job_level, func(v: int) -> void: Lontar.set_job_level(player, v), "maks %d" % Player.JOB_MAX_LEVEL)
	_label(1, "jump_title", "Lompat cepat", Vector2(0, 80), 12, "muted")
	var jumps := []
	for n in [1, 10, 50, 99]:
		jumps.append(["jump:%d" % n, "Lv %d" % n, func() -> void: Lontar.set_base_level(player, n)])
	jumps.append(["jump:jobmax", "Job max", func() -> void: Lontar.set_job_level(player, Player.JOB_MAX_LEVEL)])
	_btn_row(1, 100, jumps)
	_label(1, "exp_title", "EXP", Vector2(0, 142), 12, "muted")
	_label(1, "exp_text", "", Vector2(34, 142), 12, "text")
	var exps := []
	for pct in [0, 50, 99]:
		exps.append(["exp:%d" % pct, "EXP %d%%" % pct, func() -> void: Lontar.set_exp_percent(player, pct)])
	_btn_row(1, 164, exps)
	var level_note := _label(1, "level_note", "", Vector2(0, 206), 11, "muted")
	ServiceWindow.wrap_label(level_note, W)
	level_note.text = "Naik level dari sini ikut ngasih poin status dan poin skill, sama kayak naik level biasa."


func _build_stat() -> void:
	_label(2, "stat_points_title", "Poin status sisa", Vector2(0, 0), 13)
	var pts := _label(2, "stat_points", "", Vector2(W - 120, 0), 13)
	pts.size = Vector2(120, 20)
	pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var y := 28.0
	for s: String in Player.STAT_NAMES:
		_stepper(2, "stat:" + s, s.to_upper(), y, func() -> int: return player.base_stat(s), func(v: int) -> void: Lontar.set_stat(player, s, v), "maks %d" % Player.MAX_STAT)
		y += UiKit.ROW
	_btn_row(2, y + 6, [
		["stat_points:+100", "+100 poin", func() -> void: Lontar.add_stat_points(player, 100)],
		["stats:max", "Semua 99", func() -> void: Lontar.all_stats_max(player)],
		["stats:reset", "Reset stat", func() -> void: Lontar.reset_stats(player)],
	])


func _build_skill() -> void:
	_label(3, "skill_points_title", "Poin skill sisa", Vector2(0, 0), 13)
	var pts := _label(3, "skill_points", "", Vector2(W - 120, 0), 13)
	pts.size = Vector2(120, 20)
	pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var adds := []
	for n in [1, 10, 50]:
		adds.append(["skill_points:+%d" % n, "+%d poin" % n, func() -> void: Lontar.add_skill_points(player, n)])
	_btn_row(3, 26, adds)
	var y := 66.0
	for row: Array in [
		["skills:reset", "Reset skill", "Semua poin balik, skill bawaan tetap.", "Reset"],
		["skills:quest", "Buka skill quest", "Skill quest jadi bisa dipelajari.", "Buka"],
		["skills:max", "Semua skill job maks", "Isi semua skill job ini ke level tertinggi.", "Isi"],
		["heal", "Pulihkan HP dan SP", "Isi penuh HP dan SP sekarang juga.", "Pulihkan"],
		["cooldowns", "Hapus jeda skill", "Semua cooldown langsung siap.", "Hapus"],
	]:
		UiKit.nine(pages[3], "inset", Vector2(0, y), Vector2(W, 44))
		UiKit.label(pages[3], row[1], 12, "text", Vector2(UiKit.GAP, y + 4))
		UiKit.label(pages[3], row[2], 10, "muted", Vector2(UiKit.GAP, y + 23))
		var act: Callable = _skill_action(str(row[0]))
		_btn(3, str(row[0]), str(row[3]), Vector2(W - UiKit.GAP - 100, y + 8), Vector2(100, UiKit.BTN_H), act)
		y += 48.0


func _skill_action(key: String) -> Callable:
	match key:
		"skills:reset": return reset_skills
		"skills:quest": return unlock_quest
		"skills:max": return max_skills
		"heal": return heal
	return clear_cooldowns


func reset_skills() -> void:
	say(status_label, "%d poin balik" % Lontar.reset_skills(player))


func unlock_quest() -> void:
	Lontar.unlock_quest_skills(player)
	say(status_label, "Skill quest terbuka")


func max_skills() -> void:
	say(status_label, "%d skill maks" % Lontar.max_all_skills(player))


func heal() -> void:
	Lontar.full_restore(player)
	say(status_label, "HP dan SP penuh")


func clear_cooldowns() -> void:
	Lontar.clear_cooldowns(player)
	say(status_label, "Cooldown siap")


func _build_items() -> void:
	_label(4, "keping_title", "Keping", Vector2(0, 0), 13)
	var money := _label(4, "keping", "", Vector2(W - 200, 0), 13, "gold_dk")
	money.size = Vector2(200, 20)
	money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var gives := []
	for n in [10000, 100000, 1000000]:
		gives.append(["keping:+%d" % n, "+%s" % {10000: "10rb", 100000: "100rb", 1000000: "1jt"}[n], func() -> void: Lontar.give_keping(player, n)])
	gives.append(["keping:zero", "Jadi 0", func() -> void: Lontar.zero_keping(player)])
	_btn_row(4, 24, gives)
	search = LineEdit.new()
	search.placeholder_text = "Cari barang: ramuan"
	search.position = Vector2(0, 60)
	search.size = Vector2(W, UiKit.BTN_H)
	search.add_theme_font_size_override("font_size", UiKit.fs(12))
	UiKit.style_line_edit(search)
	search.text_changed.connect(func(_t: String) -> void: _fill_items())
	pages[4].add_child(search)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(0, 94)
	scroll.size = Vector2(W, 140)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pages[4].add_child(scroll)
	_item_grid.position = Vector2(2, 2)
	scroll.add_child(_item_grid)
	_label(4, "item_name", "", Vector2(0, 240), 12)
	_row_label(4, "amount_title", "Jumlah", 264, 12, "muted")
	amount = SpinBox.new()
	amount.min_value = 1
	amount.max_value = 999
	amount.value = 1
	amount.position = Vector2(60, 264)
	amount.size = Vector2(110, UiKit.BTN_H)
	UiKit.style_spin(amount)
	pages[4].add_child(amount)
	_btn(4, "item:give", "Ambil", Vector2(W - 110, 264), Vector2(110, UiKit.BTN_H), give_selected, "primary")
	_fill_items()


func _fill_items() -> void:
	for s in item_slots:
		_item_grid.remove_child(s)
		s.queue_free()
	item_slots.clear()
	var q := search.text.strip_edges().to_lower()
	var ids: Array[String] = []
	for id: String in ItemDB.all_ids():
		if q == "" or q in id or q in str(ItemDB.get_item(id).name).to_lower():
			ids.append(id)
	for i in ids.size():
		var id := ids[i]
		var s := UiSlot.new()
		s.position = Vector2((i % GRID_COLS) * 48.0, (i / GRID_COLS) * 48.0)
		s.ref = id
		s.set_icon(ItemDB.get_item(id).icon)
		s.rarity = ItemDB.get_item(id).rarity
		s.selected = id == selected_item
		s.pressed.connect(func(_b: int, _d: bool) -> void: select_item(id))
		s.hovered.connect(func(x: UiSlot) -> void: hud.show_tip(InventoryWindow.item_tip(id), x))
		s.unhovered.connect(func(x: UiSlot) -> void: hud.hide_tip(x))
		_item_grid.add_child(s)
		item_slots.append(s)
	_item_grid.custom_minimum_size = Vector2(GRID_COLS * 48.0, ceili(ids.size() / float(GRID_COLS)) * 48.0)
	_item_grid.size = _item_grid.custom_minimum_size


func _build_world() -> void:
	# Row names on the left (LBL wide, "Perlengkapan" fits), then two equal columns.
	const LBL := 108.0
	var col := (W - LBL - UiKit.GAP) / 2.0
	var right := LBL + col + UiKit.GAP
	_row_label(5, "weapon_title", "Senjata", 0, 12, "muted")
	weapon_pick = _options(5, Player.WEAPON_TYPES, Vector2(LBL, 0), col)
	_btn(5, "weapon:set", "Pasang", Vector2(right, 0), Vector2(col, UiKit.BTN_H), func() -> void: Lontar.set_weapon(player, weapon_pick.get_item_text(weapon_pick.selected)))
	_row_label(5, "gear_title", "Perlengkapan", UiKit.ROW, 12, "muted")
	var gear_w := (W - LBL) / Player.GEAR_TYPES.size()
	var x := LBL
	for g: String in Player.GEAR_TYPES:
		var c := UiKit.check_box(pages[5], g)
		c.position = Vector2(x, UiKit.ROW)
		c.size = Vector2(gear_w - UiKit.GAP_XS, UiKit.BTN_H)
		c.toggled.connect(func(on: bool) -> void: Lontar.set_gear(player, g, on))
		gear_checks[g] = c
		x += gear_w
	_row_label(5, "spawn_title", "Spawn", UiKit.ROW * 2, 12, "muted")
	monster_pick = _options(5, MonsterDB.ids(), Vector2(LBL, UiKit.ROW * 2), col)
	_btn(5, "spawn:monster", "Spawn monster", Vector2(right, UiKit.ROW * 2), Vector2(col, UiKit.BTN_H), func() -> void: Lontar.spawn_monster(hud.map, monster_pick.get_item_text(monster_pick.selected), player.cell))
	_btn(5, "spawn:ally", "Spawn kawan", Vector2(LBL, UiKit.ROW * 3), Vector2(col, UiKit.BTN_H), func() -> void: Lontar.spawn_ally(hud.map, player.job, player.weapon_type))
	_btn(5, "spawn:troubadour_instrument", "Troubadour musik", Vector2(right, UiKit.ROW * 3), Vector2(col, UiKit.BTN_H), func() -> void: Lontar.spawn_ally(hud.map, "troubadour", "instrument"))
	_btn(5, "spawn:troubadour_whip", "Troubadour cambuk", Vector2(right, UiKit.ROW * 4), Vector2(col, UiKit.BTN_H), func() -> void: Lontar.spawn_ally(hud.map, "troubadour", "whip"))
	var tp_y_at := UiKit.ROW * 5 + UiKit.GAP
	_row_label(5, "tp_title", "Teleport", tp_y_at, 12, "muted")
	var half := (col - UiKit.GAP * 2.0) / 2.0
	tp_x = _spin(5, 0, MovementMap.MAP_SIZE.x - 1, 15, Vector2(LBL, tp_y_at), half)
	tp_y = _spin(5, 0, MovementMap.MAP_SIZE.y - 1, 15, Vector2(LBL + half + UiKit.GAP * 2.0, tp_y_at), half)
	_btn(5, "teleport", "Teleport", Vector2(right, tp_y_at), Vector2(col, UiKit.BTN_H), teleport)


func _options(pg: int, items: Array, pos: Vector2, width: float) -> OptionButton:
	var o := UiKit.option_button(pages[pg])
	o.position = pos
	o.size = Vector2(width, UiKit.BTN_H)
	for i in items:
		o.add_item(str(i))
	return o


func _spin(pg: int, lo: int, hi: int, value: int, pos: Vector2, width := 82.0) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = value
	s.position = pos
	s.size = Vector2(width, UiKit.BTN_H)
	UiKit.style_spin(s)
	pages[pg].add_child(s)
	return s


# --- actions --------------------------------------------------------------------------------

func select_job(job: String) -> void:
	selected_job = job
	refresh()


func apply_job() -> bool:
	if selected_job == "":
		say(status_label, "Pilih job dulu", false)
		return false
	var ok := Lontar.set_job(player, selected_job)
	say(status_label, "Sekarang %s" % SkillDB.job_info(selected_job).name if ok else "Gagal ganti job", ok)
	return ok


func select_item(id: String) -> void:
	selected_item = id
	refresh()
	for s in item_slots:
		s.selected = s.ref == id
		s.queue_redraw()


func give_selected() -> bool:
	if selected_item == "":
		say(status_label, "Pilih barang dulu", false)
		return false
	var ok := Lontar.give_item(player, selected_item, int(amount.value))
	say(status_label, "%s x%d masuk tas" % [ItemDB.get_item(selected_item).name, int(amount.value)] if ok else "Tas penuh", ok)
	return ok


func teleport() -> bool:
	var ok := Lontar.teleport(player, Vector2i(int(tp_x.value), int(tp_y.value)))
	say(status_label, "Pindah" if ok else "Tidak bisa jalan di sana", ok)
	return ok


func refresh() -> void:
	if not visible or player == null:
		return
	(labels.job_now as Label).text = "Job sekarang: %s (Job Lv %d)" % [SkillDB.job_info(player.job).name, player.job_level]
	for job: String in _job_buttons:
		var b: Button = _job_buttons[job]
		var on := job == selected_job
		b.add_theme_stylebox_override("normal", UiKit.box("button_gold" if on else "button_normal"))
	(buttons["job:apply"] as Button).text = "Ganti ke %s" % SkillDB.job_info(selected_job).name if selected_job != "" else "Ganti job"
	(labels["base:value"] as Label).text = str(player.level)
	(labels["joblv:value"] as Label).text = str(player.job_level)
	(labels["exp_text"] as Label).text = "%d / %d" % [player.exp_points, player.exp_to_next()]
	(labels["stat_points"] as Label).text = str(player.stat_points)
	for s: String in Player.STAT_NAMES:
		(labels["stat:%s:value" % s] as Label).text = str(player.base_stat(s))
	(labels["skill_points"] as Label).text = str(player.skill_points)
	(labels["keping"] as Label).text = "%s Keping" % UiKit.format_number(player.keping)
	(labels["item_name"] as Label).text = ItemDB.get_item(selected_item).name if selected_item != "" else "Pilih barang"
	for g: String in gear_checks:
		(gear_checks[g] as CheckBox).set_pressed_no_signal(player.gear.get(g, false))
