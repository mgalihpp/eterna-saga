class_name Hud
extends CanvasLayer
## Placeholder "kotak-kotak" UI, built in code so there is no scene to keep in sync:
## basic info (HP/SP/EXP/Job bars), Status window (A), Inventory window (E), Skill window (S),
## hotbar (1 = Power Strike, 2 = Red Potion, 3 = Blue Potion, 4 = Ember Strike) and a message log.

const BG := Color(0.08, 0.09, 0.12, 0.88)
const BORDER := Color(0.5, 0.55, 0.65)
const MAX_LOG := 6
const STAT_LABELS := {"str": "STR", "agi": "AGI", "vit": "VIT", "int": "INT", "dex": "DEX", "luk": "LUK"}
## What each hotbar slot does: a skill or an item id.
const HOTBAR := [
	{"key": "1", "skill": "vg_power_strike"},
	{"key": "2", "item": "red_potion"},
	{"key": "3", "item": "blue_potion"},
	{"key": "4", "skill": "vg_ember_strike"},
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
## Skill id -> [name Label, learn Button]
var _skill_rows := {}
var _hotbar_labels: Array[Label] = []
var _log_label: Label
var _hint_label: Label
var _log: Array[String] = []


func setup(m: MovementMap) -> void:
	map = m
	player = m.player
	_build()
	_npc_dialog = NpcDialog.new()
	add_child(_npc_dialog)
	_npc_dialog.setup(player)
	player.inventory.changed.connect(_rebuild_inventory)
	player.stats_changed.connect(_update_footer)
	player.message.connect(add_message)
	_rebuild_inventory()
	add_message("Selamat datang di Eterna Saga (preview)")
	add_message("Klik monster: serang. Klik item: ambil. 1: Power Strike, 2/3: potion")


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
	_title.text = "Fledgling  Lv %d  /  Job %d" % [player.level, player.job_level]
	_set_bar(_hp, player.hp, player.max_hp, "HP")
	_set_bar(_sp, player.sp, player.max_sp, "SP")
	_set_bar(_exp, player.exp_points, player.exp_to_next(), "EXP")
	if player.job_level >= Player.JOB_MAX_LEVEL:
		_set_bar(_job, 1, 1, "Job MAX")
	else:
		_set_bar(_job, player.job_exp, player.job_exp_to_next(), "Job")
	_skill_points_label.text = "Skill point: %d" % player.skill_points
	for id in _skill_rows:
		var skill_def := SkillDB.get_skill(id)
		var lv := player.skill_level(id)
		_skill_rows[id][0].text = "%s  Lv %d/%d" % [skill_def.name, lv, skill_def.max_level]
		(_skill_rows[id][1] as Button).disabled = player.skill_points < 1 or lv >= skill_def.max_level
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
	for i in HOTBAR.size():
		var slot: Dictionary = HOTBAR[i]
		if slot.has("skill"):
			var cast := player.skill_cast(slot.skill)
			if cast.is_empty():
				_hotbar_labels[i].text = "%s\n%s\nbelum belajar" % [slot.key, SkillDB.get_skill(slot.skill).name]
			else:
				_hotbar_labels[i].text = "%s\n%s Lv%d\n%d SP" % [slot.key, cast.name, cast.level, cast.sp]
		else:
			_hotbar_labels[i].text = "%s\n%s\nx%d" % [slot.key, ItemDB.get_item(slot.item).name, player.inventory.count(slot.item)]
	_hint_label.visible = map.skill_targeting


func hotbar_use(index: int) -> void:
	var slot: Dictionary = HOTBAR[index]
	if slot.has("skill"):
		map.request_skill(slot.skill)
	else:
		player.use_item(slot.item)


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
	_skill_win.custom_minimum_size = Vector2(270, 0)
	var kbox := _skill_win.get_child(0) as VBoxContainer
	_skill_points_label = _label(kbox, "", 13)
	for id in SkillDB.all_ids():
		var row := HBoxContainer.new()
		kbox.add_child(row)
		var name_label := _label(row, "", 13)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_skill_rows[id] = [name_label, _button(row, "+", player.learn_skill.bind(id))]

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
	hot.offset_left = -130
	hot.offset_right = 130
	hot.offset_top = -78
	hot.offset_bottom = -10
	hot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(hot)
	var hrow := HBoxContainer.new()
	hot.add_child(hrow)
	for i in HOTBAR.size():
		var b := _slot_button(hrow, Vector2(80, 56), _slot_color(HOTBAR[i]))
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

	# Message log, bottom left.
	_log_label = Label.new()
	_log_label.anchor_top = 1.0
	_log_label.anchor_bottom = 1.0
	_log_label.offset_left = 12
	_log_label.offset_right = 440
	_log_label.offset_top = -120
	_log_label.offset_bottom = -12
	_log_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_log_label.add_theme_font_size_override("font_size", 12)
	_log_label.add_theme_constant_override("outline_size", 4)
	_log_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_log_label)

	# Skill targeting hint, top center.
	_hint_label = Label.new()
	_hint_label.text = "Power Strike: klik monster target (klik kanan / Esc batal)"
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
	return ItemDB.get_item(slot.item).color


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
