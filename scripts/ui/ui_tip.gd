class_name UiTip
extends Control
## The dark plum tooltip of the design page. show_tip() takes:
##   icon, title, sub (muted line under the title), rows [[left, right]], body (wrapped text),
##   head (red heading, "Masih kekunci. Butuh:"), req [{text, ok}], warn (red line).

const WIDTH := 240.0
const PAD := 10.0

var _bg: NinePatchRect
var _box := VBoxContainer.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	visible = false
	_bg = UiKit.nine(self, "tooltip", Vector2.ZERO, Vector2(WIDTH, 60))
	_box.position = Vector2(PAD, PAD - 2)
	_box.custom_minimum_size = Vector2(WIDTH - PAD * 2.0, 0)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 3)
	add_child(_box)


func _line(text: String, size: int, color: Color, wrap := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiKit.fs(size))
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(WIDTH - PAD * 2.0, 0)
	_box.add_child(l)
	return l


func show_tip(data: Dictionary, near: Vector2) -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var tip_text := UiDB.color("tip_text")
	var muted := UiDB.color("tip_muted")
	var bad := Color.html("#ff8a6a")
	var good := Color.html("#8fe07a")
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 8)
	_box.add_child(head)
	if data.get("icon") != null:
		var pic := TextureRect.new()
		pic.texture = data.icon
		pic.custom_minimum_size = Vector2(32, 32)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(pic)
	var names := VBoxContainer.new()
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(names)
	var t := Label.new()
	t.text = str(data.get("title", ""))
	t.add_theme_font_size_override("font_size", UiKit.fs(14))
	t.add_theme_color_override("font_color", UiDB.color("title"))
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.add_child(t)
	if data.get("sub", "") != "":
		var s := Label.new()
		s.text = data.sub
		s.add_theme_font_size_override("font_size", UiKit.fs(11))
		s.add_theme_color_override("font_color", muted)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		names.add_child(s)
	for row: Array in data.get("rows", []):
		var r := HBoxContainer.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.add_child(r)
		var k := Label.new()
		k.text = str(row[0])
		k.add_theme_font_size_override("font_size", UiKit.fs(11))
		k.add_theme_color_override("font_color", muted)
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		k.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(k)
		var v := Label.new()
		v.text = str(row[1])
		v.add_theme_font_size_override("font_size", UiKit.fs(11))
		v.add_theme_color_override("font_color", UiDB.color("gold") if row.size() < 3 else Color.html(row[2]))
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(v)
	if data.get("body", "") != "":
		_line(data.body, 11, tip_text)
	if data.get("head", "") != "":
		_line(data.head, 11, bad)
	for q: Dictionary in data.get("req", []):
		_line("%s %s" % ["✓" if q.ok else "✗", q.text], 11, good if q.ok else bad)
	if data.get("warn", "") != "":
		_line(data.warn, 11, bad)
	visible = true
	_box.reset_size()
	var h := _box.get_combined_minimum_size().y + PAD * 2.0 - 4.0
	_bg.size = Vector2(WIDTH, h)
	size = _bg.size
	var vp := get_viewport_rect().size
	var p := near + Vector2(14, 14)
	if p.x + WIDTH > vp.x - 4.0:
		p.x = near.x - WIDTH - 10.0
	if p.y + h > vp.y - 4.0:
		p.y = vp.y - h - 4.0
	position = Vector2(maxf(p.x, 4.0), maxf(p.y, 4.0))
	move_to_front()


func hide_tip() -> void:
	visible = false
