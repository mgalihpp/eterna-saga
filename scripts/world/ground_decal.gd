class_name GroundDecal
extends Node2D
## Danger marker painted on the ground under a boss skill (lives in MovementMap.decals,
## drawn above the tiles and below every unit). It covers exactly `cells`: the same list the
## skill checks for damage, so what you see is what hits.
## A telegraph fills up from the middle of each tile while the wind-up runs, so the moment
## it is full is the moment the skill lands. Styles add a hint of the skill's shape:
## "line" chevrons (charge), "circle" ring (spore cloud), "cone" cracks (root slam),
## "burst" a fading flash for the impact itself.

var map: MovementMap
var cells: Array[Vector2i] = []
var color := Color.RED
var duration := 1.0
var style := "line"
## Where the skill comes from (the boss's feet) and which way it points, in grid steps.
var origin := Vector2.ZERO
var dir := Vector2i.ZERO

var _t := 0.0
var _cell_set := {}


func _ready() -> void:
	for c in cells:
		_cell_set[c] = true


func progress() -> float:
	return clampf(_t / duration, 0.0, 1.0)


func _process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var p := progress()
	if style == "burst":
		var fade := 1.0 - p
		for c in cells:
			draw_colored_polygon(map._diamond(c), Color(color, 0.55 * fade))
		return
	var pulse := 0.5 + 0.5 * sin(_t * 18.0)
	for c in cells:
		draw_colored_polygon(map._diamond(c), Color(color, 0.16 + 0.08 * pulse))
		# Inner fill grows from the tile center to the full tile as the wind-up runs out.
		var center := map.cell_to_world(c)
		var full := map._diamond(c)
		var grown := PackedVector2Array()
		for v in full:
			grown.append(center + (v - center) * p)
		draw_colored_polygon(grown, Color(color, 0.35))
	_draw_border(Color(color.lightened(0.3), 0.9))
	match style:
		"line": _draw_chevrons()
		"circle": _draw_ring()
		"cone": _draw_cracks()


## Outline of the whole marked area: every tile edge that has no marked neighbor behind it.
func _draw_border(line: Color) -> void:
	var hw := MovementMap.TILE_SIZE.x / 2.0
	var hh := MovementMap.TILE_SIZE.y / 2.0
	for c in cells:
		var w := map.cell_to_world(c)
		var top := w + Vector2(0, -hh)
		var right := w + Vector2(hw, 0)
		var bottom := w + Vector2(0, hh)
		var left := w + Vector2(-hw, 0)
		if not _cell_set.has(c + Vector2i(0, -1)):
			draw_line(top, right, line, 2.0)
		if not _cell_set.has(c + Vector2i(1, 0)):
			draw_line(right, bottom, line, 2.0)
		if not _cell_set.has(c + Vector2i(0, 1)):
			draw_line(bottom, left, line, 2.0)
		if not _cell_set.has(c + Vector2i(-1, 0)):
			draw_line(left, top, line, 2.0)


func _draw_chevrons() -> void:
	var step := map.cell_to_world(dir) - map.cell_to_world(Vector2i.ZERO)
	var fwd := step.normalized()
	var side := fwd.orthogonal() * 9.0
	for c in cells:
		var tip := map.cell_to_world(c) + fwd * 7.0
		draw_polyline(PackedVector2Array([tip - fwd * 12.0 + side, tip, tip - fwd * 12.0 - side]), Color(1, 1, 1, 0.8), 3.0)


func _draw_ring() -> void:
	# A grid circle of r tiles is an ellipse r * 64 / sqrt(2) px wide (half width) on screen.
	var from := map.world_to_cell(origin)
	var r := 0.0
	for c in cells:
		r = maxf(r, roundf(Vector2(c - from).length()))
	draw_set_transform(origin, 0.0, Vector2(1.0, 0.5))
	draw_arc(Vector2.ZERO, (r + 0.5) * MovementMap.TILE_SIZE.x / sqrt(2.0), 0, TAU, 48, Color(color.lightened(0.5), 0.9), 3.0)
	draw_set_transform(Vector2.ZERO)


## Jagged cracks from the boss's feet out to the far tiles of the cone.
func _draw_cracks() -> void:
	var crack := Color(0.25, 0.15, 0.05, 0.9)
	for c in cells:
		var w := map.cell_to_world(c)
		if absi(c.x - map.world_to_cell(origin).x) < 3 and absi(c.y - map.world_to_cell(origin).y) < 3:
			continue  # Only the outer ring of tiles gets a crack, so it reads as a fan.
		var pts := PackedVector2Array([origin])
		var side := (w - origin).orthogonal().normalized()
		for i in range(1, 6):
			var along := origin.lerp(w, i / 6.0)
			var jitter := ((c.x * 31 + c.y * 17 + i * 13) % 9 - 4) * 2.2
			pts.append(along + side * jitter)
		pts.append(w)
		# Grows out from the boss as the wind-up runs.
		var shown := maxi(2, ceili(pts.size() * progress()))
		draw_polyline(pts.slice(0, shown), crack, 2.5)
		draw_polyline(pts.slice(0, shown), Color(0.9, 0.6, 0.25, 0.5), 1.0)
