extends RefCounted
## Click-to-walk ends exactly on the clicked tile; only a real hold follows the pointer.


func run(t: SceneTree, suite) -> void:
	var map: MovementMap = suite.map
	var p: Player = suite.player
	suite.check(not GameSettings.moves_window(), "settings: headless and the editor's Game view never get their window moved or resized")
	var start := p.cell
	for off in [Vector2i(1, 0), Vector2i(3, 0), Vector2i(0, 3), Vector2i(3, 3), Vector2i(-1, 1)]:
		var g: Vector2i = start + off
		if not map.is_walkable(g):
			continue
		p.teleport_to(start)
		await t.process_frame
		suite.check(await _tap(t, map, p, g, 0) == g, "walk: tap on %s ends on that tile" % [g])
		p.teleport_to(start)
		await t.process_frame
		# The camera scrolled under a still pointer during a slow click: the tile under it is now next door.
		suite.check(await _tap(t, map, p, g, 2) == g, "walk: slow click on %s ignores the tile the scroll put under the pointer" % [g])
	var far: Vector2i = start + Vector2i(3, 0)
	p.teleport_to(start)
	await t.process_frame
	suite.check(await _tap(t, map, p, far, 1, 0.6) == far + Vector2i(1, 0), "walk: a real hold follows the pointer to the tile under it")
	p.teleport_to(start)


## Presses on `goal`, then the pointer reads `drift` tiles along x (camera scroll) for `held` seconds
## in two steps, releases, and returns where the player stops.
func _tap(t: SceneTree, map: MovementMap, p: Player, goal: Vector2i, drift: int, held := 0.1) -> Vector2i:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = map.get_global_transform_with_canvas() * map.cell_to_world(goal)
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	map._unhandled_input(ev)
	map.pointer_override = map.cell_to_world(goal + Vector2i(1, 0)) if drift > 0 else Vector2.INF
	for i in 2:
		map._process(held / 2.0)
	var up := ev.duplicate() as InputEventMouseButton
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	map._unhandled_input(up)
	map.pointer_override = Vector2.INF
	for i in 900:
		await t.process_frame
		if not p.is_moving() and p.path.is_empty():
			break
	return p.cell
