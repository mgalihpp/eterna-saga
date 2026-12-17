class_name RemotePlayer
extends Node2D
## Another player, as the server describes it: drawn from the same job, hair and hair-colour sheets as the local
## Player, with the name (and job and level) over the head. It never decides anything: it only walks the cells the
## server sends, at the same speed the server walks them (150 ms a straight step, 1.4x a diagonal), so it needs no
## guessing between updates.

const NAME_COLOR := Color("#fff4c8")
const JOB_COLOR := Color("#bfe3ff")
## A walker this far behind the server catches up faster instead of lagging for good.
const CATCH_UP_STEPS := 5

var entity_id := 0
var display_name := ""
var job := "fledgling"
var gender := "m"
var hair_style := ""
var hair_color := CharacterLook.DEFAULT_COLOR
var level := 1
var map: MovementMap
var cell := Vector2i.ZERO
var facing := 0
var queue: Array[Vector2i] = []

var _moving := false
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _elapsed := 0.0
var _duration := 0.0
var _anim := "idle"
var _anim_ms := 0.0
var _sheets: Dictionary = {}
var _hair_nodes: Array[Sprite2D] = []
var _hair_sheets: Array[Dictionary] = [{}, {}, {}]


## `e` is an Entity message of the server (EntityAppear / nearby).
func setup(e: Dictionary, on_map: MovementMap) -> void:
	entity_id = int(e.id)
	display_name = str(e.name)
	job = str(e.job_id) if SkillDB.has_job(str(e.job_id)) else "fledgling"
	gender = str(e.gender) if str(e.gender) in CharacterLook.GENDERS else "m"
	hair_style = str(e.hair_style)
	hair_color = str(e.hair_color)
	level = int(e.base_level)
	map = on_map
	name = "Remote%d" % entity_id
	cell = Vector2i(int(e.x), int(e.y))
	position = map.cell_to_world(cell)
	_load_sheets()
	for c: Dictionary in e.get("path", []):
		queue.append(Vector2i(int(c.x), int(c.y)))
	z_index = 0


func has_hair_layer() -> bool:
	return hair_style != "" and CharacterLook.is_valid(gender, hair_style, hair_color) and CharacterLook.has_job_layers(job, gender)


func _load_sheets() -> void:
	var layered := has_hair_layer()
	for anim: String in Player.ANIMS:
		_sheets[anim] = CharacterLook.job_sheet(job, gender, anim, "body") if layered else load(Player.SPRITE_PATH % [job, job, gender, anim])
	for i in 3:
		var n := Sprite2D.new()
		n.name = ["HairBack", "HairFront", "Over"][i]
		n.centered = false
		n.region_enabled = true
		n.show_behind_parent = i == 0
		n.visible = layered
		add_child(n)
		_hair_nodes.append(n)
		if layered:
			for anim: String in Player.ANIMS:
				if i == 2:
					_hair_sheets[i][anim] = CharacterLook.job_sheet(job, gender, anim, "over")
				else:
					_hair_sheets[i][anim] = CharacterLook.hair_sheet(job, gender, hair_style, "back" if i == 0 else "front", anim)
			n.material = null if i == 2 else CharacterLook.material(hair_color)


## The server says the entity walks from (x, y) along `path`. A walker that is far from (x, y) jumps there first.
func walk_from(x: int, y: int, path: Array) -> void:
	var start := Vector2i(x, y)
	var away := (start - cell).abs()
	if away.x + away.y > 3:
		teleport_to(start)
	queue.clear()
	if start != cell:
		queue.append(start)
	for c: Dictionary in path:
		queue.append(Vector2i(int(c.x), int(c.y)))
	if not _moving:
		_next_step(0.0)


## The server says the entity stands at (x, y) now.
func stop_at(x: int, y: int) -> void:
	var at := Vector2i(x, y)
	if at != cell or not queue.is_empty():
		if (at - cell).abs().x + (at - cell).abs().y > 2:
			teleport_to(at)
		else:
			queue.clear()
			if at != cell:
				queue.append(at)
				if not _moving:
					_next_step(0.0)


func teleport_to(c: Vector2i) -> void:
	cell = c
	queue.clear()
	_moving = false
	position = map.cell_to_world(cell)
	queue_redraw()


func _next_step(carry_ms: float) -> void:
	if queue.is_empty():
		return
	var next: Vector2i = queue.pop_front()
	var step := next - cell
	if step == Vector2i.ZERO:
		_next_step(carry_ms)
		return
	_face(step)
	_from = map.cell_to_world(cell)
	_to = map.cell_to_world(next)
	cell = next
	_duration = 150.0 * (1.4 if step.x != 0 and step.y != 0 else 1.0)
	if queue.size() > CATCH_UP_STEPS:
		_duration *= 0.6
	_elapsed = carry_ms
	_moving = true


func _face(step: Vector2i) -> void:
	var screen_dir := map.cell_to_world(step) - map.cell_to_world(Vector2i.ZERO)
	facing = wrapi(roundi((screen_dir.angle() - PI / 2.0) / (PI / 4.0)), 0, 8)


func is_moving() -> bool:
	return _moving


func _process(delta: float) -> void:
	_anim_ms += delta * 1000.0
	if _moving:
		_elapsed += delta * 1000.0
		position = _from.lerp(_to, minf(_elapsed / _duration, 1.0))
		if _elapsed >= _duration:
			_moving = false
			_next_step(_elapsed - _duration)
	var want := "walk" if _moving else "idle"
	if want != _anim:
		_anim = want
		_anim_ms = 0.0
	if map == null or map.view_rect.grow(240.0).has_point(position):
		queue_redraw()


func view_facing() -> int:
	return wrapi(facing - CameraRig.steps, 0, 8)


func _draw() -> void:
	if Unit._blob != null and GameSettings.shadows:
		draw_texture_rect(Unit._blob, Rect2(-17.5, -8.75, 35.0, 17.5), false)
	var a: Dictionary = Player.ANIMS[_anim]
	var frame := int(_anim_ms / a.ms)
	frame = frame % a.frames if a.loop else mini(frame, a.frames - 1)
	var cell_size: Vector2 = a.cell
	var src := Rect2(Vector2(frame, view_facing()) * cell_size, cell_size)
	var dst := Player.sprite_rect(_anim)
	draw_texture_rect_region(_sheets[_anim], dst, src)
	for i in _hair_nodes.size():
		var n := _hair_nodes[i]
		if n.visible:
			n.texture = _hair_sheets[i][_anim]
			n.region_rect = src
			n.offset = dst.position
	var font := UiDB.name_font()
	var head := -108.0
	var nw := font.get_string_size(display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string_outline(font, Vector2(-nw / 2.0, head), display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.85))
	draw_string(font, Vector2(-nw / 2.0, head), display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, NAME_COLOR)
	var sub := "%s  Lv.%d" % [str(SkillDB.job_info(job).name) if SkillDB.has_job(job) else job.capitalize(), level]
	var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	draw_string_outline(font, Vector2(-sw / 2.0, head + 12.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0, 0, 0, 0.85))
	draw_string(font, Vector2(-sw / 2.0, head + 12.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, JOB_COLOR)
