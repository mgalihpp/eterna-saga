class_name UiKit
## Small builders for the cream-and-brown UI: 9-slice boxes, labels, buttons. All frames and colours come
## from the design page (res://ui/, see UiDB). No new art is made here.

static var _boxes: Dictionary = {}

## Text sizes were drawn for a 1080p window; at 720p-900p the 9-11 px ones are unreadable. Every UI size goes
## through here, which lifts the small ones (9 -> 11, 10 -> 12, 11 -> 13, 12 -> 13, 13 -> 14).
static func fs(n: int) -> int:
	return {9: 11, 10: 12, 11: 13, 12: 13, 13: 14}.get(n, n)


## A StyleBoxTexture of a frame with its design 9-slice margins.
static func box(frame_name: String) -> StyleBoxTexture:
	if not _boxes.has(frame_name):
		var s := StyleBoxTexture.new()
		s.texture = UiDB.frame(frame_name)
		var m: Array = UiDB.margins(frame_name)
		s.texture_margin_left = m[0]
		s.texture_margin_top = m[1]
		s.texture_margin_right = m[2]
		s.texture_margin_bottom = m[3]
		s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		_boxes[frame_name] = s
	return _boxes[frame_name]


## A NinePatchRect of a frame, placed at pos with the given size.
static func nine(parent: Node, frame_name: String, pos: Vector2, size: Vector2) -> NinePatchRect:
	var n := NinePatchRect.new()
	n.texture = UiDB.frame(frame_name)
	var m: Array = UiDB.margins(frame_name)
	n.patch_margin_left = m[0]
	n.patch_margin_top = m[1]
	n.patch_margin_right = m[2]
	n.patch_margin_bottom = m[3]
	n.position = pos
	n.size = size
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(n)
	return n


## A fixed HUD panel: the window frame, the plum title bar with the sun and the title. Not draggable.
static func panel(parent: Node, pos: Vector2, panel_size: Vector2, title: String) -> Control:
	var c := Control.new()
	c.position = pos
	c.size = panel_size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	nine(c, "window", Vector2.ZERO, panel_size)
	if title != "":
		nine(c, "window_header", Vector2.ZERO, Vector2(panel_size.x, 27))
		var sun := TextureRect.new()
		sun.texture = UiDB.frame("sun_title")
		sun.position = Vector2(6, 5)
		sun.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(sun)
		c.set_meta("title", label(c, title, 13, "title", Vector2(24, 3)))
	c.set_meta("fixed", c.get_child_count())
	c.set_meta("full", panel_size)
	return c


static func label(parent: Node, text: String, size := 12, color_name := "text", pos := Vector2.ZERO) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", fs(size))
	l.add_theme_color_override("font_color", UiDB.color(color_name))
	if color_name == "title" or color_name == "header" or color_name == "gold_dk":
		l.add_theme_font_override("font", UiDB.title_font())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## Gives the body text under `root` the calm font (labels and buttons that have no font of their own, so the title
## font stays) and wraps nothing. Cheap: call it again after text was added.
static func calm_text(root: Node) -> void:
	for c in root.find_children("*", "Control", true, false):
		if (c is Label or c is Button) and not c.has_theme_font_override("font"):
			c.add_theme_font_override("font", UiDB.calm_font())


## Dark outline for text drawn over the map (outline 3, #1e1216).
static func outline(l: Label) -> Label:
	l.add_theme_constant_override("outline_size", 3)
	l.add_theme_color_override("font_outline_color", Color.html("#1e1216"))
	return l


## kind: "normal", "primary" (plum, for Terapkan) or "gold".
static func button(parent: Node, text: String, kind := "normal", on_press := Callable()) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE  # Keep the keyboard for the hotbar.
	b.add_theme_font_size_override("font_size", fs(12))
	var base := {"normal": "button_normal", "primary": "button_primary", "gold": "button_gold"}[kind] as String
	b.add_theme_stylebox_override("normal", box(base))
	b.add_theme_stylebox_override("hover", box("button_hover" if kind == "normal" else base))
	b.add_theme_stylebox_override("pressed", box("button_pressed"))
	b.add_theme_stylebox_override("disabled", box("button_disabled"))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var text_color := UiDB.color("title") if kind == "primary" else UiDB.color("text")
	b.add_theme_color_override("font_color", text_color)
	b.add_theme_color_override("font_hover_color", text_color)
	b.add_theme_color_override("font_pressed_color", text_color)
	b.add_theme_color_override("font_disabled_color", UiDB.color("muted"))
	if on_press.is_valid():
		b.pressed.connect(on_press)
	parent.add_child(b)
	return b


## A 15 px icon button from a frame (btn_plus, btn_minus, btn_close ...); the _off frame shows when disabled.
static func tiny_button(parent: Node, frame_name: String, pos: Vector2, on_press := Callable()) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = UiDB.frame(frame_name)
	if ResourceLoader.exists(UiDB.FRAME_PATH % (frame_name + "_off")):
		b.texture_disabled = UiDB.frame(frame_name + "_off")
	b.position = pos
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = b.texture_normal.get_size()
	b.size = b.texture_normal.get_size()
	if on_press.is_valid():
		b.pressed.connect(on_press)
	parent.add_child(b)
	return b


## A greyed copy of a texture draw colour: brightness .82 like the design's disabled slot.
static func dim_color() -> Color:
	return Color(0.82, 0.82, 0.82)


static func format_number(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += "."
		out += s[i]
	return ("-" if n < 0 else "") + out
