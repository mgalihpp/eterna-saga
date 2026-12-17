class_name Npc
extends Node2D
## Townsfolk NPC standing on one tile. The tile is blocked (MovementMap.add_npc), the
## sprite uses the same scale as the Fledgling (294 art units = 96 px) and its feet sit on
## the tile like a prop's. Clicking it walks the player next to it and opens its dialog.

const PX := 96.0 / 294.0
## Art units of the sprite and its feet point (bottom of the boots, centre), as in liora.svg.
const ART_WIDTH := 200.0
const GROUND := Vector2(100, 280)
## Clickable body in pixels relative to the feet: the 96 px tall sprite plus a little margin.
const BODY_RECT := Rect2(-24, -96, 48, 102)
const NAME_COLOR := Color(0.55, 1.0, 0.6)
const TITLE_COLOR := Color(0.85, 0.95, 0.85)
## The four service NPCs (npc/ sheets): name #ffe08a, title #fff4dc, a marker 25 px over the head.
const SHEET_NAME_COLOR := Color("#ffe08a")
const SHEET_TITLE_COLOR := Color("#fff4dc")
const SHEET_CELL := Vector2(65, 96)
const SHEET_GROUND := Vector2(0.5, 0.952)
const IDLE_FRAMES := 4
const IDLE_MS := 300.0
const MARKER_SIZE := 22.0
const MARKER_ABOVE := 25.0
const SHADOW_WIDTH := 46.0

var id := ""
var display_name := ""
var title := ""
var cell := Vector2i.ZERO
## Quest and shop from NpcDB, plus the lines the dialog says.
var quest: Dictionary = {}
var shop: Array = []
var lines: Dictionary = {}
## "" for the quest and shop NPCs, else what the NPC does: "tester", "service", "refine" or "enchant".
var role := ""
## Facing of a sheet NPC, an index of Unit.DIR_NAMES (0 = south). It looks at you while you talk.
var facing := 0
var sprite: AnimatedSprite2D
var _sheet_id := ""
var _marker: Texture2D
static var _blob: GradientTexture2D


func setup(npc_id: String, data: Dictionary, m: MovementMap) -> void:
	id = npc_id
	display_name = data.name
	title = data.title
	cell = data.cell
	quest = data.quest
	shop = data.shop
	lines = data.lines
	role = data.role
	name = "Npc_" + npc_id
	add_to_group("view_dir")
	position = m.cell_to_world(cell)
	if data.job_sprite != "":
		_build_frames(load(NpcDB.JOB_SHEET % [str(data.job_sprite).rsplit("_", true, 1)[0], data.job_sprite]))
		face(maxi(Unit.DIR_NAMES.find(str(data.facing)), 0))
		return
	if data.sheet != "":
		_sheet_id = data.sheet
		_build_frames(load(NpcSpec.asset(data.sheet, "idle_s")))
		_marker = load(NpcSpec.asset(data.sheet, "marker", 1))
		face(maxi(Unit.DIR_NAMES.find(str(data.facing)), 0))
		return
	var tex: Texture2D = load(NpcDB.SPRITE_PATH % data.sprite)
	var k := tex.get_width() / ART_WIDTH  # Import scale of the SVG.
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	sprite.offset = -GROUND * k
	sprite.scale = Vector2.ONE * PX / k
	add_child(sprite)


## True for the four service NPCs with art of the npc/ pack (cut-in, portrait, marker).
func is_sheet() -> bool:
	return _sheet_id != ""


## One AnimatedSprite2D with an animation per facing (idle_S ... idle_SE, 4 frames of 300 ms) cut from
## the NPC's idle sheet: rows are the 8 facings of Unit.DIR_NAMES, the feet point sits on the tile.
func _build_frames(tex: Texture2D) -> void:
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	for row in Unit.DIR_NAMES.size():
		var anim := "idle_" + Unit.DIR_NAMES[row]
		frames.add_animation(anim)
		frames.set_animation_speed(anim, 1000.0 / IDLE_MS)
		frames.set_animation_loop(anim, true)
		for col in IDLE_FRAMES:
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(Vector2(col, row) * SHEET_CELL, SHEET_CELL)
			frames.add_frame(anim, at)
	sprite = AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.centered = false
	sprite.offset = -SHEET_CELL * SHEET_GROUND
	add_child(sprite)


## Turns to a facing (an index of Unit.DIR_NAMES) and keeps the idle loop going.
func face(dir: int) -> void:
	facing = wrapi(dir, 0, 8)
	if sprite != null:
		var frame := sprite.frame
		sprite.play("idle_" + Unit.DIR_NAMES[view_facing()])
		sprite.frame = frame


## The facing as the camera sees it (the 8 pictures are cut for the first view).
func view_facing() -> int:
	return wrapi(facing - CameraRig.steps, 0, 8)


func refresh_view() -> void:
	face(facing)


## The facing that looks from this NPC at a tile (the nearest of the 8, as the player's own sheets do).
func facing_toward(m: MovementMap, target: Vector2i) -> int:
	var screen_dir := m.cell_to_world(target) - m.cell_to_world(cell)
	if screen_dir == Vector2.ZERO:
		return facing
	return wrapi(roundi((screen_dir.angle() - PI / 2.0) / (PI / 4.0)), 0, 8)


func look_at_cell(m: MovementMap, target: Vector2i) -> void:
	face(facing_toward(m, target))


func has_quest() -> bool:
	return not quest.is_empty()


## Body centre relative to the feet (where a "click on her" lands in tests and for sorting picks).
func pick_offset() -> Vector2:
	return Vector2(0, -44)


## A click counts on the whole drawn body (head to boots) or on the tile she stands on.
func hit(world_pos: Vector2, m: MovementMap) -> bool:
	return BODY_RECT.has_point(to_local(world_pos)) or m.world_to_cell(world_pos) == cell


## Green name tag under the feet, like a monster's name but marking a friendly NPC.
func _draw() -> void:
	var font := UiDB.name_font()
	var framed := sprite != null
	var name_color := SHEET_NAME_COLOR if framed else NAME_COLOR
	var title_color := SHEET_TITLE_COLOR if framed else TITLE_COLOR
	if framed:
		_draw_shadow_blob()
		if _marker != null:
			var top := -SHEET_CELL.y - MARKER_ABOVE
			draw_texture_rect(_marker, Rect2(-MARKER_SIZE / 2.0, top - MARKER_SIZE / 2.0, MARKER_SIZE, MARKER_SIZE), false)
	for row in [[display_name, 12, 16.0, name_color], [title, 10, 29.0, title_color]]:
		var w := font.get_string_size(row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, row[1]).x
		var at := Vector2(-w / 2.0, row[2])
		draw_string_outline(font, at, row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, row[1], 3, Color(0, 0, 0, 0.8))
		draw_string(font, at, row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, row[1], row[3])


func _draw_shadow_blob() -> void:
	if not GameSettings.shadows:
		return
	if _blob == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.42))
		g.set_color(1, Color(0, 0, 0, 0.0))
		g.add_point(0.55, Color(0, 0, 0, 0.28))
		_blob = GradientTexture2D.new()
		_blob.gradient = g
		_blob.fill = GradientTexture2D.FILL_RADIAL
		_blob.fill_from = Vector2(0.5, 0.5)
		_blob.fill_to = Vector2(1.0, 0.5)
		_blob.width = 64
		_blob.height = 64
	var w := SHADOW_WIDTH
	draw_texture_rect(_blob, Rect2(-w / 2.0, -w / 4.0, w, w / 2.0), false)
