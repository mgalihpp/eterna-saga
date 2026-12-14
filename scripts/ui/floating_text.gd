class_name FloatingText
extends Node2D
## Damage number / Miss / EXP popup that floats up and fades out.

const LIFE := 0.9

var text := ""
var color := Color.WHITE
var size_scale := 1.0
var _age := 0.0
var _drift := Vector2.ZERO


func _ready() -> void:
	_drift = Vector2(randf_range(-15, 15), -45)
	z_index = 100


func _process(delta: float) -> void:
	_age += delta
	position += _drift * delta
	modulate.a = 1.0 - maxf(_age - LIFE * 0.5, 0.0) / (LIFE * 0.5)
	if _age >= LIFE:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var size := int(16 * size_scale)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := Vector2(-w / 2.0, 0)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color.BLACK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
