class_name SkillDecal
extends Node2D
## Ground area of a skill, from the decal textures in assets/skills/decals (white + alpha,
## named {shape}_{style}: warn = cast warning, zone = lasting area, mark = targeted spot,
## rune = trap or seal). The texture is tinted with the skill's decal color and drawn on the
## iso ground: a flat square rotated 45 degrees and squashed to half height, so one cell is a
## TILE_SIZE diamond. Square, circle, cross and ring are centered on `position`; line and cone
## start at `position` and run toward `dir` (their texture has the apex at the bottom edge).
## A warn decal fills from the start point out to its full size over `duration`.

const DIR := "res://assets/skills/decals/"
## Side of one grid cell in the flat space before the iso squash.
const CELL_PX := MovementMap.TILE_SIZE.x / 1.41421356

static var _textures: Dictionary = {}

var shape := "square"
var style := "warn"
var size_cells := 1.0
var color := Color.WHITE
var duration := 1.0
## Screen direction the line/cone points to (the caster's facing vector).
var dir := Vector2.DOWN
## 0 = never ends by itself (zone/mark/rune); otherwise freed after `duration`.
var timed := true

var _t := 0.0


## decal is the "decal" block of a skill's anim: {shape, size, color, style}.
func setup(decal: Dictionary, at: Vector2, screen_dir: Vector2, sec: float) -> void:
	shape = str(decal.shape)
	style = str(decal.style)
	size_cells = float(decal.size)
	color = Color(str(decal.color))
	position = at
	dir = screen_dir if screen_dir != Vector2.ZERO else Vector2.DOWN
	duration = maxf(sec, 0.01)
	timed = style == "warn" or sec > 0.0
	z_index = -1


static func texture_for(shape_name: String, style_name: String) -> Texture2D:
	var key := "%s_%s" % [shape_name, style_name]
	if not _textures.has(key):
		_textures[key] = load(DIR + key + ".png")
	return _textures[key]


func progress() -> float:
	return clampf(_t / duration, 0.0, 1.0)


func _process(delta: float) -> void:
	_t += delta
	if timed and _t >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var tex := texture_for(shape, style)
	if tex == null:
		return
	var pointed := shape == "line" or shape == "cone"
	# Flat -> screen: rotate 45 degrees, then halve the height.
	var c := cos(PI / 4.0)
	var iso := Transform2D(Vector2(c, c * 0.5), Vector2(-c, c * 0.5), Vector2.ZERO)
	var rot := 0.0
	if pointed:
		var flat := Vector2(dir.x, dir.y * 2.0).rotated(-PI / 4.0)
		rot = flat.angle() + PI / 2.0
	draw_set_transform_matrix(iso * Transform2D(rot, Vector2.ZERO))
	var side := size_cells * CELL_PX
	var rect := Rect2(-side / 2.0, -side / 2.0, side, side)
	if pointed:
		var width := CELL_PX * (size_cells if shape == "cone" else 1.0)
		rect = Rect2(-width / 2.0, -side, width, side)
	var tint := Color(color, 0.55)
	if style == "warn":
		draw_texture_rect(tex, rect, false, Color(color, 0.25))
		var p := progress()
		var origin := Vector2(0.0, 0.0) if pointed else rect.get_center()
		var grown := Rect2(origin + (rect.position - origin) * p, rect.size * p)
		draw_texture_rect(tex, grown, false, Color(color, 0.6))
	else:
		draw_texture_rect(tex, rect, false, tint)
	draw_set_transform_matrix(Transform2D.IDENTITY)
