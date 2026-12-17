class_name AutoChip
extends Control
## The small dark pill above the AUTO dock while auto is on, paused or stopped (spec "status_chip"):
## dot, then the parts of AutoAttack.chip_parts() joined by " · ". Its right edge lines up with the dock.

const HEIGHT := 23.0
const PAD_LEFT := 23.0
const PAD_RIGHT := 11.0
const FONT_SIZE := 10.5

var auto: AutoAttack
var _bg: NinePatchRect
var _border: NinePatchRect
var _dot: TextureRect
var _label: Label
var _text := ""
var _state := ""
var _right := Vector2.ZERO


func _init(a: AutoAttack) -> void:
	auto = a
	name = "AutoChip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m: Array = AutoAttack.spec().status_chip.nine_slice_margins
	_bg = AutoKit.nine(self, "widgets/chip_bg", m, Vector2.ZERO, Vector2(48, HEIGHT))
	_border = AutoKit.nine(self, "widgets/chip_border_on", m, Vector2.ZERO, Vector2(48, HEIGHT))
	_dot = AutoKit.pic(self, "widgets/chip_dot_on", Vector2(8, 6.5), Vector2(10, 10))
	_label = AutoKit.outline(AutoKit.text(self, "", FONT_SIZE, 600, "title", Vector2(PAD_LEFT, 0), Vector2(10, HEIGHT)), 2.2, "#1e1216")
	visible = false


func text() -> String:
	return _text


func refresh() -> void:
	var parts := auto.chip_parts()
	visible = not parts.is_empty()
	if not visible:
		return
	# The spec writes the separator with two spaces each side, but its mockups were laid out as HTML,
	# which folds them into one: one space each side matches the mockups.
	var t := " %s " % String(AutoAttack.spec().status_chip.separator).strip_edges()
	t = t.join(parts)
	if t == _text and auto.state == _state:
		return
	_text = t
	_state = auto.state
	var look := "on" if _state == "on" else _state
	_border.texture = AutoKit.tex("widgets/chip_border_" + look)
	_dot.texture = AutoKit.tex("widgets/chip_dot_" + look)
	_label.text = t
	var w := ceilf(PAD_LEFT + AutoKit.text_width(t, FONT_SIZE, 600) + PAD_RIGHT)
	size = Vector2(w, HEIGHT)
	AutoKit.resize_nine(_bg, size)
	AutoKit.resize_nine(_border, size)
	_label.size = Vector2(w, HEIGHT) * 2.0
	_apply_place()


## Right edge = the dock's right edge, y_above_dock above it.
func place(dock: Control) -> void:
	_right = dock.position + Vector2(dock.size.x, -float(AutoAttack.spec().status_chip.y_above_dock))
	_apply_place()


func _apply_place() -> void:
	position = Vector2(_right.x - size.x, _right.y)
