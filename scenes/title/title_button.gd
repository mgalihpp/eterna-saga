class_name TitleButton
extends Button
## A button of the main menu: 9-slice face (normal / hover / pressed / disabled, gold or red), an icon on
## the left and an optional second line. Hover and keyboard focus look the same (focus uses the hover face).
## Sizes are design units of main_menu_spec.json (1920x1080); the title screen scales the whole group.

const DIR := "res://ui/title/"
const TEXT := {"normal": "#3e2a22", "hover": "#5e3a48", "primary": "#4a2a1a", "danger": "#fff4dc", "disabled": "#a8977f"}
const SUB := "#8a6e58"
const SUB_DISABLED := "#a8977f"
## The face drops onto its lip when pressed or disabled, so the label moves down with it.
const LIP := 5.0
const HOVER_SCALE := 1.02
const HOVER_TIME := 0.08

## "normal", "primary" (gold) or "danger" (red).
var kind := "normal"
var icon_name := ""
var sub_text := ""
var _icon: TextureRect
var _sub: Label
var _deco: Control
var _icon_path := ""
var _tween: Tween
var _left := 72.0


## `left` is the space before the label: 72 on the menu (icon sits at x 42), 0 where the label is centred.
func setup(label: String, button_kind := "normal", icon := "", size_px := Vector2(404, 68), left := 72.0) -> void:
	text = label
	kind = button_kind
	icon_name = icon
	custom_minimum_size = size_px
	size = size_px
	alignment = HORIZONTAL_ALIGNMENT_LEFT if left > 0.0 else HORIZONTAL_ALIGNMENT_CENTER
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_text = false
	add_theme_font_override("font", UiDB.title_font())
	add_theme_font_size_override("font_size", 26)
	_deco = Control.new()
	_deco.name = "Deco"
	_deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_deco)
	if icon != "":
		_icon = TextureRect.new()
		_icon.name = "Icon"
		_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_icon.size = Vector2(34, 34)
		_icon.position = Vector2(25, (size_px.y - LIP - 34.0) * 0.5)
		_deco.add_child(_icon)
	_sub = Label.new()
	_sub.name = "Sub"
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub.add_theme_font_size_override("font_size", 15)
	_sub.position = Vector2(left, 36)
	_sub.size = Vector2(size_px.x - left - 16.0, 20)
	_sub.clip_text = true
	_sub.visible = false
	_deco.add_child(_sub)
	resized.connect(func() -> void: pivot_offset = size * 0.5)
	pivot_offset = size * 0.5
	focus_entered.connect(_scale_to.bind(HOVER_SCALE))
	focus_exited.connect(_scale_to.bind(1.0))
	mouse_entered.connect(_hover)
	gui_input.connect(_input_while_disabled)
	_left = left
	refresh()



## Rebuilds faces, colours, icon and sub line. Call it after changing kind, sub_text or disabled.
func refresh() -> void:
	var has_sub := sub_text != ""
	for state in ["normal", "hover", "pressed", "disabled"]:
		var box := face(kind, state, _left)
		if has_sub:
			box.content_margin_bottom = 19.0
		add_theme_stylebox_override(state, box)
		if state == "hover":
			add_theme_stylebox_override("focus", box)
	add_theme_stylebox_override("hover_pressed", face(kind, "pressed", _left))
	var base := Color.html(TEXT.normal if kind == "normal" else TEXT[kind])
	var hov := Color.html(TEXT.hover if kind == "normal" else TEXT[kind])
	add_theme_color_override("font_color", base)
	add_theme_color_override("font_hover_color", hov)
	add_theme_color_override("font_pressed_color", hov)
	add_theme_color_override("font_hover_pressed_color", hov)
	add_theme_color_override("font_focus_color", hov)
	add_theme_color_override("font_disabled_color", Color.html(TEXT.disabled))
	focus_mode = Control.FOCUS_NONE if disabled else Control.FOCUS_ALL
	if _sub != null:
		_sub.visible = has_sub
		_sub.text = sub_text
		_sub.add_theme_color_override("font_color", Color.html(SUB_DISABLED if disabled else SUB))
	_sync()


## The face of one state; texture margins 24/24/24/28 and 8 px of glow room, as in the spec.
static func face(button_kind: String, state: String, left: float) -> StyleBoxTexture:
	var prefix := "btn_" if button_kind == "normal" else "btn_%s_" % button_kind
	var box := StyleBoxTexture.new()
	box.texture = load(DIR + "frames/%s%s.png" % [prefix, state])
	box.texture_margin_left = 24
	box.texture_margin_top = 24
	box.texture_margin_right = 24
	box.texture_margin_bottom = 28
	box.expand_margin_left = 8
	box.expand_margin_top = 8
	box.expand_margin_right = 8
	box.expand_margin_bottom = 8
	box.content_margin_left = left
	box.content_margin_right = 12.0
	box.content_margin_bottom = 0.0
	box.content_margin_top = LIP if state == "pressed" or state == "disabled" else 0.0
	return box


func set_enabled(on: bool) -> void:
	disabled = not on
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAW:
		_sync()
	elif what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_ENTER_TREE:
		_sync()


## Icon variant and the drop onto the lip follow the state the button is drawn in.
func _sync() -> void:
	if _deco == null:
		return
	var dropped := disabled or get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED
	var y := LIP if dropped else 0.0
	if not is_equal_approx(_deco.position.y, y):
		_deco.position.y = y
	if _icon != null:
		var variant := "_disabled" if disabled else ("" if kind == "normal" else "_" + kind)
		var path := DIR + "icons/icon_%s%s.png" % [icon_name, variant]
		if path != _icon_path:
			_icon_path = path
			_icon.texture = load(path)


func _hover() -> void:
	if not disabled and is_visible_in_tree():
		grab_focus()


func _scale_to(target: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "scale", Vector2.ONE * target, HOVER_TIME)


## A click on a disabled button is answered with the error sound.
func _input_while_disabled(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if disabled and mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		AudioManager.ui("ui_error")
