class_name PgCheck
extends Button
## "Ingat ID akun": the pack's 26 px checkbox (3 px glow pad in the texture) with a label to its right.

var _box: TextureRect
var _label: Label


func setup(label_text: String) -> PgCheck:
	toggle_mode = true
	flat = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = Color(PregameKit.GOLD, 0.0)
	add_theme_stylebox_override("focus", f)
	_box = PregameKit.image("frames/checkbox_off.png", Rect2(-3, -3, 32, 32))
	add_child(_box)
	_label = PregameKit.label(label_text, 16, PregameKit.TEXT, 600)
	_label.position = Vector2(36, 0)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_label)
	toggled.connect(func(_on: bool) -> void: refresh())
	mouse_entered.connect(refresh)
	mouse_exited.connect(refresh)
	focus_entered.connect(refresh)
	focus_exited.connect(refresh)
	_layout()
	refresh()
	return self


func _layout() -> void:
	_box.position = Vector2(-3, (size.y - 26.0) * 0.5 - 3.0)
	_label.size = Vector2(maxf(size.x - 36.0, 0.0), size.y)


func refresh() -> void:
	var hot := is_hovered() or has_focus()
	_box.texture = PregameKit.tex("frames/checkbox_%s%s.png" % ["on" if button_pressed else "off", "_hover" if hot else ""])
	_box.modulate = Color(1, 1, 1, 0.5) if disabled else Color.WHITE


func _notification(what: int) -> void:
	if _box == null:
		return
	if what == NOTIFICATION_DISABLED or what == NOTIFICATION_ENTER_TREE:
		refresh()
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_ENTER_TREE:
		_layout()
