class_name GrasslandMap
extends MovementMap
## Grassland test map ("map uji padang rumput"): textured grass, flower patches and a dirt
## road from the town gate on the west edge to the boss clearing in the middle.
## Round trees, pines and big boulders block their footprint cells (2x2, 1x1, 3x2);
## bushes and small rocks are decoration you can walk through.
## Liora (npcs.json) stands by the gate: click her for her quest and shop.
## Same controls as the movement test map.

const TILE_TEX := {
	"grass": preload("res://assets/sprites/world/tile_grass.svg"),
	"flower": preload("res://assets/sprites/world/tile_flower.svg"),
	"dirt": preload("res://assets/sprites/world/tile_dirt.svg"),
}
## Ground textures repeat every this many pixels.
const TILE_TEX_SIZE := 128.0
## Art units -> screen pixels, the same for every sprite in the asset set (96 px Fledgling = 294 units).
const PX := 96.0 / 294.0
## path, art size in units, ground point in units, blocked footprint in cells, scale.
## The boulder is drawn bigger than its art scale so it covers its 3x2 blocking footprint.
const PROPS := {
	"tree_round": {"path": "res://assets/sprites/world/tree_round.svg", "w": 504, "ground": Vector2(252, 530), "size": Vector2i(2, 2), "scale": PX},
	"tree_pine": {"path": "res://assets/sprites/world/tree_pine.svg", "w": 212, "ground": Vector2(106, 440), "size": Vector2i(1, 1), "scale": PX},
	"boulder": {"path": "res://assets/sprites/world/boulder.svg", "w": 172, "ground": Vector2(86, 100), "size": Vector2i(3, 2), "scale": 0.85},
	"bush": {"path": "res://assets/sprites/world/bush.svg", "w": 132, "ground": Vector2(66, 80), "size": Vector2i.ZERO, "scale": PX},
	"rocks": {"path": "res://assets/sprites/world/rocks.svg", "w": 112, "ground": Vector2(60, 32), "size": Vector2i.ZERO, "scale": PX},
}
const GATE_ROWS := [14, 15, 16, 17]
const START := Vector2i(2, 15)
const CENTER := Vector2i(15, 15)
## No trees or rocks within this many tiles of the center: the Mossback arena.
const ARENA_RADIUS := 4
const INNER_PROPS := [
	["tree_round", Vector2i(6, 5)], ["tree_round", Vector2i(21, 4)], ["tree_round", Vector2i(23, 22)],
	["tree_round", Vector2i(7, 22)], ["tree_round", Vector2i(17, 24)], ["tree_round", Vector2i(11, 3)],
	["tree_pine", Vector2i(4, 9)], ["tree_pine", Vector2i(9, 4)], ["tree_pine", Vector2i(11, 8)],
	["tree_pine", Vector2i(22, 9)], ["tree_pine", Vector2i(25, 13)], ["tree_pine", Vector2i(13, 24)],
	["tree_pine", Vector2i(5, 20)], ["tree_pine", Vector2i(26, 18)], ["tree_pine", Vector2i(17, 4)],
	["tree_pine", Vector2i(10, 20)], ["tree_pine", Vector2i(24, 7)], ["tree_pine", Vector2i(20, 26)],
	["boulder", Vector2i(20, 8)], ["boulder", Vector2i(7, 11)], ["boulder", Vector2i(21, 19)],
	["bush", Vector2i(3, 12)], ["bush", Vector2i(9, 18)], ["bush", Vector2i(14, 7)], ["bush", Vector2i(24, 15)],
	["bush", Vector2i(18, 21)], ["bush", Vector2i(6, 25)], ["bush", Vector2i(26, 25)], ["bush", Vector2i(12, 12)],
	["rocks", Vector2i(4, 14)], ["rocks", Vector2i(8, 17)], ["rocks", Vector2i(11, 13)], ["rocks", Vector2i(16, 9)],
	["rocks", Vector2i(23, 12)], ["rocks", Vector2i(14, 21)],
]

## Cell -> ground texture key; cells not listed are plain grass.
var ground: Dictionary[Vector2i, String] = {}


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	super()


func start_cell() -> Vector2i:
	return START


func _place_obstacles() -> void:
	_lay_ground()
	# Forest edge of round trees all around, open at the town gate on the west side.
	for i in range(0, MAP_SIZE.x, 2):
		_add_prop("tree_round", Vector2i(i, 0))
		_add_prop("tree_round", Vector2i(i, MAP_SIZE.y - 2))
		if i > 0 and i < MAP_SIZE.y - 2:
			_add_prop("tree_round", Vector2i(MAP_SIZE.x - 2, i))
			if not (i + 1 in GATE_ROWS or i in GATE_ROWS):
				_add_prop("tree_round", Vector2i(0, i))
	for p in INNER_PROPS:
		_add_prop(p[0], p[1])
	for npc_id in NpcDB.ids_on(scene_file_path):
		if NpcDB.is_present(npc_id):
			add_npc(npc_id)


## Dirt road from the gate to the arena, flower patches scattered over the grass.
func _lay_ground() -> void:
	for x in CENTER.x - 1:
		var y := CENTER.y + roundi(sin(x * 0.45) * 1.2)
		ground[Vector2i(x, y)] = "dirt"
		ground[Vector2i(x, y + 1)] = "dirt"
	for y in range(-1, 2):
		for x in range(-1, 2):
			ground[CENTER + Vector2i(x, y)] = "dirt"
	for y in MAP_SIZE.y:
		for x in MAP_SIZE.x:
			var c := Vector2i(x, y)
			if not ground.has(c) and _hash01(c) < 0.12:
				ground[c] = "flower"


## Puts a prop sprite under Units (so it y-sorts with characters) and blocks its footprint.
func _add_prop(kind: String, at: Vector2i) -> Sprite2D:
	var p: Dictionary = PROPS[kind]
	var tex: Texture2D = load(p.path)
	var k := tex.get_width() / float(p.w)  # Import scale of the SVG.
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.offset = -p.ground * k
	s.scale = Vector2.ONE * p.scale / k
	var size: Vector2i = p.size
	if size == Vector2i.ZERO:
		# Walk-through decoration: sort just behind a unit standing on the same tile.
		s.position = cell_to_world(at) + Vector2(0, -1)
	else:
		s.position = (cell_to_world(at) + cell_to_world(at + size - Vector2i.ONE)) / 2.0
		for y in size.y:
			for x in size.x:
				astar.set_point_solid(at + Vector2i(x, y))
	s.set_meta("prop", kind)
	var sway: float = {"tree_round": 5.0, "tree_pine": 4.0, "bush": 2.0}.get(kind, 0.0)
	if sway > 0.0:
		s.set_meta("sway", sway * k)
		s.add_to_group("wind_props")
	units.add_child(s)
	return s


func color_grade() -> Color:
	return Color(1.0, 1.02, 0.97)


func paint_ground(canvas: CanvasItem) -> void:
	for y in MAP_SIZE.y:
		for x in MAP_SIZE.x:
			var c := Vector2i(x, y)
			var poly := _diamond(c)
			var uvs := PackedVector2Array()
			for v in poly:
				uvs.append(v / TILE_TEX_SIZE)
			canvas.draw_colored_polygon(poly, Color.WHITE, uvs, TILE_TEX[ground.get(c, "grass")])


## Stable pseudo random 0..1 per cell, so the flower patches look the same every run.
func _hash01(c: Vector2i) -> float:
	var h := (c.x * 73856093) ^ (c.y * 19349663)
	return float(absi(h) % 1000) / 1000.0
