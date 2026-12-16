class_name UiBar
extends Control
## A bar of the design page: the bar_frame with a 9-slice fill sized to value / max_value and the text on top.
## For HP the fill turns yellow below 50% and red below 25% (ui_spec hp_color_rule).

var value := 0.0
var max_value := 1.0
var fill := "bar_fill_hp"
var text := ""
var text_size := UiKit.fs(11)
var hp_colors := false
var centered_text := true


func _init(fill_name := "bar_fill_hp", bar_size := Vector2(200, 13)) -> void:
	fill = fill_name
	hp_colors = fill_name == "bar_fill_hp"
	custom_minimum_size = bar_size
	size = bar_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_values(v: float, m: float, t := "") -> void:
	if v != value or m != max_value or t != text:
		value = v
		max_value = maxf(m, 1.0)
		text = t
		queue_redraw()


func fraction() -> float:
	return clampf(value / max_value, 0.0, 1.0)


func fill_name() -> String:
	if not hp_colors:
		return fill
	var f := fraction()
	if f >= 0.5:
		return "bar_fill_hp"
	return "bar_fill_hp_mid" if f >= 0.25 else "bar_fill_hp_low"


func _draw() -> void:
	draw_style_box(UiKit.box("bar_frame"), Rect2(Vector2.ZERO, size))
	var inner := Rect2(Vector2(1.5, 1.5), size - Vector2(3, 3))
	var w := inner.size.x * fraction()
	if w > 0.0:
		draw_style_box(UiKit.box(fill_name()), Rect2(inner.position, Vector2(maxf(w, 6.0), inner.size.y)))
	if text != "":
		var font := UiDB.title_font()
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
		var p := Vector2((size.x - tw) / 2.0 if centered_text else 4.0, size.y / 2.0 + text_size * 0.36)
		draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, 3, Color.html("#1e1216"))
		draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, UiDB.color("title"))
