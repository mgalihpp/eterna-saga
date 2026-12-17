class_name UiKit
## Small builders for the cream-and-brown UI: 9-slice boxes, labels, buttons. All frames and colours come
## from the design page (res://ui/, see UiDB). No new art is made here.

static var _boxes: Dictionary = {}

## One spacing scale for every window (design px at 1280x720, drawn x1.5 at 1080p): gaps between controls,
## the window padding (UiWindow.PAD), and the standard heights of a tab, button and row.
const GAP_XS := 4.0
const GAP := 8.0
const PAD := 12.0
const TAB_H := 26.0
const BTN_H := 28.0
const ROW := 34.0
## Side padding inside a tab or button frame around its text.
const TAB_SIDES := 28.0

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
		if frame_name.begins_with("button_"):
			# The 8 px frame corners would make every button at least 33 tall, so a button sized BTN_H (28) grew
			# by itself and ran into the one below. Text only needs 4 px above and below.
			s.content_margin_top = 4.0
			s.content_margin_bottom = 4.0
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


## Dark outline for text drawn over the map (outline 3, #1e1216).
static func outline(l: Label) -> Label:
	l.add_theme_constant_override("outline_size", 3)
	l.add_theme_color_override("font_outline_color", Color.html("#1e1216"))
	return l


## Every state a Button draws its text in. A key left out falls back to the default theme's near-white, which
## vanishes on the cream frames (the hover-turns-white bug), so all of them are always set together.
const TEXT_KEYS := ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]

## Frame tints for the button states: a warm glow under the mouse, darker when held. Plum and gold get brighter
## or darker copies of their own frame so they keep their colour.
const HOVER_GLOW := Color(1.0, 0.94, 0.8)
const BRIGHTER := Color(1.25, 1.22, 1.22)
const DARKER := Color(0.8, 0.8, 0.8)


## A frame's StyleBoxTexture drawn with a tint (cached per frame and tint).
static func tinted(frame_name: String, tint: Color) -> StyleBoxTexture:
	var key := "%s@%s" % [frame_name, tint.to_html()]
	if not _boxes.has(key):
		var s := box(frame_name).duplicate() as StyleBoxTexture
		s.modulate_color = tint
		_boxes[key] = s
	return _boxes[key]


## The same text colour in every state; disabled text is muted.
static func text_colors(c: Control, col: Color, disabled := UiDB.color("muted")) -> void:
	for k: String in TEXT_KEYS:
		c.add_theme_color_override(k, col)
	c.add_theme_color_override("font_disabled_color", disabled)


## Styleboxes for normal, hover, pressed (also while hovered) and disabled; focus draws nothing.
static func states(b: Control, normal: StyleBox, hover: StyleBox, pressed: StyleBox, disabled: StyleBox) -> void:
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## kind: "normal", "primary" (plum, for Terapkan) or "gold".
static func button(parent: Node, text: String, kind := "normal", on_press := Callable()) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", fs(12))
	style_button(b, kind)
	if on_press.is_valid():
		b.pressed.connect(on_press)
	parent.add_child(b)
	return b


static func style_button(b: Button, kind := "normal") -> void:
	b.focus_mode = Control.FOCUS_NONE  # Keep the keyboard for the hotbar.
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var off := box("button_disabled")
	match kind:
		"primary":
			states(b, box("button_primary"), tinted("button_primary", BRIGHTER), tinted("button_primary", DARKER), off)
			text_colors(b, UiDB.color("title"))
		"gold":
			states(b, box("button_gold"), tinted("button_gold", Color(1.1, 1.08, 1.08)), tinted("button_gold", Color(0.86, 0.86, 0.86)), off)
			text_colors(b, UiDB.color("text"))
		_:
			states(b, box("button_normal"), tinted("button_hover", HOVER_GLOW), box("button_pressed"), off)
			text_colors(b, UiDB.color("text"))


## The UI font (Inter, letter-spaced) at bold weight: the active tab's label.
static var _tab_bold: Font

static func tab_bold_font() -> Font:
	if _tab_bold == null:
		var fv := (load("res://ui/fonts/ui_font.tres") as FontVariation).duplicate() as FontVariation
		fv.variation_opentype = {2003265652: 760.0}  # "wght"
		_tab_bold = fv
	return _tab_bold


## A window tab. Active: the light tab, bold, with a gold underline. Inactive: the tan tab that glows under the
## mouse. Text is the dark ink in every state, so it reads on both.
static func tab(parent: Node, text: String, on_press := Callable()) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", fs(12))
	text_colors(b, UiDB.color("text"))
	var accent := ColorRect.new()
	accent.name = "TabAccent"
	accent.color = UiDB.color("gold_dk")
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	accent.anchor_top = 1.0
	accent.anchor_right = 1.0
	accent.anchor_bottom = 1.0
	accent.offset_left = 8.0
	accent.offset_right = -8.0
	accent.offset_top = -5.0
	accent.offset_bottom = -2.0
	b.add_child(accent)
	set_tab_active(b, false)
	if on_press.is_valid():
		b.pressed.connect(on_press)
	parent.add_child(b)
	return b


## Width a tab needs for its text in the bold (active) font, its lock icon and the frame's side padding, so the
## tab keeps one width whether it is active or not.
static func tab_width(b: Button) -> float:
	var w := tab_bold_font().get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x + TAB_SIDES
	if b.icon != null:
		w += b.icon.get_width() + GAP_XS
	return ceilf(w)


## Lays a row of tabs out from `pos`, GAP_XS apart, each as wide as its text needs (or `fill` wide when the row
## should span a width evenly). Returns the x where the row ends.
static func layout_tabs(tabs: Array, pos: Vector2, fill := 0.0) -> float:
	var x := pos.x
	var even := (fill - GAP_XS * (tabs.size() - 1)) / tabs.size() if fill > 0.0 else 0.0
	for b: Button in tabs:
		var w := maxf(even, tab_width(b)) if fill > 0.0 else tab_width(b)
		b.position = Vector2(x, pos.y)
		b.size = Vector2(w, TAB_H)
		x += w + GAP_XS
	return x - GAP_XS


static func set_tab_active(b: Button, active: bool) -> void:
	b.set_meta("tab_active", active)
	var on := box("tab_active")
	if active:
		states(b, on, on, on, on)
		b.add_theme_font_override("font", tab_bold_font())
	else:
		states(b, box("tab_inactive"), tinted("tab_active", HOVER_GLOW), on, box("tab_inactive"))
		b.remove_theme_font_override("font")
	(b.get_node("TabAccent") as CanvasItem).visible = active


## A clickable list row lights up under the mouse (its labels keep their dark ink) and shows the hand.
static func hover_row(row: Control) -> void:
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var band := ColorRect.new()
	band.name = "HoverBand"
	band.color = Color(UiDB.color("panel_hi"), 0.85)
	band.set_anchors_preset(Control.PRESET_FULL_RECT)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.visible = false
	row.add_child(band)
	row.move_child(band, 0)
	row.mouse_entered.connect(func() -> void: band.visible = true)
	row.mouse_exited.connect(func() -> void: band.visible = false)


## A check box in dark ink (the default theme draws its label white).
static func check_box(parent: Node, text: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	c.add_theme_font_size_override("font_size", fs(11))
	var glow := StyleBoxFlat.new()
	glow.bg_color = Color(UiDB.color("gold"), 0.35)
	glow.set_corner_radius_all(4)
	var none := StyleBoxEmpty.new()
	states(c, none, glow, none, none)
	c.add_theme_stylebox_override("hover_pressed", glow)
	text_colors(c, UiDB.color("text"))
	for k in ["checkbox_checked_color", "checkbox_unchecked_color"]:
		c.add_theme_color_override(k, UiDB.color("text"))
	parent.add_child(c)
	return c


## A drop-down drawn like a normal button, with the design's down arrow and a cream list.
static func option_button(parent: Node) -> OptionButton:
	var o := OptionButton.new()
	o.add_theme_font_size_override("font_size", fs(12))
	style_button(o)
	o.add_theme_icon_override("arrow", UiDB.frame("skill_arrow_down"))
	o.add_theme_color_override("modulate_arrow", UiDB.color("text"))
	var pm := o.get_popup()
	var panel := StyleBoxFlat.new()
	panel.bg_color = UiDB.color("panel_hi")
	panel.border_color = UiDB.color("line2")
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(4)
	panel.set_content_margin_all(4)
	var hi := StyleBoxFlat.new()
	hi.bg_color = Color(UiDB.color("gold"), 0.55)
	hi.set_corner_radius_all(3)
	pm.add_theme_stylebox_override("panel", panel)
	pm.add_theme_stylebox_override("hover", hi)
	pm.add_theme_font_size_override("font_size", fs(12))
	for k in ["font_color", "font_hover_color", "font_accelerator_color", "font_separator_color"]:
		pm.add_theme_color_override(k, UiDB.color("text"))
	pm.add_theme_color_override("font_disabled_color", UiDB.color("muted"))
	parent.add_child(o)
	return o


## A number field on the inset frame in dark ink.
static func style_spin(s: SpinBox) -> void:
	style_line_edit(s.get_line_edit())
	for dir in ["up", "down"]:
		s.add_theme_color_override(dir + "_icon_modulate", UiDB.color("text"))
		s.add_theme_color_override(dir + "_hover_icon_modulate", UiDB.color("gold_dk"))
		s.add_theme_color_override(dir + "_pressed_icon_modulate", UiDB.color("header"))
		s.add_theme_color_override(dir + "_disabled_icon_modulate", UiDB.color("line2"))


## A text field on the inset frame in dark ink, with a muted placeholder (the default theme draws it dark grey).
static func style_line_edit(le: LineEdit) -> void:
	le.add_theme_color_override("font_placeholder_color", UiDB.color("muted"))
	for st in ["normal", "focus", "read_only"]:
		le.add_theme_stylebox_override(st, box("inset"))
	le.add_theme_color_override("font_color", UiDB.color("text"))
	le.add_theme_color_override("font_uneditable_color", UiDB.color("muted"))
	le.add_theme_color_override("caret_color", UiDB.color("text"))
	le.add_theme_color_override("selection_color", Color(UiDB.color("gold"), 0.5))
	le.add_theme_color_override("font_selected_color", UiDB.color("text"))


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
