class_name Hud
extends CanvasLayer
## Placeholder "kotak-kotak" UI, built in code so there is no scene to keep in sync:
## basic info (HP/SP/EXP/Job bars), Status window (A), Inventory window (E), Skill window (S),
## hotbar (keys 1-9; the first four start as Ironfall Strike, Red Potion, Blue Potion, Cinder Lance)
## and a message log. The Skill window lists the skills of the current job line, learns them, casts
## them, pins them to the hotbar and offers the job change once the rules allow it.

const BG := Color(0.08, 0.09, 0.12, 0.88)
const BORDER := Color(0.5, 0.55, 0.65)
const MAX_LOG := 6
const STAT_LABELS := {"str": "STR", "agi": "AGI", "vit": "VIT", "int": "INT", "dex": "DEX", "luk": "LUK"}
const SLOTS := 9
## Slots a new game starts with; the rest are empty until a skill is pinned.
const DEFAULT_HOTBAR := [
	{"skill": "vg_ironfall_strike"},
	{"item": "red_potion"},
	{"item": "blue_potion"},
	{"skill": "ar_cinder_lance"},
]

var map: MovementMap
var player: Player

var _title: Label
var _hp: Array  # [ProgressBar, Label]
var _sp: Array
var _exp: Array
var _job: Array
var _status_win: PanelContainer
var _stat_values := {}
var _stat_buttons := {}
var _points_label: Label
var _derived_label: Label
var _inv_win: PanelContainer
var _inv_grid: GridContainer
var _inv_footer: Label
var _npc_dialog: NpcDialog
var _skill_win: PanelContainer
var _skill_points_label: Label
var _skill_list: VBoxContainer
var _job_box: GridContainer
var _shown_job := ""
var _job_key := ""
## Skill id -> [name Label, learn Button, use Button, pin Button]
var _skill_rows := {}
## What each hotbar slot does: {} (empty), {"skill": id} or {"item": id}.
var hotbar: Array[Dictionary] = []
var _cast_bar: ProgressBar
var _hotbar_labels: Array[Label] = []
var _log_label: Label
var _info_win: PanelContainer
var _quest_win: PanelContainer
var _quest_label: Label
var _hint_label: Label
## Window a skill uses to ask something (choose a model, a destination, an item to appraise).
var _choice_win: PanelContainer
var _choice_box: VBoxContainer
## The vending stall window and what it shows now.
var _stall_win: PanelContainer
var _stall_box: VBoxContainer
var _stall_key := ""
var _buff_label: Label
var _log: Array[String] = []


func setup(m: MovementMap) -> void:
	map = m
	player = m.player
	hotbar.clear()
	for i in SLOTS:
		hotbar.append(DEFAULT_HOTBAR[i].duplicate() if i < DEFAULT_HOTBAR.size() else {})
	_build()
	_npc_dialog = NpcDialog.new()
	add_child(_npc_dialog)
	_npc_dialog.setup(player)
	player.inventory.changed.connect(_rebuild_inventory)
	player.stats_changed.connect(_update_footer)
	player.message.connect(add_message)
	player.choice_requested.connect(_show_choice)
	_rebuild_inventory()
	add_message("Selamat datang di Eterna Saga (preview)")
	add_message("Klik monster: serang. Klik item: ambil. 1-9: hotbar (S: skill, Pin buat pasang skill)")


func add_message(text: String) -> void:
	_log.append(text)
	if _log.size() > MAX_LOG:
		_log.pop_front()
	_log_label.text = "\n".join(_log)


func open_npc(npc: Npc) -> void:
	_npc_dialog.open(npc)


func close_npc() -> void:
	_npc_dialog.close()


func npc_dialog() -> NpcDialog:
	return _npc_dialog


func toggle_status() -> void:
	_status_win.visible = not _status_win.visible


func toggle_inventory() -> void:
	_inv_win.visible = not _inv_win.visible


func toggle_skills() -> void:
	_skill_win.visible = not _skill_win.visible


func _process(_delta: float) -> void:
	if player == null:
		return
	_title.text = "%s  Lv %d  /  Job %d" % [SkillDB.job_info(player.job).name, player.level, player.job_level]
	_set_bar(_hp, player.hp, player.max_hp, "HP")
	_set_bar(_sp, player.sp, player.max_sp, "SP")
	_set_bar(_exp, player.exp_points, player.exp_to_next(), "EXP")
	if player.job_level >= Player.JOB_MAX_LEVEL:
		_set_bar(_job, 1, 1, "Job MAX")
	else:
		_set_bar(_job, player.job_exp, player.job_exp_to_next(), "Job")
	_skill_points_label.text = "Skill point: %d   Senjata: %s" % [player.skill_points, player.weapon_type]
	_sync_skill_window()
	for s in Player.STAT_NAMES:
		_stat_values[s].text = str(player.stat(s))
		var b: Button = _stat_buttons[s]
		b.text = "+ (%d)" % player.stat_cost(s)
		b.disabled = player.stat_points < player.stat_cost(s)
	_points_label.text = "Stat point: %d" % player.stat_points
	_derived_label.text = "ATK  %d ~ %d\nHIT  %d\nFLEE %d (+%d lucky)\nCRIT %.1f%%\nDEF  %d\nASPD %d  (%.0f ms)\nHP   %d / %d\nSP   %d / %d" % [
		player.atk_min, player.atk_max, player.hit, player.flee, int(player.perfect_dodge),
		player.crit, player.def, int(player.aspd), player.attack_delay_ms,
		player.hp, player.max_hp, player.sp, player.max_sp]
	for i in SLOTS:
		_hotbar_labels[i].text = _slot_text(i)
	_update_quest_tracker()
	_update_buffs()
	_update_stall()
	_hint_label.visible = map.skill_targeting
	if map.skill_targeting:
		var pending := map.pending_skill()
		_hint_label.text = "%s: klik %s (klik kanan / Esc batal)" % [pending.name, "tanah" if pending.target == "ground" else "monster target"]
	_cast_bar.visible = player.caster.is_casting()
	_cast_bar.value = player.caster.cast_progress()


## One line per buff, debuff or status on the player, plus the Chi Pearls.
func _update_buffs() -> void:
	var lines: Array[String] = []
	if player.pearls > 0:
		lines.append("Chi Pearl: %d" % player.pearls)
	for id in player.buffs:
		var b: Buff = player.buffs[id]
		if b.id in ["hidden", "tp_performing"]:
			continue
		lines.append("%s%s%s" % [b.name, "" if b.left == INF else " %ds" % ceili(b.left), "" if b.count < 0 else " x%d" % b.count])
	for st in player.statuses:
		lines.append("%s %ds" % [Unit.STATUS_TEXT.get(st, st), ceili(player.statuses[st])])
	_buff_label.text = "\n".join(lines)
	_buff_label.visible = not lines.is_empty()


## Shows the options of Player.ask() as buttons; the answer goes back through Player.answer().
func _show_choice(title: String, options: Array) -> void:
	for c in _choice_box.get_children():
		c.queue_free()
	_label(_choice_box, title, 14).add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	for i in options.size():
		_button(_choice_box, str(options[i]), _pick_choice.bind(i))
	_button(_choice_box, "Batal", _pick_choice.bind(-1))
	_choice_win.visible = true


func _pick_choice(i: int) -> void:
	_choice_win.visible = false
	if i >= 0:
		player.answer(i)
	else:
		player.pending_choice = {}


func choice_window_visible() -> bool:
	return _choice_win.visible


## The stall window: bag items to put up (price and amount), what is up, a close button.
func _update_stall() -> void:
	_stall_win.visible = not player.stall.is_empty()
	if player.stall.is_empty():
		_stall_key = ""
		return
	var key := JSON.stringify([player.stall.items, player.inventory.items, player.stall.earned])
	if key == _stall_key:
		return
	_stall_key = key
	for c in _stall_box.get_children():
		c.queue_free()
	_label(_stall_box, "Slot %d/%d  untung %d keping" % [player.stall.items.size(), player.stall.slots, player.stall.earned], 12)
	for it: Dictionary in player.stall.items:
		_label(_stall_box, "%s x%d @ %d" % [ItemDB.get_item(it.id).name, it.qty, it.price], 12)
	for id in ItemDB.all_ids():
		if player.inventory.count(id) > 0:
			var row := HBoxContainer.new()
			_stall_box.add_child(row)
			_label(row, "%s x%d" % [ItemDB.get_item(id).name, player.inventory.count(id)], 12).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var price := SpinBox.new()
			price.min_value = 1
			price.max_value = SkillMisc.MAX_PRICE
			price.value = maxi(ItemDB.get_item(id).get("sell", 1) * 2, 1)
			row.add_child(price)
			_button(row, "Pasang", _stall_put.bind(id, price))
	_button(_stall_box, "Tutup lapak", SkillMisc.close_stall.bind(player))


func _stall_put(id: String, price: SpinBox) -> void:
	var why := SkillMisc.stall_add(player, id, player.inventory.count(id), int(price.value))
	if why != "":
		add_message(why)
	_stall_key = ""


## Open quests under the basic info: title, the item and its count, where it drops, what next.
func _update_quest_tracker() -> void:
	var open := player.active_quests()
	_quest_win.visible = not open.is_empty()
	if open.is_empty():
		return
	_quest_win.position.y = _info_win.position.y + _info_win.size.y + 8.0
	var lines: Array[String] = []
	for q in open:
		lines.append(q.title)
		for line in player.quest_progress_lines(q):
			lines.append("  Kumpulkan " + line)
		if player.quest_ready(q):
			lines.append("  Lengkap! Serahkan ke NPC pemberi quest.")
		else:
			lines.append("  " + NpcDB.source_text(q))
	_quest_label.text = "\n".join(lines)
	_quest_win.reset_size()


func hotbar_use(index: int) -> void:
	var slot: Dictionary = hotbar[index]
	if slot.has("skill"):
		map.request_skill(slot.skill)
	elif slot.has("item"):
		player.use_item(slot.item)


## Pins a skill to the first empty slot after the four defaults, else to the last slot.
## Returns the slot index.
func pin_skill(id: String) -> int:
	for i in range(DEFAULT_HOTBAR.size(), SLOTS):
		if hotbar[i].is_empty():
			hotbar[i] = {"skill": id}
			return i
	hotbar[SLOTS - 1] = {"skill": id}
	return SLOTS - 1


func _slot_text(i: int) -> String:
	var slot: Dictionary = hotbar[i]
	var key := str(i + 1)
	if slot.has("skill"):
		var cast := player.skill_cast(slot.skill)
		if cast.is_empty():
			return "%s\n%s\nbelum belajar" % [key, SkillDB.get_skill(slot.skill).name]
		var third := "%d SP" % cast.sp
		var cd := player.caster.cooldown_left(slot.skill)
		if cd > 0.0:
			third = "CD %.1f s" % (cd / 1000.0)
		elif player.caster.global_ms > 0.0:
			third = "delay"
		return "%s\n%s Lv%d\n%s" % [key, cast.name, cast.level, third]
	if slot.has("item"):
		return "%s\n%s\nx%d" % [key, ItemDB.get_item(slot.item).name, player.inventory.count(slot.item)]
	return key


## Rows follow the job: rebuilt when the job changes, refreshed every frame otherwise.
func _sync_skill_window() -> void:
	if player.job != _shown_job:
		_rebuild_skill_rows()
	for id: String in _skill_rows:
		var s := SkillDB.get_skill(id)
		var lv := player.skill_level(id)
		var row: Array = _skill_rows[id]
		var tag := " (belum didukung)" if SkillCaster.support_of(s.handler) == "unsupported" else ""
		row[0].text = "%s  Lv %d/%d%s" % [s.name, lv, s.max_level, tag]
		row[0].tooltip_text = s.desc
		var why := player.learn_blocker(id)
		(row[1] as Button).disabled = why != ""
		(row[1] as Button).tooltip_text = why
		(row[2] as Button).disabled = lv == 0 or s.type != "active"
	var key := "%s|%d|%d" % [player.job, player.job_level, player.skill_level(SkillDB.BASIC_TRAINING)]
	if key != _job_key:
		_job_key = key
		_rebuild_job_buttons()


func _rebuild_skill_rows() -> void:
	_shown_job = player.job
	_skill_rows.clear()
	for c in _skill_list.get_children():
		c.queue_free()
	for j in SkillDB.job_chain(player.job):
		_label(_skill_list, SkillDB.job_info(j).name, 12).add_theme_color_override("font_color", Color(0.7, 0.85, 1))
		for id in SkillDB.ids_for_job(j):
			var row := HBoxContainer.new()
			_skill_list.add_child(row)
			var name_label := _label(row, "", 12)
			name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_label.mouse_filter = Control.MOUSE_FILTER_PASS
			_skill_rows[id] = [
				name_label,
				_button(row, "+", player.learn_skill.bind(id)),
				_button(row, "Pakai", map.request_skill.bind(id)),
				_button(row, "Pin", pin_skill.bind(id)),
			]


func _rebuild_job_buttons() -> void:
	for c in _job_box.get_children():
		c.queue_free()
	for j in SkillDB.children_of(player.job):
		var b := _button(_job_box, "Ganti job: %s" % SkillDB.job_info(j).name, player.change_job.bind(j))
		var why := player.change_job_blocker(j)
		b.disabled = why != ""
		b.tooltip_text = why


# --- building the boxes -----------------------------------------------------

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Basic info, top left.
	var info := _window(root, "")
	info.position = Vector2(10, 10)
	info.custom_minimum_size = Vector2(270, 0)
	_info_win = info
	var box := info.get_child(0) as VBoxContainer
	_title = _label(box, "", 15)
	_hp = _bar(box, Color(0.3, 0.85, 0.35))
	_sp = _bar(box, Color(0.3, 0.55, 1.0))
	_exp = _bar(box, Color(0.95, 0.8, 0.3))
	_job = _bar(box, Color(0.55, 0.9, 0.55))
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	_button(buttons, "Status (A)", toggle_status)
	_button(buttons, "Inventory (E)", toggle_inventory)
	_button(buttons, "Skill (S)", toggle_skills)

	# Skill window, under the basic info.
	_skill_win = _window(root, "Skill")
	_skill_win.position = Vector2(10, 190)
	_skill_win.custom_minimum_size = Vector2(380, 0)
	var kbox := _skill_win.get_child(0) as VBoxContainer
	_skill_points_label = _label(kbox, "", 13)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 230)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	kbox.add_child(scroll)
	_skill_list = VBoxContainer.new()
	_skill_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_skill_list)
	_job_box = GridContainer.new()
	_job_box.columns = 2
	kbox.add_child(_job_box)

	# Quest tracker, under the basic info: only while a quest is open.
	_quest_win = _window(root, "Quest")
	_quest_win.position = Vector2(10, 170)
	_quest_win.custom_minimum_size = Vector2(270, 0)
	_quest_win.visible = false
	_quest_label = _label(_quest_win.get_child(0) as VBoxContainer, "", 12)
	_quest_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_buff_label = _label(root, "", 12)
	_buff_label.position = Vector2(300, 10)
	_buff_label.add_theme_color_override("font_color", Color(0.8, 1, 0.8))

	_choice_win = _window(root, "")
	_choice_win.set_anchors_preset(Control.PRESET_CENTER)
	_choice_win.custom_minimum_size = Vector2(260, 0)
	_choice_win.visible = false
	_choice_box = _choice_win.get_child(0) as VBoxContainer

	_stall_win = _window(root, "Lapak")
	_stall_win.position = Vector2(420, 120)
	_stall_win.custom_minimum_size = Vector2(340, 0)
	_stall_win.visible = false
	var stall_scroll := ScrollContainer.new()
	stall_scroll.custom_minimum_size = Vector2(0, 260)
	(_stall_win.get_child(0) as VBoxContainer).add_child(stall_scroll)
	_stall_box = VBoxContainer.new()
	_stall_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stall_scroll.add_child(_stall_box)
	_quest_label.custom_minimum_size = Vector2(250, 0)

	# Status window, top right.
	_status_win = _window(root, "Status")
	_anchor_top_right(_status_win, 10, 270)
	var sbox := _status_win.get_child(0) as VBoxContainer
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	sbox.add_child(cols)
	var grid := GridContainer.new()
	grid.columns = 3
	cols.add_child(grid)
	for s in Player.STAT_NAMES:
		_label(grid, STAT_LABELS[s], 13)
		var v := _label(grid, "", 13)
		v.custom_minimum_size = Vector2(26, 0)
		_stat_values[s] = v
		_stat_buttons[s] = _button(grid, "+", player.raise_stat.bind(s))
	_derived_label = _label(cols, "", 12)
	_points_label = _label(sbox, "", 13)

	# Inventory window, under the status window.
	_inv_win = _window(root, "Inventory")
	_anchor_top_right(_inv_win, 250, 270)
	var ibox := _inv_win.get_child(0) as VBoxContainer
	_inv_grid = GridContainer.new()
	_inv_grid.columns = 5
	ibox.add_child(_inv_grid)
	_inv_footer = _label(ibox, "Klik potion buat pakai", 11)

	# Hotbar, bottom center.
	var hot := PanelContainer.new()
	hot.add_theme_stylebox_override("panel", _style())
	hot.anchor_left = 0.5
	hot.anchor_right = 0.5
	hot.anchor_top = 1.0
	hot.anchor_bottom = 1.0
	hot.offset_left = -370
	hot.offset_right = 370
	hot.offset_top = -78
	hot.offset_bottom = -10
	hot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(hot)
	var hrow := HBoxContainer.new()
	hot.add_child(hrow)
	for i in SLOTS:
		var b := _slot_button(hrow, Vector2(80, 56), _slot_color(hotbar[i]))
		b.pressed.connect(hotbar_use.bind(i))
		# Small item/skill box in the top-left corner so the text stays readable.
		var icon := b.get_child(0) as ColorRect
		icon.set_anchors_preset(Control.PRESET_TOP_LEFT)
		icon.position = Vector2(5, 5)
		icon.size = Vector2(12, 12)
		var l := _label(b, "", 10)
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_hotbar_labels.append(l)

	# Cast bar, just above the hotbar.
	_cast_bar = ProgressBar.new()
	_cast_bar.anchor_left = 0.5
	_cast_bar.anchor_right = 0.5
	_cast_bar.anchor_top = 1.0
	_cast_bar.anchor_bottom = 1.0
	_cast_bar.offset_left = -100
	_cast_bar.offset_right = 100
	_cast_bar.offset_top = -102
	_cast_bar.offset_bottom = -88
	_cast_bar.show_percentage = false
	_cast_bar.max_value = 1.0
	_cast_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cast_bar.visible = false
	root.add_child(_cast_bar)

	# Message log, bottom left.
	_log_label = Label.new()
	_log_label.anchor_top = 1.0
	_log_label.anchor_bottom = 1.0
	_log_label.offset_left = 12
	_log_label.offset_right = 440
	_log_label.offset_top = -190  # Above the hotbar, which is wide with nine slots.
	_log_label.offset_bottom = -84
	_log_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_log_label.add_theme_font_size_override("font_size", 12)
	_log_label.add_theme_constant_override("outline_size", 4)
	_log_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_log_label)

	# Skill targeting hint, top center.
	_hint_label = Label.new()
	_hint_label.text = "Skill: klik target (klik kanan / Esc batal)"
	_hint_label.anchor_left = 0.5
	_hint_label.anchor_right = 0.5
	_hint_label.offset_left = -220
	_hint_label.offset_right = 220
	_hint_label.offset_top = 14
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_color_override("font_color", Color(1, 0.7, 0.3))
	_hint_label.add_theme_constant_override("outline_size", 5)
	_hint_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hint_label)


func _update_footer() -> void:
	_inv_footer.text = "Keping: %d  |  Klik potion buat pakai" % player.keping


func _rebuild_inventory() -> void:
	_update_footer()
	for c in _inv_grid.get_children():
		c.queue_free()
	for id in player.inventory.items:
		var data := ItemDB.get_item(id)
		var b := _slot_button(_inv_grid, Vector2(44, 44), data.color, data.icon)
		b.tooltip_text = "%s\n%s" % [data.name, data.desc]
		var count := _label(b, str(player.inventory.items[id]), 11)
		count.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		count.offset_left = -24
		count.offset_top = -18
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if ItemDB.is_usable(id):
			b.pressed.connect(player.use_item.bind(id))
	# Empty slots so the grid reads as a bag.
	for i in Inventory.MAX_SLOTS - player.inventory.items.size():
		var empty := _slot_button(_inv_grid, Vector2(44, 44), Color(0, 0, 0, 0))
		empty.disabled = true


func _slot_color(slot: Dictionary) -> Color:
	if slot.has("skill"):
		return Color(1, 0.55, 0.2)
	if slot.has("item"):
		return ItemDB.get_item(slot.item).color
	return Color(0.35, 0.35, 0.4, 0.6)  # Empty slot.


func _style(bg := BG) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = BORDER
	s.set_border_width_all(1)
	s.set_content_margin_all(8)
	return s


func _window(parent: Control, title: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style())
	parent.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	if title != "":
		_label(v, title, 14).add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	return p


func _anchor_top_right(c: Control, top: float, width: float) -> void:
	c.anchor_left = 1.0
	c.anchor_right = 1.0
	c.offset_left = -width - 10
	c.offset_right = -10
	c.offset_top = top
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN


func _label(parent: Node, text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE  # Keep number keys for the hotbar.
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


## A square slot: dark box with a colored item box inside.
func _slot_button(parent: Node, size: Vector2, color: Color, icon_tex: Texture2D = null) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _style(Color(0.15, 0.16, 0.2, 0.95)))
	b.add_theme_stylebox_override("hover", _style(Color(0.25, 0.27, 0.33, 0.95)))
	b.add_theme_stylebox_override("pressed", _style(Color(0.35, 0.37, 0.45, 0.95)))
	b.add_theme_stylebox_override("disabled", _style(Color(0.1, 0.1, 0.13, 0.6)))
	parent.add_child(b)
	if icon_tex != null:
		var pic := TextureRect.new()
		pic.texture = icon_tex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.set_anchors_preset(Control.PRESET_CENTER)
		pic.offset_left = -14
		pic.offset_right = 14
		pic.offset_top = -14
		pic.offset_bottom = 14
		b.add_child(pic)
	elif color.a > 0.0:
		var icon := ColorRect.new()
		icon.color = color
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.set_anchors_preset(Control.PRESET_CENTER)
		icon.offset_left = -10
		icon.offset_right = 10
		icon.offset_top = -10
		icon.offset_bottom = 10
		icon.modulate.a = 0.85
		b.add_child(icon)
	return b


func _bar(parent: Node, color: Color) -> Array:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 16)
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.6)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	parent.add_child(bar)
	var text := _label(bar, "", 11)
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.add_theme_constant_override("outline_size", 3)
	text.add_theme_color_override("font_outline_color", Color.BLACK)
	return [bar, text]


func _set_bar(bar: Array, value: int, max_value: int, label: String) -> void:
	var pb: ProgressBar = bar[0]
	pb.max_value = maxi(max_value, 1)
	pb.value = value
	(bar[1] as Label).text = "%s  %d / %d" % [label, value, max_value]
