class_name TitleDialog
extends Control
## A window of the main menu: the plum-headed frame (frames/window.png), a title and an optional X.
## `body` is the area under the header. Opened and closed by TitleScreen, which scales and centres it.

signal close_requested

const DIR := "res://ui/title/"
const HEADER := 52.0
const CREAM := Color("#fff4dc")
const INK := Color("#3e2a22")
const MUTED := Color("#8a6e58")
const PLUM := Color("#5e3a48")

var body := Control.new()
## The button that takes focus when the window opens.
var default_focus: Control
var _close: TextureButton


func _init(window_title: String, window_size: Vector2, with_x := false) -> void:
	name = "Dialog"
	size = window_size
	custom_minimum_size = window_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var frame := Panel.new()
	frame.name = "Frame"
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxTexture.new()
	box.texture = load(DIR + "frames/window.png")
	box.texture_margin_left = 60
	box.texture_margin_top = 80
	box.texture_margin_right = 36
	box.texture_margin_bottom = 40
	box.expand_margin_left = 16
	box.expand_margin_top = 16
	box.expand_margin_right = 16
	box.expand_margin_bottom = 24
	frame.add_theme_stylebox_override("panel", box)
	add_child(frame)
	var t := Label.new()
	t.name = "Title"
	t.text = window_title
	t.position = Vector2(46, 0)
	t.size = Vector2(window_size.x - 110.0, HEADER)
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", UiDB.title_font())
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", CREAM)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)
	body.name = "Body"
	body.position = Vector2(0, HEADER)
	body.size = Vector2(window_size.x, window_size.y - HEADER)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	if with_x:
		_close = TextureButton.new()
		_close.name = "CloseX"
		_close.texture_normal = load(DIR + "frames/btn_close_normal.png")
		_close.texture_hover = load(DIR + "frames/btn_close_hover.png")
		_close.texture_pressed = load(DIR + "frames/btn_close_pressed.png")
		_close.position = Vector2(window_size.x - 50.0, 4)
		_close.focus_mode = Control.FOCUS_NONE
		_close.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_close.pressed.connect(close_requested.emit)
		add_child(_close)


## Centred text lines of the body: `y` is the centre of the line.
func line(text: String, y: float, font_size: int, color: Color, title_font := false, width := -1.0) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if title_font:
		l.add_theme_font_override("font", UiDB.title_font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	var w := size.x - 80.0 if width < 0.0 else width
	l.size = Vector2(w, 52)
	l.position = Vector2((size.x - w) * 0.5, y - 26.0 - HEADER)
	body.add_child(l)
	return l


## Two buttons side by side, centred at the foot of the window.
func button_row(specs: Array, button_size: Vector2, y: float) -> Array[TitleButton]:
	var out: Array[TitleButton] = []
	var gap := 24.0
	var total := specs.size() * button_size.x + (specs.size() - 1) * gap
	var x := (size.x - total) * 0.5
	for spec: Dictionary in specs:
		var b := TitleButton.new()
		b.name = str(spec.id).capitalize()
		b.setup(str(spec.label), str(spec.style), "", button_size, 0.0)
		b.position = Vector2(x, y - HEADER)
		x += button_size.x + gap
		body.add_child(b)
		out.append(b)
		if spec.get("focus", false):
			default_focus = b
	return out
