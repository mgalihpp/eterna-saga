class_name AutoMarkers
extends Node2D
## What Auto Serang draws in the world (auto_attack_spec.json "world_markers"). Two layers: the ground
## layer (range ring decal, start flag) sits under the units; the top layer (target chevron, "dilewati
## auto" and "di luar jangkauan" labels) sits over them.

const RING_DRAWN := 480.0
const SKIPPED_COL := Color("#ffe08a")
const OUTSIDE_COL := Color("#f6ecd6")

var auto: AutoAttack
var window: AutoWindow
var top: bool
var _t := 0.0


func _init(a: AutoAttack, on_top: bool) -> void:
	auto = a
	top = on_top
	z_index = 20 if on_top else 0
	z_as_relative = false if on_top else true


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


## Ring and outside labels show for the first seconds, while the window is open, or while Alt is held.
func ring_visible() -> bool:
	if not auto.is_running() or not auto.is_tile_range():
		return false
	return auto.ring_left > 0.0 or (window != null and window.visible) or Input.is_key_pressed(KEY_ALT)


## Half width in map pixels of a circle of r tiles on the isometric grid.
func radius_px(tiles: float) -> float:
	# A grid circle of r tiles is widest along the grid diagonal: r * half tile width * sqrt 2.
	return tiles * MovementMap.TILE_SIZE.x / 2.0 * sqrt(2.0)


func _draw() -> void:
	if auto == null or auto.map == null or not auto.is_running():
		return
	if top:
		_draw_top()
	else:
		_draw_ground()


func _draw_ground() -> void:
	var map := auto.map
	var c := map.cell_to_world(auto.range_center())
	if ring_visible():
		var r := radius_px(float(auto.range_tiles()))
		var sx := r * 2.0 / RING_DRAWN
		var sy := sx * 0.42
		var tex := AutoKit.tex("world/range_ring")
		var half := Vector2(512, 512) * Vector2(sx, sy) / 2.0
		draw_texture_rect(tex, Rect2(c - half, half * 2.0), false)
		# The range named on the ring's upper right, as in the field mockup.
		var at := c + Vector2(cos(-0.75) * r, sin(-0.75) * r * 0.42) + Vector2(0, -6)
		_text(auto.range_label(), at, 10, SKIPPED_COL)
	if auto.settings.center == AutoAttack.CENTERS[0] and auto.is_tile_range():
		var flag := AutoKit.tex("world/start_flag")
		# The pole's foot (3.75, 32 of the 24x34 picture) stands on the tile centre.
		draw_texture_rect(flag, Rect2(c - Vector2(3.75, 32), Vector2(24, 34)), false)
		_text(str(AutoAttack.spec().world_markers.start_flag.label), c + Vector2(0, 14), 10, OUTSIDE_COL)


func _draw_top() -> void:
	var t := auto.target
	if t != null and is_instance_valid(t) and not t.dead:
		var bob := sin(_t / 0.8 * TAU) * 3.0
		var head := t.position + Vector2(0, t.head_y - 16.0 + bob)
		draw_texture_rect(AutoKit.tex("world/target_chevron"), Rect2(head - Vector2(9, 9), Vector2(18, 18)), false)
	var view := auto.view_rect().grow(64)
	# The mockup shows these whenever the ring shows (the spec note says only with the window open).
	var show_out := ring_visible()
	for m in auto.alive_monsters():
		if not view.has_point(m.position):
			continue
		if auto.skip_reason(m) != "":
			_text(str(AutoAttack.spec().world_markers.skipped_label.text), m.position + Vector2(0, 29), 10, SKIPPED_COL)
		elif show_out and not auto.in_hunt_range(m.cell):
			_text(str(AutoAttack.spec().world_markers.outside_label.text), m.position + Vector2(0, 29), 10, OUTSIDE_COL)


func _text(s: String, baseline_mid: Vector2, size: int, col: Color) -> void:
	var font := UiDB.name_font()
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := baseline_mid - Vector2(w / 2.0, 0)
	draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color(0, 0, 0, 0.8))
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
