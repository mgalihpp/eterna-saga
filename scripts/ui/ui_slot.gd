class_name UiSlot
extends Control
## One 40x40 slot of the design page: frame, 34 px icon, count, hotkey, rarity border, hover/selected/
## casting overlays and the clockwise cooldown sweep. Used by the bag, equipment, hotbar and shop.
## Drag and drop: set `drag_data` (returns a Dictionary or null) and `drop_cb` (gets the dropped data).

signal pressed(button: int, double: bool)
signal hovered(slot: UiSlot)
signal unhovered(slot: UiSlot)

const SIZE := 40.0
const RARITY_FRAMES := ["", "rarity_good", "rarity_rare", "rarity_card"]

var icon: Texture2D
var qty := 0
var show_qty := false
var key_text := ""
var rarity := 0
var refine := 0
var equipped := false
var selected := false
var casting := false
var dimmed := false
var no_sp := false
## Seconds left on the cooldown and the fraction of the whole (0 = ready).
var cooldown_left := 0.0
var cooldown_frac := 0.0
var drag_data := Callable()
var drop_cb := Callable()
var can_drop_cb := Callable()
## What the owner stores here: an item id, skill id or equipment slot name.
var ref := ""
var _hover := false


func _init(slot_size := SIZE) -> void:
	custom_minimum_size = Vector2(slot_size, slot_size)
	size = Vector2(slot_size, slot_size)
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_icon(t: Texture2D) -> void:
	if t != icon:
		icon = t
		queue_redraw()


func is_hovered() -> bool:
	return _hover


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER:
		_hover = true
		hovered.emit(self)
		queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_hover = false
		unhovered.emit(self)
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed:
		AudioManager.ui("ui_click")
		pressed.emit(mb.button_index, mb.double_click)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_style_box(UiKit.box("slot"), r)
	if selected:
		draw_style_box(UiKit.box("slot_selected"), Rect2(Vector2(-3, -3), size + Vector2(6, 6)))
	elif casting:
		draw_style_box(UiKit.box("slot_casting"), Rect2(Vector2(-3, -3), size + Vector2(6, 6)))
	elif _hover:
		draw_style_box(UiKit.box("slot_hover"), Rect2(Vector2(-3, -3), size + Vector2(6, 6)))
	if icon != null:
		var inner := Rect2(Vector2(3, 3), size - Vector2(6, 6))
		draw_texture_rect(icon, inner, false, UiKit.dim_color() if dimmed else Color.WHITE)
		if dimmed:
			draw_rect(inner, Color(0.227, 0.165, 0.165, 0.35))
	if no_sp:
		draw_rect(Rect2(Vector2(3, 3), size - Vector2(6, 6)), Color(0.118, 0.235, 0.541, 0.45))
	if rarity > 0 and rarity < RARITY_FRAMES.size():
		draw_style_box(UiKit.box(RARITY_FRAMES[rarity]), r)
	if cooldown_frac > 0.0:
		_draw_cooldown()
	var font := UiDB.title_font()
	if key_text != "":
		draw_string_outline(font, Vector2(3.5, 11), key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(10), 3, Color.html("#1e1216"))
		draw_string(font, Vector2(3.5, 11), key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(10), UiDB.color("title"))
	if refine > 0:
		draw_string(font, Vector2(3, 11), "+%d" % refine, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(10), Color.html("#ffe08a"))
	if equipped:
		draw_string(font, Vector2(4, size.y - 4), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(11), Color.html("#7ee060"))
	if show_qty or qty > 1:
		var t := str(qty)
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(11)).x
		var p := Vector2(size.x - 3.0 - w, size.y - 4.0)
		draw_string_outline(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(11), 3, Color.html("#1e1216"))
		draw_string(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(11), UiDB.color("title"))


## Remaining fraction swept clockwise from 12 o'clock (#140c14 at 62%), the seconds in the middle.
func _draw_cooldown() -> void:
	var center := size / 2.0
	var radius := size.x * 0.75
	var pts := PackedVector2Array([center])
	var steps := 36
	var end_angle := -PI / 2.0 + TAU * cooldown_frac
	for i in steps + 1:
		var a := -PI / 2.0 + (end_angle + PI / 2.0) * float(i) / steps
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	var clip := Rect2(Vector2(3, 3), size - Vector2(6, 6))
	var poly := Geometry2D.intersect_polygons(pts, PackedVector2Array([clip.position, Vector2(clip.end.x, clip.position.y), clip.end, Vector2(clip.position.x, clip.end.y)]))
	for p in poly:
		draw_colored_polygon(p, Color(0.078, 0.047, 0.078, 0.62))
	var text := "%.1f" % cooldown_left if cooldown_left < 10.0 else str(ceili(cooldown_left))
	var font := UiDB.title_font()
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var p := Vector2((size.x - w) / 2.0, size.y / 2.0 + 5.0)
	draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, Color.html("#1e1216"))
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiDB.color("title"))


func _get_drag_data(_at: Vector2) -> Variant:
	if not drag_data.is_valid():
		return null
	var data: Variant = drag_data.call(self)
	if data == null:
		return null
	var pic := TextureRect.new()
	pic.texture = icon
	pic.custom_minimum_size = Vector2(34, 34)
	pic.size = Vector2(34, 34)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.modulate = Color(1, 1, 1, 0.85)
	var holder := Control.new()
	holder.add_child(pic)
	pic.position = Vector2(-17, -17)
	set_drag_preview(holder)
	return data


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return can_drop_cb.is_valid() and bool(can_drop_cb.call(self, data))


func _drop_data(_at: Vector2, data: Variant) -> void:
	if drop_cb.is_valid():
		drop_cb.call(self, data)
