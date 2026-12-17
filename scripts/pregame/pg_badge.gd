class_name PgBadge
extends Control
## The little gold circle with a check that marks the chosen hair style and colour.

var radius := 13.0


func _init(r := 13.0) -> void:
	radius = r
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(radius * 2.0, radius * 2.0)
	var s := radius * 1.3
	add_child(PregameKit.image("icons/check.png", Rect2(Vector2(radius, radius) - Vector2(s, s) * 0.5, Vector2(s, s)), PregameKit.INK))


func _draw() -> void:
	var c := Vector2(radius, radius)
	draw_circle(c, radius, PregameKit.GOLD)
	draw_arc(c, radius - 0.5, 0, TAU, 32, Color("#c8902a"), 2.0, true)
