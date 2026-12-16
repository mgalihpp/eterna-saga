class_name Npc
extends Node2D
## Townsfolk NPC standing on one tile. The tile is blocked (MovementMap.add_npc), the
## sprite uses the same scale as the Fledgling (294 art units = 96 px) and its feet sit on
## the tile like a prop's. Clicking it walks the player next to it and opens its dialog.

const PX := 96.0 / 294.0
## Art units of the sprite and its feet point (bottom of the boots, centre), as in liora.svg.
const ART_WIDTH := 200.0
const GROUND := Vector2(100, 280)
const PICK_RADIUS := 26.0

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


## Click target: body centre relative to the feet, and how far from it a click still counts.
func pick_offset() -> Vector2:
	return Vector2(0, -44)


func pick_radius() -> float:
	return PICK_RADIUS
