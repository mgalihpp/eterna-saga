class_name SkillFx
extends Node2D
## One skill effect from assets/skills/fx: a sprite sheet with 1 row (dirs = 1) or 8 rows in
## Unit.DIR_NAMES order (dirs = 8, pick the row of the caster's facing), one column per frame.
## fx.json lists the sheet's frame size (`cell`, concept art size), the on-screen size (`cell_s`),
## the ground point as fractions of the cell (`anchor_px`), frame time, and whether it loops.
## The PNGs are concept size, so each frame is drawn scaled down to cell_s to match the sprites.
## A projectile ("caster_to_target") flies from `from` to `to` over its frames, then ends.

const DIR := "res://assets/skills/fx/"

static var _meta: Dictionary = {}
static var _textures: Dictionary = {}

var fx_id := ""
var facing := 0
## Seconds before a looping effect ends by itself; 0 = loops until freed.
var life_sec := 0.0
var from_pos := Vector2.ZERO
var to_pos := Vector2.ZERO
var flies := false

var _info: Dictionary = {}
var _tex: Texture2D
var _t_ms := 0.0


static func meta(id: String) -> Dictionary:
	if _meta.is_empty():
		_meta = DataFile.read(DIR + "fx.json").get("fx", {})
	return _meta.get(id, {})


static func all_ids() -> Array:
	meta("")
	return _meta.keys()


static func has_fx(id: String) -> bool:
	return not meta(id).is_empty()


## Row of an 8-direction sheet for a screen direction (same rule as Unit._face).
static func facing_of(screen_dir: Vector2) -> int:
	return wrapi(roundi((screen_dir.angle() - PI / 2.0) / (PI / 4.0)), 0, 8)


## Length of one play-through in milliseconds.
static func play_ms(id: String) -> float:
	var m := meta(id)
	return float(m.frames) * float(m.ms)


func setup(id: String, at: Vector2, face := 0, life := 0.0, to := Vector2.ZERO) -> void:
	fx_id = id
	position = at
	facing = face
	life_sec = life
	_info = meta(id)
	if _info.is_empty():
		push_error("SkillFx: unknown effect '%s'" % id)
		return
	if not _textures.has(id):
		_textures[id] = load(DIR + id + ".png")
	_tex = _textures[id]
	z_index = -1 if _info.layer == "under" else 1
	if _info.anchor == "caster_to_target":
		flies = true
		from_pos = at
		to_pos = to
		facing = facing_of(to - at)


## Effect frame being shown now.
func frame() -> int:
	var n := int(_info.frames)
	var f := int(_t_ms / float(_info.ms))
	return f % n if _info.loop else mini(f, n - 1)


func _process(delta: float) -> void:
	if _info.is_empty():
		queue_free()
		return
	_t_ms += delta * 1000.0
	var run_ms := play_ms(fx_id)
	if flies:
		position = from_pos.lerp(to_pos, clampf(_t_ms / run_ms, 0.0, 1.0))
	var over := _t_ms >= run_ms if not _info.loop else (life_sec > 0.0 and _t_ms >= life_sec * 1000.0)
	if over:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _tex == null:
		return
	var cell := Vector2(_info.cell[0], _info.cell[1])
	var size := Vector2(_info.cell_s[0], _info.cell_s[1])
	var row := facing if int(_info.dirs) == 8 else 0
	var src := Rect2(Vector2(frame(), row) * cell, cell)
	var anchor := Vector2(_info.anchor_px[0], _info.anchor_px[1])
	draw_texture_rect_region(_tex, Rect2(-size * anchor, size), src)
