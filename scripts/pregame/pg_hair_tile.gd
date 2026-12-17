class_name PgHairTile
extends Button
## One hair style of the creation window (188x188): the style on a tile in the current colour, its name below,
## and a gold check when chosen. The thumb is the grey back layer, the body and the grey front layer, recoloured by the hair shader.

var style_id := ""
var selected := false
var _bg: TextureRect
var _back: TextureRect
var _body: TextureRect
var _front: TextureRect
var _label: Label
var _badge: PgBadge


func setup(gender: String, style: String, label_text: String, color: String) -> PgHairTile:
	style_id = style
	name = "Tile_" + style
	custom_minimum_size = Vector2(188, 188)
	size = Vector2(188, 188)
	flat = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_bg = PregameKit.image("frames/tile_normal.png", Rect2(-4, -4, 196, 196))
	add_child(_bg)
	_back = _layer(gender, style + "_back", true)
	_body = _layer(gender, "body", false)
	_front = _layer(gender, style + "_front", true)
	_label = PregameKit.label(label_text, 15, PregameKit.MUTED, 600)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.position = Vector2(0, 158)
	_label.size = Vector2(188, 22)
	add_child(_label)
	_badge = PgBadge.new(14.0)
	_badge.position = Vector2(188.0 - 30.0, 2)
	_badge.visible = false
	add_child(_badge)
	set_color(color)
	mouse_entered.connect(_refresh)
	mouse_exited.connect(_refresh)
	focus_entered.connect(_refresh)
	focus_exited.connect(_refresh)
	_refresh()
	return self


func _layer(gender: String, part: String, hair: bool) -> TextureRect:
	var t := TextureRect.new()
	t.texture = CharacterLook.thumb(gender, part)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = Vector2(19, 6)
	t.size = Vector2(150, 150)
	t.set_meta("hair", hair)
	add_child(t)
	return t


func set_color(color: String) -> void:
	for t: TextureRect in [_back, _front]:
		t.material = CharacterLook.material(color)


func set_selected(on: bool) -> void:
	selected = on
	_refresh()


func _refresh() -> void:
	var hot := is_hovered() or has_focus()
	_bg.texture = PregameKit.tex("frames/tile_%s.png" % ("selected" if selected else ("hover" if hot else "normal")))
	_label.add_theme_color_override("font_color", PregameKit.INK if selected else (PregameKit.PLUM if hot else PregameKit.MUTED))
	_badge.visible = selected
