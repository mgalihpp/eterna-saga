class_name UiWindow
extends Control
## A cream window with the plum title bar of the design page. Drag the title bar to move it, the X
## closes it. Clicking anywhere on it brings it to the front.
## Children go into `content`, whose origin sits under the bar.

signal closed

const HEADER := 27.0
const PAD := 12.0
## How much frame must show past the furthest control before the window grows to fit (grow_to_fit).
const FIT_MARGIN := 8.0

var title := ""
var content := Control.new()
var full_size := Vector2.ZERO

var _title_label: Label
## Key under which the dragged position is remembered (GameSettings.panel_positions); the title by default.
var pos_key := ""
## Where the window first opened, for "Reset posisi panel".
var home := Vector2.ZERO
var _home_set := false
var _body: NinePatchRect
var _bar: NinePatchRect
var _drag_from := Vector2.ZERO
var _dragging := false
var _close_btn: TextureButton


func _init(window_title := "", window_size := Vector2(300, 200)) -> void:
	title = window_title
	pos_key = window_title
	add_to_group("ui_windows")
	full_size = window_size
	size = window_size
	custom_minimum_size = window_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_body = UiKit.nine(self, "window", Vector2.ZERO, window_size)
	_bar = UiKit.nine(self, "window_header", Vector2.ZERO, Vector2(window_size.x, HEADER))
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_bar.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_bar.gui_input.connect(_bar_input)
	var sun := TextureRect.new()
	sun.texture = UiDB.frame("sun_title")
	sun.position = Vector2(6, 5)
	sun.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sun)
	_title_label = UiKit.label(self, title, 13, "title", Vector2(24, 3))
	_close_btn = UiKit.tiny_button(self, "btn_close", Vector2(window_size.x - 21, 5), close)
	content.position = Vector2(PAD, HEADER + 6.0)
	content.size = window_size - Vector2(PAD * 2.0, HEADER + 6.0 + PAD)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	visible = false


func set_title(t: String) -> void:
	title = t
	_title_label.text = t


## Resizes the window (frame, bar, buttons and content area follow).
func resize_window(new_size: Vector2) -> void:
	full_size = new_size
	size = new_size
	custom_minimum_size = new_size
	_body.size = new_size
	_bar.size = Vector2(new_size.x, HEADER)
	_close_btn.position = Vector2(new_size.x - 21, 5)
	content.size = new_size - Vector2(PAD * 2.0, HEADER + 6.0 + PAD)


func open() -> void:
	if not _home_set:
		_home_set = true
		home = position
	if has_saved_position():
		position = GameSettings.panel_positions[pos_key]
	if not visible:
		AudioManager.ui("ui_window_open")
	visible = true
	move_to_front()
	grow_to_fit()
	_grow_to_fit_later.call_deferred()
	_keep_on_screen()


## Makes the window bigger when something in it reaches past the padding (a long name, a big number, a page
## that needs more room), so nothing ever sticks out of the frame. Never shrinks, so nothing jumps back.
func grow_to_fit() -> void:
	var end := _content_end(self)
	# At least FIT_MARGIN of frame stays clear past the furthest control.
	var need := Vector2(maxf(size.x, ceilf(end.x + FIT_MARGIN)), maxf(size.y, ceilf(end.y + FIT_MARGIN)))
	if need != size:
		resize_window(need)


func _grow_to_fit_later() -> void:
	if visible:
		grow_to_fit()


## The furthest right and lowest point any shown control reaches, in window coordinates. Lists inside a scroll
## box and the parts of a button count as the box or button itself.
func _content_end(n: Node) -> Vector2:
	var out := Vector2.ZERO
	for c in n.get_children():
		var ctl := c as Control
		if ctl == null or not ctl.visible or ctl == _body or ctl == _bar or ctl == _close_btn:
			continue
		var r := Rect2(ctl.global_position - global_position, ctl.size)
		if ctl is Label or ctl is BaseButton or ctl is Range or ctl is LineEdit or ctl is ScrollContainer or ctl is NinePatchRect or ctl is UiSlot:
			out = out.max(r.end)
		if not (ctl is BaseButton or ctl is ScrollContainer or ctl is SpinBox or ctl is UiSlot):
			out = out.max(_content_end(ctl))
	return out


func close() -> void:
	if visible:
		visible = false
		AudioManager.ui("ui_window_close")
		closed.emit()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func _draw() -> void:
	var sh: Dictionary = UiDB.spec().window.shadow
	var c := UiDB.color("line")
	c = Color(0.157, 0.078, 0.039, float(sh.alpha))
	draw_rect(Rect2(Vector2(sh.offset[0], sh.offset[1]), size), c)


func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and visible and get_index() < get_parent().get_child_count() - 1 and _topmost_at(mb.position) == self:
		move_to_front()


## The window drawn on top at a point (the last visible UiWindow among the siblings that covers it). Only that
## one is raised, so a click where two windows overlap never lifts the one underneath.
func _topmost_at(point: Vector2) -> UiWindow:
	var siblings := get_parent().get_children()
	for i in range(siblings.size() - 1, -1, -1):
		var w := siblings[i] as UiWindow
		if w != null and w.visible and w.get_global_rect().has_point(point):
			return w
	return null


func _bar_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		var was_dragging := _dragging
		_dragging = mb.pressed
		_drag_from = get_global_mouse_position() - global_position
		if was_dragging and not mb.pressed:
			remember_position()
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		move_to_screen_pos(get_global_mouse_position() - _drag_from)
		accept_event()


## Puts the window at a global position, keeping the title bar on screen.
func move_to_screen_pos(global_pos: Vector2) -> void:
	var vp := get_viewport_rect().size
	global_pos.x = clampf(global_pos.x, 60.0 - size.x, vp.x - 60.0)
	global_pos.y = clampf(global_pos.y, 0.0, vp.y - HEADER)
	global_position = global_pos


func has_saved_position() -> bool:
	return pos_key != "" and GameSettings.panel_positions.has(pos_key)


## Keeps where the player left the window, for the next time it opens and the next run.
func remember_position() -> void:
	if pos_key == "":
		return
	GameSettings.panel_positions[pos_key] = global_position
	GameSettings.save_file()


## Back to where the window first opened, forgetting the dragged spot.
func reset_position() -> void:
	GameSettings.panel_positions.erase(pos_key)
	if _home_set:
		position = home
		_keep_on_screen()


func _keep_on_screen() -> void:
	move_to_screen_pos(global_position)
