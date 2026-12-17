class_name CharacterPreview
extends Node2D
## A character as four stacked layers on one cell (hair back, job body, hair front, over = hats and headgear)
## from the 300x441 idle preview sheets (idle_pv under res://assets/sprites/player):
## 8 facings as rows, 4 frames of 300 ms. The feet sit at the node's origin. The hair layers wear the hair colour shader.
## Used on character select and creation; the game's own Player draws the in-game sheets the same way.

const CELL := Vector2(300, 441)
const FEET := Vector2(150, 420)
const FRAMES := 4
const FRAME_SEC := 0.3

var gender := "f"
## Job id (fledgling, vanguard, ...). A job without layer sheets falls back to the creation screen's Fledgling sheets.
var job := "fledgling"
var hair_style := ""
var hair_color := CharacterLook.DEFAULT_COLOR
## 0..7 in CharacterLook.DIR_NAMES order (0 = S, facing the viewer).
var dir := 0
var playing := true
var frame := 0
var back: Sprite2D
var body: Sprite2D
var front: Sprite2D
var over: Sprite2D
var _t := 0.0


func _init() -> void:
	name = "CharacterPreview"
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for n in ["Back", "Body", "Front", "Over"]:
		var s := Sprite2D.new()
		s.name = n
		s.centered = false
		s.offset = -FEET
		s.region_enabled = true
		add_child(s)
		set(n.to_lower(), s)
	_apply()


func set_look(new_gender: String, style: String, color: String) -> void:
	gender = new_gender
	hair_style = style
	hair_color = color
	_apply()


func set_job(id: String) -> void:
	job = id if id != "" else "fledgling"
	_apply()


func set_dir(d: int) -> void:
	dir = posmod(d, 8)
	_region()


func set_playing(on: bool) -> void:
	playing = on
	if not on:
		frame = 0
		_t = 0.0
		_region()


func _apply() -> void:
	var layered := CharacterLook.has_job_layers(job, gender)
	var has_hair := CharacterLook.is_valid(gender, hair_style, hair_color)
	if layered:
		body.texture = CharacterLook.job_sheet(job, gender, "idle_pv", "body")
		over.texture = CharacterLook.job_sheet(job, gender, "idle_pv", "over")
	else:
		body.texture = CharacterLook.preview_sheet(gender, "body")
	over.visible = layered
	back.visible = has_hair
	front.visible = has_hair
	if has_hair:
		if layered:
			back.texture = CharacterLook.hair_sheet(job, gender, hair_style, "back", "idle_pv")
			front.texture = CharacterLook.hair_sheet(job, gender, hair_style, "front", "idle_pv")
		else:
			back.texture = CharacterLook.preview_sheet(gender, hair_style + "_back")
			front.texture = CharacterLook.preview_sheet(gender, hair_style + "_front")
		back.material = CharacterLook.material(hair_color)
		front.material = CharacterLook.material(hair_color)
	_region()


func _region() -> void:
	var r := Rect2(Vector2(frame * CELL.x, dir * CELL.y), CELL)
	for s: Sprite2D in [back, body, front, over]:
		s.region_rect = r


func _process(delta: float) -> void:
	if not playing:
		return
	_t += delta
	var f := int(_t / FRAME_SEC) % FRAMES
	if f != frame:
		frame = f
		_region()
