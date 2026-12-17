class_name AutoKit
## Builders for the Auto Serang UI pack (res://ui/auto_attack/). Coordinates are in the 1280x720 design base.
## The pack ships every PNG at @2x: they are drawn at half scale so they stay sharp at 1920x1080, and text
## is set at twice its design size under a half scale, so the design's half-point sizes (10.5, 11.5, 12.5)
## come out exact.

const DIR := "res://ui/auto_attack/"

## The pack was drawn with Fredoka One; the project ships the Fredoka variable font, whose bold is a little
## narrower. Its sizes are raised by this much so titles keep the design's width.
const FREDOKA_SCALE := 1.065

static var _tex: Dictionary = {}
static var _fonts: Dictionary = {}


## A pack texture by its path under frames/ or icons/ ("widgets/checkbox_on"), the @2x copy.
static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		var base := "icons/" if name.begins_with("auto_swords") else "frames/"
		_tex[name] = load(DIR + base + name + "@2x.png")
	return _tex[name]


## Inter at a weight (400 regular, 500 medium, 600 semibold, 700 bold), or "fredoka" (Fredoka One).
static func font(weight: Variant) -> Font:
	if not _fonts.has(weight):
		var fv := FontVariation.new()
		if weight is String and weight == "fredoka":
			fv.base_font = load("res://ui/fonts/Fredoka-Variable.ttf")
			fv.variation_opentype = {2003265652: 700.0}
		else:
			fv.base_font = load("res://ui/fonts/Inter-Variable.ttf")
			fv.variation_opentype = {2003265652: float(weight)}
		_fonts[weight] = fv
	return _fonts[weight]


static func color(c: String) -> Color:
	if c.begins_with("#"):
		return Color.html(c)
	return Color.html(AutoAttack.spec().colors[c])


## A picture at its design size: a pack texture drawn from its @2x copy.
static func pic(parent: Node, name: String, pos: Vector2, size := Vector2.ZERO) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex(name) if name != "" else null
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.position = pos
	t.size = size if size != Vector2.ZERO else t.texture.get_size() / 2.0
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


## A 9-slice of a pack texture; margins are the design (1x) margins [l, t, r, b].
static func nine(parent: Node, name: String, margins: Array, pos: Vector2, size: Vector2) -> NinePatchRect:
	var n := NinePatchRect.new()
	n.texture = tex(name)
	n.patch_margin_left = int(margins[0]) * 2
	n.patch_margin_top = int(margins[1]) * 2
	n.patch_margin_right = int(margins[2]) * 2
	n.patch_margin_bottom = int(margins[3]) * 2
	n.position = pos
	n.size = size * 2.0
	n.scale = Vector2(0.5, 0.5)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(n)
	return n


static func resize_nine(n: NinePatchRect, size: Vector2) -> void:
	n.size = size * 2.0


## A label at a design size (half points allowed). `box` sets the label's design box for alignment; pos is the
## top left of that box. The text is drawn at 2x under a 0.5 scale.
static func text(parent: Node, s: String, size: float, weight: Variant, col: Variant, pos: Vector2, box := Vector2.ZERO, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", px(size, weight))
	l.add_theme_color_override("font_color", col if col is Color else color(str(col)))
	l.add_theme_constant_override("line_spacing", 0)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.scale = Vector2(0.5, 0.5)
	l.position = pos
	if box != Vector2.ZERO:
		l.size = box * 2.0
	parent.add_child(l)
	return l


## Font size of the 2x label for a design size.
static func px(size: float, weight: Variant) -> int:
	return roundi(size * 2.0 * (FREDOKA_SCALE if weight is String and weight == "fredoka" else 1.0))


## Width of a text in design units.
static func text_width(s: String, size: float, weight: Variant) -> float:
	return font(weight).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px(size, weight)).x / 2.0


## Ascent in design units.
static func ascent(size: float, weight: Variant) -> float:
	return font(weight).get_ascent(px(size, weight)) / 2.0


## A design stroke of `width` (half of it outside the glyph) on the 2x label.
static func outline(l: Label, width: float, col: String) -> Label:
	l.add_theme_constant_override("outline_size", roundi(width))
	l.add_theme_color_override("font_outline_color", color(col))
	return l


## A flat rounded rectangle (tags, dots).
static func pill(parent: Node, col: Color, pos: Vector2, size: Vector2, radius: float) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(roundi(radius))
	sb.anti_aliasing = true
	p.add_theme_stylebox_override("panel", sb)
	p.position = pos
	p.size = size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


## A transparent click area.
static func hit(parent: Node, pos: Vector2, size: Vector2, on_click: Callable) -> Control:
	var c := Control.new()
	c.position = pos
	c.size = size
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	c.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and c.get_meta("enabled", true):
			on_click.call()
			c.accept_event())
	parent.add_child(c)
	return c
