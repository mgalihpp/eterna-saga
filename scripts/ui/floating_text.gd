class_name FloatingText
extends Node2D
## Damage number / Miss / EXP popup that floats up and fades out. A `kind` from ui_spec.json
## ("normal", "crit", "skill", "magic", "dot", "heal", "miss", "sp", "taken", "exp") picks size, colours and outline; other popups
## (status words like "Lemah!") use the plain colour. Motion: rise 40 px over 0.8 s, fade over the last
## 0.3 s; a crit pops to 1.3x and settles.

const RISE := 40.0
const LIFE := 0.8
const FADE := 0.3
const POP_SEC := 0.18

var text := ""
var color := Color.WHITE
var size_scale := 1.0
## "" = a plain popup with `color`; else a key of ui_spec.json damage_numbers.
var kind := ""
var _age := 0.0
var _drift_x := 0.0
var _style: Dictionary = {}
var _start := Vector2.ZERO


func style() -> Dictionary:
	return _style


func _ready() -> void:
	z_index = 100
	_start = position
	_drift_x = randf_range(-8.0, 8.0)
	if kind != "":
		_style = UiDB.spec().damage_numbers[kind]
		if kind == "miss":
			text = str(_style.text)
		color = Color.html(str(_style.color))


func _process(delta: float) -> void:
	_age += delta
	var t := minf(_age / LIFE, 1.0)
	position = _start + Vector2(_drift_x * t, -RISE * (1.0 - pow(1.0 - t, 2.0)))
	modulate.a = 1.0 - clampf((_age - (LIFE - FADE)) / FADE, 0.0, 1.0)
	if _age >= LIFE:
		queue_free()
	queue_redraw()


## Scale over time: a crit pops to 1.3x and settles to 1.0.
func pop_scale() -> float:
	var peak := 1.3 if kind == "crit" else (1.18 if kind == "skill" or kind == "magic" else 1.0)
	return lerpf(peak, 1.0, clampf(_age / POP_SEC, 0.0, 1.0))


func _draw() -> void:
	var font: Font = UiDB.title_font() if kind != "" else ThemeDB.fallback_font
	var px := float(_style.size) if kind != "" else 16.0 * size_scale
	var outline_col := Color.html(str(_style.outline)) if kind != "" else Color.BLACK
	var s := pop_scale()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
	var fs := int(px)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := Vector2(-w / 2.0, 0)
	if kind == "crit":
		var burst := Color.html(str(_style.burst))
		burst.a = 0.55 * (1.0 - clampf(_age / 0.3, 0.0, 1.0))
		draw_circle(Vector2(0, -px * 0.35), px * (0.9 + _age * 2.0), burst)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, outline_col)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
