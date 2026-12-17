class_name PgSlotCard
extends Button
## One of the five character slots (300x500). Filled: card, platform, the character on it, name, "Job · Lv N" and map; a gold
## ring when hovered or selected, and only the selected one animates. Empty: a dashed card with a plus, "Buat Karakter" and "Slot N kosong".

var slot := 0
var character: Dictionary = {}
var selected := false
var _glow: TextureRect
var _card: TextureRect
var _preview: CharacterPreview
var _empty_hot := false
var _plus: TextureRect


func setup(slot_index: int, c: Dictionary) -> PgSlotCard:
	slot = slot_index
	character = c
	name = "Slot%d" % (slot_index + 1)
	custom_minimum_size = Vector2(300, 500)
	size = Vector2(300, 500)
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled", "hover_pressed", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	if c.is_empty():
		_card = PregameKit.image("frames/slot_empty_normal.png", Rect2(-4, -4, 308, 508))
		add_child(_card)
		var title := PregameKit.label("Buat Karakter", 24, PregameKit.PLUM, 0)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.position = Vector2(0, 280)
		title.size = Vector2(300, 32)
		add_child(title)
		var sub := PregameKit.label("Slot %d kosong" % (slot_index + 1), 15, PregameKit.MUTED, 600)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.position = Vector2(0, 314)
		sub.size = Vector2(300, 22)
		add_child(sub)
		_plus = PregameKit.image("icons/plus.png", Rect2(150 - 18, 219 - 18, 36, 36), PregameKit.LINE2)
		add_child(_plus)
	else:
		_glow = PregameKit.image("frames/slot_glow_selected.png", Rect2(-8, -8, 316, 516))
		_glow.visible = false
		add_child(_glow)
		_card = PregameKit.image("frames/slot_card_normal.png", Rect2(-8, -8, 316, 524))
		add_child(_card)
		add_child(PregameKit.image("frames/platform_small.png", Rect2(150 - 112, 360 - 28, 224, 94)))
		_preview = CharacterPreview.new()
		var foot: Array = PregameKit.spec().rects.charselect.slot_sprite_foot
		_preview.position = Vector2(float(foot[0]), float(foot[1]))
		_preview.scale = Vector2.ONE * PregameKit.spec().rects.charselect.slot_sprite_scale[0]
		_preview.job = str(c.get("job_id", "fledgling"))
		_preview.set_look(str(c.gender), str(c.hair_style), str(c.hair_color))
		_preview.set_playing(false)
		add_child(_preview)
		var nm := PregameKit.label(str(c.name), 27, PregameKit.INK, 0)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.position = Vector2(0, 408)
		nm.size = Vector2(300, 36)
		add_child(nm)
		var job := PregameKit.label("%s · Lv %d" % [c.job, int(c.base_level)], 16, PregameKit.PLUM, 700)
		job.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		job.position = Vector2(0, 446)
		job.size = Vector2(300, 24)
		add_child(job)
		var map := PregameKit.label(str(c.map_name), 14, PregameKit.MUTED, 600)
		map.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		map.position = Vector2(0, 470)
		map.size = Vector2(300, 22)
		add_child(map)
	mouse_entered.connect(_refresh)
	mouse_exited.connect(_refresh)
	_refresh()
	return self


func set_selected(on: bool) -> void:
	selected = on
	if _preview != null:
		_preview.set_playing(on)
	_refresh()


func is_empty() -> bool:
	return character.is_empty()


func _refresh() -> void:
	var hot := is_hovered()
	if character.is_empty():
		_empty_hot = hot or selected
		_card.texture = PregameKit.tex("frames/slot_empty_hover.png" if _empty_hot else "frames/slot_empty_normal.png")
		_plus.modulate = PregameKit.PLUM if _empty_hot else PregameKit.LINE2
		queue_redraw()
		return
	_glow.visible = hot or selected
	_glow.texture = PregameKit.tex("frames/slot_glow_selected.png" if selected else "frames/slot_glow_hover.png")
	_card.texture = PregameKit.tex("frames/slot_card_selected.png" if selected else "frames/slot_card_normal.png")


func _draw() -> void:
	if not character.is_empty():
		return
	var c := Vector2(150, 219)
	var hot := _empty_hot
	draw_circle(c, 41.0, Color("#fff2cf") if hot else Color("#ecdcbc"))
	draw_arc(c, 40.0, 0, TAU, 48, Color("#c8902a") if hot else PregameKit.LINE2, 3.0, true)
