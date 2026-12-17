class_name PregameKit
## Shared bits of the pre-game screens: colours, fonts, the spec's rects (res://ui/pregame/pregame_spec.json, 1920x1080
## design units) and small builders for labels and 9-slice frames. Everything is laid out at the spec's rects,
## so no screen shifts when a hint, banner or busy state changes.

const DIR := "res://ui/pregame/"
const DESIGN := Vector2(1920, 1080)
const INK := Color("#2e1a24")
const PLUM := Color("#5e3a48")
const PLUM2 := Color("#7a4e5e")
const GOLD := Color("#f2c14e")
const CREAM := Color("#fff4dc")
const TEXT := Color("#3e2a22")
const MUTED := Color("#8a6e58")
const DIS_TEXT := Color("#a8977f")
const ERR := Color("#b8432e")
const OK := Color("#4f8a3a")
const INFO := Color("#9a6a1a")
const LINE2 := Color("#a07c5a")
const HEADER := 52.0

static var _spec: Dictionary = {}
static var _fonts: Dictionary = {}


static func spec() -> Dictionary:
	if _spec.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "pregame_spec.json"))
		_spec = d if d is Dictionary else {}
	return _spec


## [x, y, w, h] of `group.key` in the spec as a Rect2 (design units).
static func rect(group: String, key: String) -> Rect2:
	var a: Array = spec().rects[group][key]
	return Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))


static func tex(path: String) -> Texture2D:
	return load(DIR + path)


static func title_font() -> Font:
	return UiDB.title_font()


## Inter at weight 400 (regular), 600 (semi bold) or 700 (bold).
static func body_font(weight := 600) -> Font:
	if not _fonts.has(weight):
		var fv := FontVariation.new()
		fv.base_font = load("res://ui/fonts/Inter-Variable.ttf")
		fv.variation_opentype = {2003265652: float(weight)}
		_fonts[weight] = fv
	return _fonts[weight]


## A label that never intercepts the mouse. `weight` 0 = the title font (Fredoka).
static func label(text: String, size_px: int, color: Color, weight := 600) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", title_font() if weight == 0 else body_font(weight))
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	return l


static func outlined(l: Label, outline_px: int) -> Label:
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", outline_px)
	return l


static func image(path: String, rect_px: Rect2, tint := Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = rect_px.position
	t.size = rect_px.size
	t.modulate = tint
	return t


## A 9-slice frame of the pack. `margin` is the slice, `expand` the glow pad the texture carries around the control.
static func box(path: String, margin: int, expand := 0) -> StyleBoxTexture:
	var b := StyleBoxTexture.new()
	b.texture = tex(path)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		b.set_texture_margin(side, margin)
		b.set_expand_margin(side, expand)
	return b


static func place(c: Control, r: Rect2) -> void:
	c.position = r.position
	c.size = r.size
	c.custom_minimum_size = r.size


## Same, but relative to the body of a window whose rect (screen space) is `win`.
static func place_in(c: Control, r: Rect2, win: Rect2) -> void:
	place(c, Rect2(r.position - win.position - Vector2(0, HEADER), r.size))


## A panel of the pack (card_panel / card_panel_plain): the content starts 8 px inside the texture.
static func card(rect_px: Rect2, studs := true) -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b := StyleBoxTexture.new()
	b.texture = tex("frames/card_panel.png" if studs else "frames/card_panel_plain.png")
	b.texture_margin_left = 34
	b.texture_margin_top = 34
	b.texture_margin_right = 34
	b.texture_margin_bottom = 42
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		b.set_expand_margin(side, 8)
	p.add_theme_stylebox_override("panel", b)
	place(p, rect_px)
	return p
