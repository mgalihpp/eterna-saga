class_name PgHint
extends Control
## The 18 px line under a field: grey help text, a red line with a mark, or a green one with a check.
## Its place is always reserved, so a hint appearing never moves anything.

var _icon: TextureRect
var _text: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon = PregameKit.image("icons/bang_err.png", Rect2(8, 1, 16, 16))
	_icon.visible = false
	add_child(_icon)
	_text = PregameKit.label("", 14, PregameKit.MUTED, 600)
	_text.position = Vector2(0, -2)
	_text.size = Vector2(400, 20)
	add_child(_text)


## kind: "" (nothing), "muted", "err" or "ok".
func show_hint(kind: String, message: String) -> void:
	_text.text = message if kind != "" else ""
	_icon.visible = kind == "err" or kind == "ok"
	match kind:
		"err":
			_icon.texture = PregameKit.tex("icons/bang_err.png")
			_icon.modulate = Color.WHITE
			_text.add_theme_color_override("font_color", PregameKit.ERR)
		"ok":
			_icon.texture = PregameKit.tex("icons/check.png")
			_icon.modulate = PregameKit.OK
			_text.add_theme_color_override("font_color", PregameKit.OK)
		_:
			_text.add_theme_color_override("font_color", PregameKit.MUTED)
	_text.position.x = 22.0 if _icon.visible else 0.0


func text_now() -> String:
	return _text.text


func kind_now() -> String:
	if _icon.visible:
		return "err" if _icon.texture.resource_path.ends_with("bang_err.png") else "ok"
	return "muted" if _text.text != "" else ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_ENTER_TREE:
		_text.size.x = size.x
