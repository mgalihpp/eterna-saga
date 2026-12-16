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

var id := ""
var display_name := ""
var title := ""
var cell := Vector2i.ZERO
## Quest and shop from NpcDB, plus the lines the dialog says.
var quest: Dictionary = {}
var shop: Array = []
var lines: Dictionary = {}


func setup(npc_id: String, data: Dictionary, m: MovementMap) -> void:
	id = npc_id
	display_name = data.name
	title = data.title
	cell = data.cell
	quest = data.quest
	shop = data.shop
	lines = data.lines
	name = "Npc_" + npc_id
	position = m.cell_to_world(cell)
	var tex: Texture2D = load(NpcDB.SPRITE_PATH % data.sprite)
	var k := tex.get_width() / ART_WIDTH  # Import scale of the SVG.
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	sprite.offset = -GROUND * k
	sprite.scale = Vector2.ONE * PX / k
	add_child(sprite)


func has_quest() -> bool:
	return not quest.is_empty()


## Body centre relative to the feet (where a "click on her" lands in tests and for sorting picks).
func pick_offset() -> Vector2:
	return Vector2(0, -44)


## A click counts on the whole drawn body (head to boots) or on the tile she stands on.
func hit(world_pos: Vector2, m: MovementMap) -> bool:
	return BODY_RECT.has_point(world_pos - position) or m.world_to_cell(world_pos) == cell


## Green name tag under the feet, like a monster's name but marking a friendly NPC.
func _draw() -> void:
	var font := ThemeDB.fallback_font
	for row in [[display_name, 12, 16.0, NAME_COLOR], [title, 10, 29.0, TITLE_COLOR]]:
		var w := font.get_string_size(row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, row[1]).x
		var at := Vector2(-w / 2.0, row[2])
		draw_string_outline(font, at, row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, row[1], 3, Color(0, 0, 0, 0.8))
		draw_string(font, at, row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, row[1], row[3])
