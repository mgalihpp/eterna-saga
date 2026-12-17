class_name PgField
extends LineEdit
## A text field of the pack: ivory frame that turns gold when focused and red on an error, an icon on the left
## and, for passwords, an eye on the right. The frame carries a 4 px glow, so the control is drawn 4 px bigger on every side.

const ICON_TINT := {"normal": Color("#8a6e58"), "focus": Color("#5e3a48"), "error": Color("#b8432e"), "disabled": Color("#b8aa94")}

## "normal" or "error"; a field that is not editable looks disabled.
var state := "normal"
var _icon: TextureRect
var _eye: TextureButton
var _has_icon := false


func setup(icon_name: String, hint_text: String, secret_text := false, max_len := 0) -> PgField:
	placeholder_text = hint_text
	secret = secret_text
	secret_character = "●"
	max_length = max_len
	_has_icon = icon_name != ""
	add_theme_font_override("font", PregameKit.body_font(400))
	add_theme_font_size_override("font_size", 18)
	add_theme_color_override("font_color", PregameKit.TEXT)
	add_theme_color_override("font_placeholder_color", PregameKit.DIS_TEXT)
	add_theme_color_override("font_uneditable_color", PregameKit.DIS_TEXT)
	add_theme_color_override("caret_color", PregameKit.INK)
	add_theme_color_override("selection_color", Color(PregameKit.GOLD, 0.45))
	add_theme_constant_override("caret_width", 2)
	mouse_default_cursor_shape = Control.CURSOR_IBEAM
	if _has_icon:
		_icon = PregameKit.image("icons/%s.png" % icon_name, Rect2(19, 0, 22, 22))
		add_child(_icon)
	if secret_text:
		_eye = TextureButton.new()
		_eye.name = "Eye"
		_eye.texture_normal = PregameKit.tex("icons/eye_off.png")
		_eye.ignore_texture_size = true
		_eye.stretch_mode = TextureButton.STRETCH_SCALE
		_eye.size = Vector2(26, 26)
		_eye.modulate = Color("#7a4e5e")
		_eye.focus_mode = Control.FOCUS_NONE
		_eye.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_eye.pressed.connect(_toggle_eye)
		add_child(_eye)
	focus_entered.connect(_tint)
	focus_exited.connect(_tint)
	apply_state()
	_layout()
	return self


func set_state(new_state: String) -> void:
	state = new_state
	apply_state()


func set_editable_look(on: bool) -> void:
	editable = on
	apply_state()


func apply_state() -> void:
	var normal := PregameKit.box("frames/field_%s.png" % ("error" if state == "error" else "normal"), 20, 4)
	var focus := PregameKit.box("frames/field_%s.png" % ("error" if state == "error" else "focus"), 20, 4)
	var off := PregameKit.box("frames/field_disabled.png", 20, 4)
	for b: StyleBoxTexture in [normal, focus, off]:
		b.content_margin_left = 52.0 if _has_icon else 18.0
		b.content_margin_right = 60.0 if _eye != null else 18.0
		b.content_margin_top = 8.0
		b.content_margin_bottom = 8.0
	add_theme_stylebox_override("normal", normal)
	add_theme_stylebox_override("focus", focus)
	add_theme_stylebox_override("read_only", off)
	_tint()


func _tint() -> void:
	if _icon == null:
		return
	var key := "disabled" if not editable else ("error" if state == "error" else ("focus" if has_focus() else "normal"))
	_icon.modulate = ICON_TINT[key]


func _layout() -> void:
	if _icon != null:
		_icon.position = Vector2(19, (size.y - 22.0) * 0.5)
	if _eye != null:
		_eye.position = Vector2(size.x - 30.0 - 13.0, (size.y - 26.0) * 0.5)


func _toggle_eye() -> void:
	secret = not secret
	_eye.texture_normal = PregameKit.tex("icons/eye_off.png" if secret else "icons/eye.png")


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_ENTER_TREE:
		_layout()
