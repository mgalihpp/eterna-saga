class_name PgBanner
extends Control
## The status row: a tinted strip with an icon and one line (err, info or ok). Empty = nothing drawn, the row stays reserved.

const FRAMES := {"err": "frames/banner_err.png", "info": "frames/banner_info.png", "ok": "frames/banner_ok.png"}
const ICONS := {"err": "icons/bang_err.png", "info": "icons/info_info.png", "ok": "icons/info_ok.png"}
const COLORS := {"err": Color("#b8432e"), "info": Color("#3e2a22"), "ok": Color("#3f6f2c")}

var kind := ""
var _panel: Panel
var _icon: TextureRect
var _text: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = Panel.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_panel)
	_icon = PregameKit.image(ICONS.info, Rect2(24, 0, 22, 22))
	add_child(_icon)
	_text = PregameKit.label("", 15, PregameKit.TEXT, 600)
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.clip_text = true
	add_child(_text)
	show_banner("", "")


func show_banner(new_kind: String, message: String) -> void:
	kind = new_kind
	visible = true
	_panel.visible = new_kind != ""
	_icon.visible = new_kind != ""
	_text.text = message if new_kind != "" else ""
	if new_kind != "":
		_panel.add_theme_stylebox_override("panel", PregameKit.box(FRAMES[new_kind], 16))
		_icon.texture = PregameKit.tex(ICONS[new_kind])
		_text.add_theme_color_override("font_color", COLORS[new_kind])
	_layout()


func text_now() -> String:
	return _text.text


func _layout() -> void:
	_icon.position = Vector2(24, (size.y - 22.0) * 0.5)
	_text.position = Vector2(54, 0)
	_text.size = Vector2(maxf(size.x - 54.0 - 16.0, 0.0), size.y)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_ENTER_TREE:
		_layout()
