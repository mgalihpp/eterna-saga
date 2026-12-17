class_name CameraRig
extends Node
## The player's view of the map: turn (yaw), tilt (pitch) and zoom, RO style.
##
##   - hold the right button and drag left/right: the view turns around the character;
##   - Shift + hold right button and drag up/down: tilt;
##   - mouse wheel: zoom;
##   - right button clicked twice (no drag): back to the first view.
## A short right click with no drag is still just a click (it cancels a waiting skill, as before).
##
## The art is baked from one fixed isometric angle: the ground, shadows and ground effects turn with the camera
## for real, and so do the buildings, walls, fences and other pieces that belong to the ground plan (they keep their
## place on it, and lean with it). Trees, lamps, units, items and popups are single pictures standing up. They are billboards, turned back upright (and
## un-tilted) around their feet every time the view changes, and their 8-direction frame is picked relative to the
## camera, so a character that walks "down the map" keeps showing the side that really faces the viewer. Because
## the pictures cannot show their far sides, the turn is limited to +-YAW_MAX degrees; zoom and tilt have limits too.

signal view_changed

const YAW_MAX := 30.0
const PITCH_MIN := 0.8
const PITCH_MAX := 1.25
const ZOOM_MIN := 0.7
const ZOOM_MAX := 1.6
const ZOOM_STEP := 0.1
## Degrees of turn and tilt factor per pixel of drag at 100% sensitivity.
const YAW_PER_PX := 0.2
const PITCH_PER_PX := 0.003
## A press that moves less than this is a click, not a drag.
const DRAG_PX := 5.0
const DOUBLE_SEC := 0.35
const SMOOTH := 18.0
const SAVE_DELAY_SEC := 1.0

## The 8-direction frame is picked relative to the camera: this many 45-degree steps (0 near the start view).
static var steps := 0

var map: MovementMap
var camera: Camera2D
var base_zoom := 1.5
var yaw := 0.0
var pitch := 1.0
var zoom := 1.0
var want_yaw := 0.0
var want_pitch := 1.0
var want_zoom := 1.0

var _rmb := false
var _dragged := false
var _press := Vector2.ZERO
var _last_click_ms := -10000
var _applied := Vector3(INF, INF, INF)
var _save_in := -1.0


func setup(m: MovementMap) -> void:
	map = m
	camera = m.player.get_node_or_null("Camera2D")
	if camera == null:
		return
	base_zoom = camera.zoom.x
	# The camera follows the player's feet but must not inherit his upright-turning (the player is a billboard).
	camera.top_level = true
	camera.ignore_rotation = false
	camera.global_position = m.player.global_position
	process_priority = 100
	want_yaw = clampf(GameSettings.cam_yaw, -YAW_MAX, YAW_MAX)
	want_pitch = clampf(GameSettings.cam_pitch, PITCH_MIN, PITCH_MAX)
	want_zoom = clampf(GameSettings.cam_zoom, ZOOM_MIN, ZOOM_MAX)
	yaw = want_yaw
	pitch = want_pitch
	zoom = want_zoom
	m.units.child_entered_tree.connect(_on_unit_added)
	_apply(true)


func _process(delta: float) -> void:
	if camera == null or map == null or map.player == null:
		return
	camera.global_position = map.player.global_position
	var k := 1.0 - exp(-SMOOTH * delta)
	yaw = lerpf(yaw, want_yaw, k) if absf(yaw - want_yaw) > 0.01 else want_yaw
	pitch = lerpf(pitch, want_pitch, k) if absf(pitch - want_pitch) > 0.0005 else want_pitch
	zoom = lerpf(zoom, want_zoom, k) if absf(zoom - want_zoom) > 0.0005 else want_zoom
	_apply(false)
	if _save_in >= 0.0:
		_save_in -= delta
		if _save_in < 0.0:
			save_view()


func _unhandled_input(event: InputEvent) -> void:
	if camera == null or map == null:
		return
	var over_ui := func(pos: Vector2) -> bool: return map.hud != null and map.hud.over_ui(pos)
	var mb := event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if over_ui.call(mb.position):
					return
				_rmb = true
				_dragged = false
				_press = mb.position
			elif _rmb:
				_rmb = false
				if not _dragged:
					_right_click()
				else:
					_save_in = SAVE_DELAY_SEC
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN) and not over_ui.call(mb.position):
			var dir := 1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			zoom_by(dir * ZOOM_STEP)
			get_viewport().set_input_as_handled()
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _rmb and (mm.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
		if not _dragged and mm.position.distance_to(_press) < DRAG_PX:
			return
		_dragged = true
		drag(mm.relative, mm.shift_pressed or Input.is_key_pressed(KEY_SHIFT))
		get_viewport().set_input_as_handled()


## One right click that was not a drag: the second one inside DOUBLE_SEC brings the first view back.
func _right_click() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_click_ms <= int(DOUBLE_SEC * 1000.0):
		_last_click_ms = -10000
		reset()
	else:
		_last_click_ms = now


## A drag of the pointer by `rel` pixels while the right button is down: turn, or (with Shift) tilt.
func drag(rel: Vector2, shift: bool) -> void:
	var sens := float(GameSettings.cam_sens) / 100.0 * (-1.0 if GameSettings.cam_invert else 1.0)
	if shift:
		set_view(want_yaw, want_pitch + rel.y * PITCH_PER_PX * absf(sens) * signf(sens), want_zoom)
	else:
		set_view(want_yaw + rel.x * YAW_PER_PX * sens, want_pitch, want_zoom)


func zoom_by(d: float) -> void:
	set_view(want_yaw, want_pitch, want_zoom + d)
	_save_in = SAVE_DELAY_SEC


## Sets where the view goes (clamped to the limits); it eases there.
func set_view(new_yaw: float, new_pitch: float, new_zoom: float) -> void:
	want_yaw = clampf(new_yaw, -YAW_MAX, YAW_MAX)
	want_pitch = clampf(new_pitch, PITCH_MIN, PITCH_MAX)
	want_zoom = clampf(new_zoom, ZOOM_MIN, ZOOM_MAX)


## Back to the first view (no turn, the 2:1 tilt, the zoom the scene was made with).
func reset() -> void:
	set_view(0.0, 1.0, 1.0)
	save_view()


## Jumps to the target at once (tests, a map load).
func snap() -> void:
	yaw = want_yaw
	pitch = want_pitch
	zoom = want_zoom
	_apply(false)


func save_view() -> void:
	GameSettings.cam_yaw = want_yaw
	GameSettings.cam_pitch = want_pitch
	GameSettings.cam_zoom = want_zoom
	GameSettings.save_file()


## True while the view differs from the first one.
func is_turned() -> bool:
	return absf(yaw) > 0.05 or absf(pitch - 1.0) > 0.002


func _apply(force: bool) -> void:
	var now := Vector3(yaw, pitch, zoom)
	if not force and now == _applied:
		return
	_applied = now
	camera.rotation = deg_to_rad(yaw)
	camera.zoom = Vector2(base_zoom * zoom, base_zoom * zoom * pitch)
	var s := roundi(yaw / 45.0)
	var turned := s != steps
	steps = s
	_billboard_all()
	if turned:
		get_tree().call_group("view_dir", "refresh_view")
	view_changed.emit()


func _on_unit_added(n: Node) -> void:
	if camera != null:
		billboard(n)


func _billboard_all() -> void:
	for n in map.units.get_children():
		billboard(n)
	for n in map.get_children():
		if n is FloatingText:
			billboard(n)


## Stands a picture upright to the viewer: turned back by the camera's turn and un-squashed by its tilt. The turn
## is about the node's own origin (the feet), so it stays where it is on the ground.
func billboard(n: Node) -> void:
	var d := n as Node2D
	if d == null or not (d is Unit or d is Npc or d is GroundItem or d is FloatingText or (d is Sprite2D and d.has_meta("billboard"))):
		return
	if not d.has_meta("bb_base"):
		d.set_meta("bb_base", d.scale)
	var base: Vector2 = d.get_meta("bb_base")
	d.rotation = camera.rotation
	d.scale = Vector2(base.x, base.y / pitch)
