class_name AutoDock
extends Control
## The AUTO button right of the hotbar (auto_attack_spec.json "dock_button"): left click toggles Auto Serang,
## right click or the gear opens its window. The texture shows the state (off, hover, pressed, on, paused,
## stopped, disabled); while on, the gold spinner ring turns around the medallion. Above it sits the status
## chip, and the hover tooltip shows the current setup.

signal open_settings

const SIZE := Vector2(62, 62)

var auto: AutoAttack
var chip: AutoChip
var tip: AutoTip
var _face: TextureRect
var _spinner: TextureRect
var _gear: TextureRect
var _hover := false
var _gear_hover := false
var _down := false


func _init(a: AutoAttack) -> void:
	auto = a
	name = "AutoDock"
	size = SIZE
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_face = AutoKit.pic(self, "dock/auto_dock_off", Vector2(-4, -4), Vector2(70, 70))
	_spinner = AutoKit.pic(self, "dock/auto_spinner", Vector2(31, 26) - Vector2(25, 25), Vector2(50, 50))
	_spinner.pivot_offset = Vector2(25, 25)
	_gear = AutoKit.pic(self, "dock/gear_btn", Vector2(57, 5) - Vector2(10, 10), Vector2(20, 20))
	chip = AutoChip.new(a)
	tip = AutoTip.new(a)
	auto.changed.connect(refresh)
	refresh()


func _gear_rect() -> Rect2:
	return Rect2(_gear.position, _gear.size)


func _gui_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm != null:
		var on_gear := _gear_rect().has_point(mm.position)
		if on_gear != _gear_hover:
			_gear_hover = on_gear
			refresh()
	var mb := event as InputEventMouseButton
	if mb == null:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		# Acts on the press: a release can go missing (the HUD redraws under it every frame while auto
		# runs), and then the click that should stop auto did nothing.
		if mb.pressed:
			_down = true
			if _gear_rect().has_point(mb.position):
				open_settings.emit()
			else:
				auto.toggle()
		else:
			_down = false
		refresh()
		accept_event()
	elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		open_settings.emit()
		accept_event()


## The gear pokes out of the top right corner; it still counts as the button.
func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(point) or _gear_rect().has_point(point)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_MOUSE_ENTER:
			_hover = true
			tip.show_for(self)
			refresh()
		NOTIFICATION_MOUSE_EXIT:
			_hover = false
			_down = false
			_gear_hover = false
			tip.visible = false
			refresh()


## Which dock frame shows now.
func face_state() -> String:
	if auto.state in ["on", "paused", "stopped", "disabled"]:
		return auto.state
	if _down:
		return "pressed"
	if _hover:
		return "hover"
	return "off"


func refresh() -> void:
	var st := face_state()
	_face.texture = AutoKit.tex("dock/auto_dock_" + st)
	_spinner.visible = st == "on"
	_gear.visible = st != "disabled"
	_gear.texture = AutoKit.tex("dock/gear_btn_hover" if _hover and (st == "hover" or _gear_hover) else "dock/gear_btn")
	chip.refresh()
	if tip.visible:
		tip.show_for(self)


func _process(delta: float) -> void:
	if _spinner.visible:
		_spinner.rotation_degrees = fmod(_spinner.rotation_degrees + float(AutoAttack.spec().dock_button.spinner.rotate_deg_per_s) * delta, 360.0)
	chip.refresh()


## Chip and tooltip are placed from the dock (they live on the same HUD layer).
func place() -> void:
	chip.place(self)
	if tip.visible:
		tip.show_for(self)
