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
var _dock: Button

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
var _mini_btn: TextureButton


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
	_undock()
	if not _home_set:
		_home_set = true
		home = position
	if has_saved_position():
		position = GameSettings.panel_positions[pos_key]
	visible = true
	move_to_front()
	_keep_on_screen()


func close() -> void:
	_undock()
	if visible:
		visible = false
		closed.emit()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


## The dash: the window tucks away and a small tab stays hooked on the left edge of the screen.
## Clicking the tab (or opening the window again) brings it back where it was.
func toggle_fold() -> void:
	if folded:
		open()
		return
	folded = true
	visible = false
	_dock = Button.new()
	_dock.text = title
	_dock.icon = UiDB.frame("sun_title")
	_dock.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_dock.focus_mode = Control.FOCUS_NONE
	_dock.add_theme_font_size_override("font_size", 12)
	_dock.add_theme_constant_override("h_separation", 6)
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		_dock.add_theme_color_override(k, UiDB.color("title"))
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = UiDB.color("header") if st != "hover" else UiDB.color("header").lightened(0.12)
		sb.corner_radius_top_right = 8
		sb.corner_radius_bottom_right = 8
		sb.content_margin_left = 8
		sb.content_margin_right = 12
		sb.border_color = UiDB.color("line")
		sb.set_border_width_all(1)
		sb.border_width_left = 0
		_dock.add_theme_stylebox_override(st, sb)
	_dock.size = Vector2(112, 26)
	_dock.pressed.connect(open)
	get_parent().add_child(_dock)
	_layout_docks(get_parent())


func _undock() -> void:
	if _dock != null:
		var parent := _dock.get_parent()
		_dock.queue_free()
		_dock = null
		_layout_docks(parent)
	folded = false


## Stacks the tabs of all minimized windows down the left edge.
static func _layout_docks(parent: Node) -> void:
	if parent == null:
		return
	var y := 200.0
	for c in parent.get_children():
		var w := c as UiWindow
		if w != null and w._dock != null and is_instance_valid(w._dock):
			w._dock.position = Vector2(0, y)
			y += 30.0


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
