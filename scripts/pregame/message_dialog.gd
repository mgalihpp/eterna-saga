class_name MessageDialog
extends TitleDialog
## A small modal: a title bar, a bold headline, a body of one or more lines and two buttons.
## `chosen(id)` fires with the id of the button pressed (or "close" for Esc and the X).

signal chosen(id: String)

var headline: Label
var body_label: Label
var buttons: Array[PgButton] = []


## `specs` = [{id, label, style, icon, focus}]. The window grows 22 px per body line past the second.
func _init(window_title := "", headline_text := "", body_text := "", specs := [], extra_lines := 0) -> void:
	var r := PregameKit.rect("message_dialog", "window")
	r.size.y += 22.0 * extra_lines
	r.position.y -= 11.0 * extra_lines
	super(window_title, r.size, true)
	name = "MessageDialog"
	position = r.position
	visible = true
	headline = PregameKit.label(headline_text, 27, PregameKit.INK, 0)
	headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	PregameKit.place_in(headline, Rect2(r.position.x + 32, r.position.y + 78, 536, 30), r)
	body.add_child(headline)
	body_label = PregameKit.label(body_text, 16, PregameKit.PLUM2, 400)
	body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	PregameKit.place_in(body_label, Rect2(r.position.x + 32, r.position.y + 120, 536, 44 + 22.0 * extra_lines), r)
	body.add_child(body_label)
	var bw := (536.0 - 8.0) / maxf(specs.size(), 1)
	var y := r.position.y + r.size.y - 32.0 - 60.0
	for i in specs.size():
		var s: Dictionary = specs[i]
		var b := PgButton.new().setup(str(s.label), str(s.get("style", "normal")), str(s.get("icon", "")), Vector2(bw, 60), 24)
		b.name = str(s.id).capitalize()
		PregameKit.place_in(b, Rect2(r.position.x + 32 + i * (bw + 8.0), y, bw, 60), r)
		b.pressed.connect(func() -> void: chosen.emit(str(s.id)))
		body.add_child(b)
		buttons.append(b)
		if s.get("focus", false):
			default_focus = b
	if default_focus == null and not buttons.is_empty():
		default_focus = buttons[0]
	close_requested.connect(func() -> void: chosen.emit("close"))
