class_name AutoTip
extends Control
## Hover tooltip of the AUTO dock (spec dock_button.tooltip, ui_spec tooltip style): title, the two click
## hints, a divider and Target / Jangkauan / Skill with the current values. Stopped adds the reason,
## disabled says auto is not allowed here.

const WIDTH := 232.0
const PAD := 11.0

var auto: AutoAttack
var _bg: NinePatchRect
var _sun: TextureRect
var _rows: Control


func _init(a: AutoAttack) -> void:
	auto = a
	name = "AutoTip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	visible = false
	_bg = UiKit.nine(self, "tooltip", Vector2.ZERO, Vector2(WIDTH, 60))
	_sun = TextureRect.new()
	_sun.texture = UiDB.frame("sun_title")
	_sun.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sun.stretch_mode = TextureRect.STRETCH_SCALE
	_sun.size = Vector2(9, 9)
	_sun.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sun)
	_rows = Control.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rows)


## Values of the kv rows: Target, Jangkauan, Skill.
func values() -> Array[String]:
	return [str(auto.settings.target_mode), auto.range_label(), "Set hotbar %d" % int(auto.settings.skill_set)]


func _build() -> float:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var t: Dictionary = AutoAttack.spec().dock_button.tooltip
	var y := 8.0
	AutoKit.text(_rows, str(t.title), 14, "fredoka", "gold", Vector2(PAD, y), Vector2(WIDTH - PAD * 2.0, 18))
	y += 20.0
	var lines: Array = t.lines
	if auto.state == "disabled":
		lines = [str(AutoAttack.spec().dock_button.states.disabled).get_slice("\"", 1)]
	for line: String in lines:
		AutoKit.text(_rows, line, 11, 500, "tip_text", Vector2(PAD, y), Vector2(WIDTH - PAD * 2.0, 15))
		y += 16.0
	if auto.state == "stopped":
		AutoKit.text(_rows, auto.reason, 11, 600, "#ff8a6a", Vector2(PAD, y), Vector2(WIDTH - PAD * 2.0, 15))
		y += 16.0
	y += 4.0
	var line := ColorRect.new()
	line.color = Color(AutoKit.color("gold_dk"), 0.8)
	line.position = Vector2(PAD, y)
	line.size = Vector2(WIDTH - PAD * 2.0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_child(line)
	y += 6.0
	var vals := values()
	var keys: Array = t.kv
	for i in keys.size():
		AutoKit.text(_rows, str(keys[i]), 11, 500, "tip_muted", Vector2(PAD, y), Vector2(WIDTH - PAD * 2.0, 16))
		AutoKit.text(_rows, vals[i], 11, 700, "tip_text", Vector2(PAD, y), Vector2(WIDTH - PAD * 2.0, 16), HORIZONTAL_ALIGNMENT_RIGHT)
		y += 16.0
	return y + 8.0


## Shows the tooltip above the dock, its right edge a little right of the dock.
func show_for(dock: Control) -> void:
	var h := _build()
	size = Vector2(WIDTH, h)
	_bg.size = size
	_sun.position = Vector2(WIDTH - 15, 6)
	position = dock.position + Vector2(dock.size.x + 19.0 - WIDTH, -5.5 - h)
	visible = true
