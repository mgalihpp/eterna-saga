class_name UiWindow
extends Control
## A cream window with the plum title bar of the design page. Drag the title bar to move it, the X
## closes it, the dash folds it to the bar. Clicking anywhere on it brings it to the front.
## Children go into `content`, whose origin sits under the bar.

signal closed

const HEADER := 27.0
const PAD := 12.0

var title := ""
var content := Control.new()
## Keeps the full height while folded.
var full_size := Vector2.ZERO
var folded := false

var _title_label: Label
var _body: NinePatchRect
var _bar: NinePatchRect
var _drag_from := Vector2.ZERO
var _dragging := false
var _close_btn: TextureButton
var _mini_btn: TextureButton


func _init(window_title := "", window_size := Vector2(300, 200)) -> void:
	title = window_title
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
	_mini_btn = UiKit.tiny_button(self, "btn_mini", Vector2(window_size.x - 39, 5), toggle_fold)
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
	_mini_btn.position = Vector2(new_size.x - 39, 5)
	_close_btn.position = Vector2(new_size.x - 21, 5)
	content.size = new_size - Vector2(PAD * 2.0, HEADER + 6.0 + PAD)


func open() -> void:
	visible = true
	move_to_front()
	_keep_on_screen()


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func toggle_fold() -> void:
	folded = not folded
	_body.visible = not folded
	content.visible = not folded
	size = Vector2(full_size.x, HEADER) if folded else full_size
	custom_minimum_size = size
	_bar.size = Vector2(full_size.x, HEADER)


func _draw() -> void:
	var sh: Dictionary = UiDB.spec().window.shadow
	var c := UiDB.color("line")
	c = Color(0.157, 0.078, 0.039, float(sh.alpha))
	draw_rect(Rect2(Vector2(sh.offset[0], sh.offset[1]), size), c)


func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and visible and get_global_rect().has_point(mb.position) and get_index() < get_parent().get_child_count() - 1:
		move_to_front()


func _bar_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging = mb.pressed
		_drag_from = get_global_mouse_position() - global_position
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


func _keep_on_screen() -> void:
	move_to_screen_pos(global_position)
