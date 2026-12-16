class_name GroundLayer
extends Node2D
## The map's ground tiles, drawn once (they never change while playing) and shown behind the map's own
## per-frame overlay (hover, path, target rings). Call redraw() after the ground changes.

var map: MovementMap


func _draw() -> void:
	if map != null:
		map.paint_ground(self)


func redraw() -> void:
	queue_redraw()
