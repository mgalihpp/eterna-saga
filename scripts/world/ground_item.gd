class_name GroundItem
extends Node2D
## An item lying on a tile after a monster drop. Drawn as a colored box.
## Click it to walk over and pick it up. Disappears after LIFETIME seconds.

const LIFETIME := 60.0

var map: MovementMap
var item_id := ""
var amount := 1
var cell := Vector2i.ZERO
var _age := 0.0


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	# Blink during the last 5 seconds so the player knows it is about to vanish.
	visible = _age < LIFETIME - 5.0 or fmod(_age, 0.4) < 0.25
	queue_redraw()


func _draw() -> void:
	var data := ItemDB.get_item(item_id)
	var pop := maxf(0.0, 1.0 - _age * 4.0) * 10.0  # Small hop when it lands.
	draw_rect(Rect2(-6, -8 - pop, 12, 12), data.color)
	draw_rect(Rect2(-6, -8 - pop, 12, 12), Color.BLACK, false, 1.5)
	if map != null and map.hover_cell == cell:
		var font := ThemeDB.fallback_font
		var label: String = data.name + ("" if amount == 1 else " x%d" % amount)
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string_outline(font, Vector2(-w / 2.0, -14), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color.BLACK)
		draw_string(font, Vector2(-w / 2.0, -14), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
