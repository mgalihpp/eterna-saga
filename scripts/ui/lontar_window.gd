class_name LontarWindow
extends ServiceWindow
## "Lontar Uji": Kalaya's window, the home of every old cheat-panel function (see Lontar). Tabs Job, Level, Stat, Skill,
## Barang and Dunia (weapon and gear, spawns, teleport). Every button applies at once and the numbers on show refresh.
## Buttons are kept by key in `buttons` so a test can press them.

const SIZE := Vector2(416, 452)
const PAGES := ["Job", "Level", "Stat", "Skill", "Barang", "Dunia"]
const PAGE_Y := 62.0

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
	var x := 10.0
	for i in PAGES.size():
		var b := Button.new()
		b.text = PAGES[i]
		b.position = Vector2(x, 31)
		b.size = Vector2(62, 26)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", UiKit.fs(12))
		b.pressed.connect(set_page.bind(i))
		b.name = "Page" + PAGES[i]
		add_child(b)
		tab_buttons.append(b)
		x += 66.0
		var pg := Control.new()
		pg.position = Vector2(14, PAGE_Y)
		pg.size = Vector2(SIZE.x - 28.0, SIZE.y - PAGE_Y - 44.0)
		pg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pg)
		pages.append(pg)
	_build_job()
	_build_level()
	_build_stat()
	_build_skill()
	_build_items()
	_build_world()
	status_label = UiKit.label(self, "", 12, "text", Vector2(16, SIZE.y - 32.0))
	status_label.size = Vector2(250, 18)
	button("Tutup", Vector2(SIZE.x - 108.0, SIZE.y - 38.0), Vector2(94, 28), close)
	player.stats_changed.connect(refresh)
	player.inventory.changed.connect(refresh)
	set_page(0)


func set_page(i: int) -> void:
	page = clampi(i, 0, pages.size() - 1)
	for j in pages.size():
		pages[j].visible = j == page
		var b := tab_buttons[j]
		var frame := "tab_active" if j == page else "tab_inactive"
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, UiKit.box(frame))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_color_override("font_color", UiDB.color("text") if j == page else UiDB.color("muted"))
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
	_label(pg, key + ":title", title, Vector2(0, y + 5))
	var x := 80.0
	for step in [-10, -1]:
		_btn(pg, "%s:%+d" % [key, step], "%+d" % step if step != -1 else "-", Vector2(x, y), Vector2(34 if step == -10 else 26, 26), func() -> void: set_v.call(int(get_v.call()) + step))
		x += 36.0 if step == -10 else 28.0
	var val := _label(pg, key + ":value", "", Vector2(x, y + 4), 13, "text")
	val.size = Vector2(54, 20)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	x += 58.0
	for step in [1, 10]:
		_btn(pg, "%s:%+d" % [key, step], "+" if step == 1 else "+10", Vector2(x, y), Vector2(26 if step == 1 else 34, 26), func() -> void: set_v.call(int(get_v.call()) + step))
		x += 28.0 if step == 1 else 36.0
	_label(pg, key + ":note", note, Vector2(x + 8.0, y + 6), 11, "muted")


func _build_job() -> void:
	_label(0, "job_now", "", Vector2(0, 0), 13)
	var y := 28.0
	var i := 0
	for job: String in SkillDB.job_ids():
		var b := _btn(0, "job:" + job, SkillDB.job_info(job).name, Vector2((i % 3) * 118.0, y + (i / 3) * 32.0), Vector2(112, 28), select_job.bind(job))
		_job_buttons[job] = b
		i += 1
	var rows := ceili(i / 3.0)
	var note := _label(0, "job_note", "", Vector2(0, y + rows * 32.0 + 8.0), 11, "muted")
	ServiceWindow.wrap_label(note, SIZE.x - 32.0)
	note.text = "Syarat job dilewati. Skill lama disimpan; job level mulai dari 1."
	_btn(0, "job:apply", "Ganti job", Vector2(SIZE.x - 32.0 - 170.0, y + rows * 32.0 + 52.0), Vector2(170, 30), apply_job, "primary")


func _build_level() -> void:
	_stepper(1, "base", "Base Lv", 2, func() -> int: return player.level, func(v: int) -> void: Lontar.set_base_level(player, v), "maks %d" % Lontar.MAX_BASE_LEVEL)
	_stepper(1, "joblv", "Job Lv", 36, func() -> int: return player.job_level, func(v: int) -> void: Lontar.set_job_level(player, v), "maks %d" % Player.JOB_MAX_LEVEL)
	_label(1, "jump_title", "Lompat cepat", Vector2(0, 80), 12, "muted")
	var x := 0.0
	for n in [1, 10, 50, 99]:
		_btn(1, "jump:%d" % n, "Lv %d" % n, Vector2(x, 100), Vector2(58, 26), func() -> void: Lontar.set_base_level(player, n))
		x += 62.0
	_btn(1, "jump:jobmax", "Job max", Vector2(x, 100), Vector2(72, 26), func() -> void: Lontar.set_job_level(player, Player.JOB_MAX_LEVEL))
	_label(1, "exp_title", "EXP", Vector2(0, 142), 12, "muted")
	_label(1, "exp_text", "", Vector2(30, 142), 11, "text")
	x = 0.0
	for pct in [0, 50, 99]:
		_btn(1, "exp:%d" % pct, "EXP %d%%" % pct, Vector2(x, 166), Vector2(96, 26), func() -> void: Lontar.set_exp_percent(player, pct))
		x += 102.0
	var level_note := _label(1, "level_note", "", Vector2(0, 208), 11, "muted")
	ServiceWindow.wrap_label(level_note, SIZE.x - 32.0)
	level_note.text = "Naik level dari sini ikut ngasih poin status dan poin skill, sama kayak naik level biasa."


func _build_stat() -> void:
	_label(2, "stat_points_title", "Poin status sisa", Vector2(0, 0), 13)
	var pts := _label(2, "stat_points", "", Vector2(250, 0), 13)
	pts.size = Vector2(90, 20)
	pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var y := 28.0
	for s: String in Player.STAT_NAMES:
		_stepper(2, "stat:" + s, s.to_upper(), y, func() -> int: return player.base_stat(s), func(v: int) -> void: Lontar.set_stat(player, s, v), "maks %d" % Player.MAX_STAT)
		y += 32.0
	_btn(2, "stat_points:+100", "+100 poin", Vector2(0, y + 6), Vector2(100, 28), func() -> void: Lontar.add_stat_points(player, 100))
	_btn(2, "stats:max", "Semua 99", Vector2(106, y + 6), Vector2(100, 28), func() -> void: Lontar.all_stats_max(player))
	_btn(2, "stats:reset", "Reset stat", Vector2(212, y + 6), Vector2(100, 28), func() -> void: Lontar.reset_stats(player))


func _build_skill() -> void:
	_label(3, "skill_points_title", "Poin skill sisa", Vector2(0, 0), 13)
	var pts := _label(3, "skill_points", "", Vector2(250, 0), 13)
	pts.size = Vector2(90, 20)
	pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var x := 0.0
	for n in [1, 10, 50]:
		_btn(3, "skill_points:+%d" % n, "+%d poin" % n, Vector2(x, 26), Vector2(108, 28), func() -> void: Lontar.add_skill_points(player, n))
		x += 114.0
	var y := 66.0
	for row: Array in [
		["skills:reset", "Reset skill", "Semua poin balik, skill bawaan tetap.", "Reset"],
		["skills:quest", "Buka skill quest", "Skill quest jadi bisa dipelajari.", "Buka"],
		["skills:max", "Semua skill job maks", "Isi semua skill job ini ke level tertinggi.", "Isi"],
		["heal", "Pulihkan HP dan SP", "Isi penuh HP dan SP sekarang juga.", "Pulihkan"],
		["cooldowns", "Hapus jeda skill", "Semua cooldown langsung siap.", "Hapus"],
	]:
		UiKit.nine(pages[3], "inset", Vector2(0, y), Vector2(340, 44))
		UiKit.label(pages[3], row[1], 12, "text", Vector2(8, y + 4))
		UiKit.label(pages[3], row[2], 10, "muted", Vector2(8, y + 24))
		var act: Callable = _skill_action(str(row[0]))
		_btn(3, str(row[0]), str(row[3]), Vector2(236, y + 8), Vector2(96, 28), act)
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
	var money := _label(4, "keping", "", Vector2(200, 0), 13, "gold_dk")
	money.size = Vector2(140, 20)
	money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var x := 0.0
	for n in [10000, 100000, 1000000]:
		_btn(4, "keping:+%d" % n, "+%s" % {10000: "10rb", 100000: "100rb", 1000000: "1jt"}[n], Vector2(x, 24), Vector2(78, 26), func() -> void: Lontar.give_keping(player, n))
		x += 84.0
	_btn(4, "keping:zero", "Jadi 0", Vector2(x, 24), Vector2(78, 26), func() -> void: Lontar.zero_keping(player))
	search = LineEdit.new()
	search.placeholder_text = "Cari barang: ramuan"
	search.position = Vector2(0, 58)
	search.size = Vector2(340, 26)
	search.add_theme_font_size_override("font_size", UiKit.fs(12))
	search.text_changed.connect(func(_t: String) -> void: _fill_items())
	pages[4].add_child(search)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(0, 90)
	scroll.size = Vector2(344, 140)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pages[4].add_child(scroll)
	_item_grid.position = Vector2(2, 2)
	scroll.add_child(_item_grid)
	_label(4, "item_name", "", Vector2(0, 238), 12)
	_label(4, "amount_title", "Jumlah", Vector2(0, 266), 12, "muted")
	amount = SpinBox.new()
	amount.min_value = 1
	amount.max_value = 999
	amount.value = 1
	amount.position = Vector2(60, 262)
	amount.size = Vector2(110, 28)
	pages[4].add_child(amount)
	_btn(4, "item:give", "Ambil", Vector2(236, 260), Vector2(96, 30), give_selected, "primary")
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
		s.position = Vector2((i % 7) * 48.0, (i / 7) * 48.0)
		s.ref = id
		s.set_icon(ItemDB.get_item(id).icon)
		s.rarity = ItemDB.get_item(id).rarity
		s.selected = id == selected_item
		s.pressed.connect(func(_b: int, _d: bool) -> void: select_item(id))
		s.hovered.connect(func(x: UiSlot) -> void: hud.show_tip(InventoryWindow.item_tip(id), x))
		s.unhovered.connect(func(x: UiSlot) -> void: hud.hide_tip(x))
		_item_grid.add_child(s)
		item_slots.append(s)
	_item_grid.custom_minimum_size = Vector2(7 * 48.0, ceili(ids.size() / 7.0) * 48.0)
	_item_grid.size = _item_grid.custom_minimum_size


func _build_world() -> void:
	_label(5, "weapon_title", "Senjata", Vector2(0, 0), 12, "muted")
	weapon_pick = _options(5, Player.WEAPON_TYPES, Vector2(60, -3), 150)
	_btn(5, "weapon:set", "Pasang", Vector2(228, -3), Vector2(110, 28), func() -> void: Lontar.set_weapon(player, weapon_pick.get_item_text(weapon_pick.selected)))
	_label(5, "gear_title", "Perlengkapan", Vector2(0, 32), 12, "muted")
	var x := 0.0
	for g: String in Player.GEAR_TYPES:
		var c := CheckBox.new()
		c.text = g
		c.position = Vector2(x, 50)
		c.focus_mode = Control.FOCUS_NONE
		c.add_theme_font_size_override("font_size", UiKit.fs(11))
		c.add_theme_color_override("font_color", UiDB.color("text"))
		c.toggled.connect(func(on: bool) -> void: Lontar.set_gear(player, g, on))
		pages[5].add_child(c)
		gear_checks[g] = c
		x += 76.0
	_label(5, "spawn_title", "Spawn", Vector2(0, 86), 12, "muted")
	monster_pick = _options(5, MonsterDB.ids(), Vector2(60, 82), 150)
	_btn(5, "spawn:monster", "Spawn monster", Vector2(228, 82), Vector2(140, 28), func() -> void: Lontar.spawn_monster(hud.map, monster_pick.get_item_text(monster_pick.selected), player.cell))
	_btn(5, "spawn:ally", "Spawn kawan", Vector2(0, 116), Vector2(150, 28), func() -> void: Lontar.spawn_ally(hud.map, player.job, player.weapon_type))
	_btn(5, "spawn:troubadour_instrument", "Troubadour (instrument)", Vector2(158, 116), Vector2(230, 28), func() -> void: Lontar.spawn_ally(hud.map, "troubadour", "instrument"))
	_btn(5, "spawn:troubadour_whip", "Troubadour (whip)", Vector2(0, 150), Vector2(388, 28), func() -> void: Lontar.spawn_ally(hud.map, "troubadour", "whip"))
	_label(5, "tp_title", "Teleport", Vector2(0, 194), 12, "muted")
	tp_x = _spin(5, 0, MovementMap.MAP_SIZE.x - 1, 15, Vector2(70, 190))
	tp_y = _spin(5, 0, MovementMap.MAP_SIZE.y - 1, 15, Vector2(160, 190))
	_btn(5, "teleport", "Teleport", Vector2(262, 190), Vector2(100, 28), teleport)


func _options(pg: int, items: Array, pos: Vector2, width: float) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.position = pos
	o.size = Vector2(width, 28)
	o.add_theme_font_size_override("font_size", UiKit.fs(12))
	for i in items:
		o.add_item(str(i))
	pages[pg].add_child(o)
	return o


func _spin(pg: int, lo: int, hi: int, value: int, pos: Vector2) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = value
	s.position = pos
	s.size = Vector2(82, 28)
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
		(gear_checks[g] as CheckBox).set_pressed_no_signal(player.has_gear(g))
