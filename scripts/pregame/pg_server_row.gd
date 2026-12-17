class_name PgServerRow
extends Button
## One server of the list (696x80): status dot, name, a "Terakhir dipakai" tag, region and ping, and the load word with 5 pips.
## Full servers stay selectable; a server in maintenance is greyed out and cannot be picked.

const LOAD_WORDS := {0: "Perawatan", 1: "Sepi", 2: "Sepi", 3: "Normal", 4: "Ramai", 5: "Penuh"}
const LOAD_COLORS := {"low": Color("#4f8a3a"), "mid": Color("#c8702a"), "high": Color("#b8432e"), "off": Color("#a8977f")}

var server: Dictionary = {}
var selected := false
var is_last := false
var _dot: TextureRect
var _name: Label
var _tag: Control
var _line: Label
var _load: Label
var _pips: Array[TextureRect] = []


func setup(s: Dictionary, last_used: bool, size_px: Vector2) -> PgServerRow:
	server = s
	is_last = last_used
	name = "Row_" + str(s.id)
	custom_minimum_size = size_px
	size = size_px
	flat = false
	text = ""
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	disabled = s.status == "maintenance"
	var off: bool = disabled or s.status == "full"
	_dot = PregameKit.image("frames/dot_%s.png" % _dot_name(), Rect2(24, 31, 18, 18))
	add_child(_dot)
	_name = PregameKit.label(str(s.name), 22, PregameKit.DIS_TEXT if off else PregameKit.INK, 0)
	_name.position = Vector2(56, 10)
	_name.size = Vector2(200, 30)
	add_child(_name)
	var name_w := _name.get_theme_font("font").get_string_size(_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	if last_used:
		var tag := Panel.new()
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.add_theme_stylebox_override("panel", PregameKit.box("frames/pill.png", 14))
		var tl := PregameKit.label("Terakhir dipakai", 13, PregameKit.PLUM, 700)
		tl.position = Vector2(12, 0)
		tl.size = Vector2(130, 28)
		tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tag.add_child(tl)
		tag.position = Vector2(56 + name_w + 12.0, 13)
		tag.size = Vector2(154, 28)
		add_child(tag)
		_tag = tag
	var detail := "%s · Ping %d ms" % [s.region, int(s.ping_ms)]
	if disabled:
		detail = "%s · Kembali sekitar %s" % [s.region, s.maintenance_until]
	_line = PregameKit.label(detail, 14, PregameKit.DIS_TEXT if off else PregameKit.MUTED, 600)
	_line.position = Vector2(56, 44)
	_line.size = Vector2(380, 22)
	add_child(_line)
	var load_level := int(s.load)
	var tone := "off" if off else ("low" if load_level <= 2 else ("mid" if load_level <= 4 else "high"))
	_load = PregameKit.label(str(LOAD_WORDS.get(load_level, "")), 15, LOAD_COLORS[tone], 700)
	_load.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_load.position = Vector2(size.x - 28.0 - 5 * 15.0 - 8.0 - 140.0, 26)
	_load.size = Vector2(140, 24)
	_load.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_load)
	for i in 5:
		var p := PregameKit.image("frames/pip_on.png" if i < load_level else "frames/pip_off.png", Rect2(size.x - 28.0 - 5 * 15.0 + i * 15.0, 30, 12, 20))
		var t: Color = LOAD_COLORS[tone]
		p.modulate = Color(t.r / 0.31, t.g / 0.54, t.b / 0.23) if i < load_level else Color.WHITE
		add_child(p)
		_pips.append(p)
	mouse_entered.connect(refresh)
	mouse_exited.connect(refresh)
	refresh()
	return self


func _dot_name() -> String:
	match str(server.status):
		"maintenance":
			return "maintenance"
		"full":
			return "full"
	return "busy" if int(server.load) >= 4 else ("normal" if int(server.load) == 3 else "online")


func set_selected(on: bool) -> void:
	selected = on
	refresh()


func refresh() -> void:
	var normal := "frames/row_disabled.png" if disabled else ("frames/row_selected.png" if selected else "frames/row_normal.png")
	var hover := "frames/row_disabled.png" if disabled else ("frames/row_selected.png" if selected else "frames/row_hover.png")
	var b := PregameKit.box(normal, 22, 4)
	var h := PregameKit.box(hover, 22, 4)
	add_theme_stylebox_override("normal", b)
	add_theme_stylebox_override("disabled", b)
	add_theme_stylebox_override("hover", h)
	add_theme_stylebox_override("pressed", h)
	add_theme_stylebox_override("hover_pressed", h)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
