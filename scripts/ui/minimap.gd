class_name Minimap
extends Control
## Top-down minimap of the map grid: walkable cells green, blocked cells dark, the player a white dot,
## monsters red, NPCs purple. Zoom 1 shows the whole map; higher zoom follows the player.

var map: MovementMap
var zoom := 1
var _t := 0.0


func _init(m: MovementMap, side: float) -> void:
	map = m
	size = Vector2(side, side)
	custom_minimum_size = size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func zoom_in() -> void:
	zoom = mini(zoom + 1, 4)
	queue_redraw()


func zoom_out() -> void:
	zoom = maxi(zoom - 1, 1)
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if _t >= 0.25:
		_t = 0.0
		queue_redraw()


const GRASS := Color("#8cc46a")
const DIRT := Color("#d8b078")
const TREE := Color("#4e8a3a")
const TREE_LIGHT := Color("#689e4e")
const OUTLINE := Color("#2a1810")


## Soft look of the design page: flat light green, dark round bushes where the map is blocked, a tan path,
## small outlined dots (red monsters, purple NPCs) and a white arrow for the player.
func _draw() -> void:
	if map == null or not is_instance_valid(map.player):
		return
	var cells := Vector2(MovementMap.MAP_SIZE)
	var view := cells / float(zoom)
	var center := Vector2(map.player.cell)
	var origin := (center - view / 2.0).clamp(Vector2.ZERO, cells - view)
	var px := size.x / view.x
	draw_rect(Rect2(Vector2.ZERO, size), GRASS)
	var ground: Variant = map.get("ground")
	if ground is Dictionary:
		for c: Vector2i in ground:
			if ground[c] == "dirt":
				draw_circle((Vector2(c) - origin + Vector2(0.5, 0.5)) * px, px * 0.95, DIRT)
	for x in MovementMap.MAP_SIZE.x:
		for y in MovementMap.MAP_SIZE.y:
			if not map.is_walkable(Vector2i(x, y)):
				var p := (Vector2(x, y) - origin + Vector2(0.5, 0.5)) * px
				draw_circle(p, px * (0.62 if (x * 7 + y * 3) % 3 else 0.5), TREE if (x + y) % 2 == 0 else TREE_LIGHT)
	for u in map.units.get_children():
		var c: Vector2 = Vector2(map.world_to_cell(u.position))
		var p := (c - origin + Vector2(0.5, 0.5)) * px
		if u is Monster and not u.dead:
			draw_circle(p, 3.6, OUTLINE)
			draw_circle(p, 2.6, Color("#e85a3a"))
		elif u is Npc:
			draw_circle(p, 5.4, OUTLINE)
			draw_circle(p, 4.4, Color("#c8a0ff"))
	var pp := (center - origin + Vector2(0.5, 0.5)) * px
	var arrow := PackedVector2Array([pp + Vector2(-3, -5), pp + Vector2(-3, 7), pp + Vector2(0, 4), pp + Vector2(4, 8), pp + Vector2(6, 6), pp + Vector2(2, 2), pp + Vector2(7, 1)])
	draw_colored_polygon(arrow, Color.WHITE)
	draw_polyline(arrow + PackedVector2Array([arrow[0]]), OUTLINE, 1.3)
