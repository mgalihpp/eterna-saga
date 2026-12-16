extends PanelContainer
## The developer cheat panel (` backtick). Built in code like the HUD. Debug builds only: the map loads
## this script through OS.is_debug_build() and the folder is excluded from release exports.
## Every button calls a function of cheats.gd.

const Cheats := preload("res://scripts/debug/cheats.gd")
const WIDTH := 330.0

var map: MovementMap
var player: Player
var _box := VBoxContainer.new()
var _status: Label
var _job_pick: OptionButton
var _weapon_pick: OptionButton
var _monster_pick: OptionButton
var _item_pick: OptionButton
var _amount: SpinBox
var _tx: SpinBox
var _ty: SpinBox
var _spins := {}


func setup(m: MovementMap) -> void:
	map = m
	player = m.player
	name = "DebugPanel"
	visible = false
	custom_minimum_size = Vector2(WIDTH, 0)
	position = Vector2(300, 40)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.05, 0.05, 0.95)
	bg.border_color = Color(1, 0.4, 0.3)
	bg.set_border_width_all(1)
	bg.set_content_margin_all(8)
	add_theme_stylebox_override("panel", bg)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 520)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_box)
	_build()


func _build() -> void:
	_label("DEBUG (`)  cuma di build debug")
	_status = _label("")
	_section("Job dan level")
	_job_pick = _options(SkillDB.job_ids().map(func(j: String) -> String: return j))
	_button("Ganti job (tanpa syarat)", func() -> void: _say("job" if Cheats.set_job(player, _job_pick.get_item_text(_job_pick.selected)) else "gagal"))
	_spin("Base level", 1, Cheats.MAX_BASE_LEVEL, func(v: int) -> void: Cheats.set_base_level(player, v))
	_spin("Job level", 1, Player.JOB_MAX_LEVEL, func(v: int) -> void: Cheats.set_job_level(player, v))
	_section("Stat")
	for s in Player.STAT_NAMES:
		_spin(s.to_upper(), 1, Player.MAX_STAT, func(v: int) -> void: Cheats.set_stat(player, s, v))
	_button("HP dan SP penuh", func() -> void: Cheats.full_restore(player))
	_section("Senjata dan perlengkapan")
	_weapon_pick = _options(Player.WEAPON_TYPES)
	_button("Pasang senjata", func() -> void: Cheats.set_weapon(player, _weapon_pick.get_item_text(_weapon_pick.selected)))
	for g in Player.GEAR_TYPES:
		var check := CheckBox.new()
		check.text = g
		check.focus_mode = Control.FOCUS_NONE
		check.button_pressed = player.has_gear(g)
		check.toggled.connect(func(on: bool) -> void: Cheats.set_gear(player, g, on))
		_box.add_child(check)
	_section("Skill")
	_button("+10 skill point", func() -> void: Cheats.add_skill_points(player, 10))
	_button("Max semua skill job ini", func() -> void: _say("%d skill" % Cheats.max_all_skills(player)))
	_section("Spawn")
	_monster_pick = _options(MonsterDB.ids())
	_button("Spawn monster", func() -> void: Cheats.spawn_monster(map, _monster_pick.get_item_text(_monster_pick.selected), player.cell))
	_button("Spawn kawan", func() -> void: Cheats.spawn_ally(map, player.job, player.weapon_type))
	_button("Spawn kawan Troubadour (instrument)", func() -> void: Cheats.spawn_ally(map, "troubadour", "instrument"))
	_button("Spawn kawan Troubadour (whip)", func() -> void: Cheats.spawn_ally(map, "troubadour", "whip"))
	_section("Item dan keping")
	_item_pick = _options(ItemDB.all_ids())
	_amount = _number(1, 999, 1)
	_button("Kasih item", func() -> void: Cheats.give_item(player, _item_pick.get_item_text(_item_pick.selected), int(_amount.value)))
	_button("+10.000 keping", func() -> void: Cheats.give_keping(player, 10000))
	_section("Teleport")
	var row := HBoxContainer.new()
	_box.add_child(row)
	_tx = _number(0, MovementMap.MAP_SIZE.x - 1, player.cell.x, row)
	_ty = _number(0, MovementMap.MAP_SIZE.y - 1, player.cell.y, row)
	_button("Teleport", func() -> void: _say("pindah" if Cheats.teleport(player, Vector2i(int(_tx.value), int(_ty.value))) else "tidak bisa jalan di sana"))


func _say(text: String) -> void:
	_status.text = text


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	_box.add_child(l)
	return l


func _section(text: String) -> void:
	_label(text).add_theme_color_override("font_color", Color(1, 0.7, 0.4))


func _button(text: String, on_press: Callable, parent: Node = null) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(on_press)
	(parent if parent != null else _box).add_child(b)
	return b


func _options(items: Array) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for i in items:
		o.add_item(str(i))
	_box.add_child(o)
	return o


func _number(lo: float, hi: float, value: float, parent: Node = null) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = value
	(parent if parent != null else _box).add_child(s)
	return s


## A labeled number box; `apply` gets the value when Enter is pressed or the box changes.
func _spin(title: String, lo: int, hi: int, apply: Callable) -> void:
	var row := HBoxContainer.new()
	_box.add_child(row)
	var l := Label.new()
	l.text = title
	l.custom_minimum_size = Vector2(90, 0)
	row.add_child(l)
	var s := _number(lo, hi, lo, row)
	_spins[title] = s
	_button("Set", func() -> void: apply.call(int(s.value)), row)
