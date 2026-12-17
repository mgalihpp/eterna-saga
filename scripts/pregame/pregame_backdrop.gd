class_name PregameBackdrop
extends Control
## The title screen's meadow (res://ui/title/bg) behind every pre-game screen: four parallax layers and drifting clouds,
## sized to cover the window. It lives as long as the flow does, so changing screen never reloads it.

const DIR := "res://ui/title/"
const BG := Vector2(2560, 1080)
const OVERSCAN := 1.05
const PARALLAX := {"Sky": 4.0, "Clouds": 6.0, "Far": 8.0, "Mid": 16.0, "Near": 28.0}
## [file, x, y, scale, speed px/s]
const CLOUDS := [["cloud_c", 520, 120, 1.0, 9.0], ["cloud_a", 1760, 80, 1.0, 12.0], ["cloud_b", 1180, 250, 0.9, 14.0],
	["cloud_b", 2240, 300, 0.75, 10.0], ["cloud_a", 120, 330, 0.7, 8.0]]

var layers: Dictionary = {}
var clouds: Array[Sprite2D] = []
var world: Control
var bg_scale := 1.0
var parallax := Vector2.ZERO
var mouse_mode := false


func _init() -> void:
	name = "Backdrop"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	world = Control.new()
	world.name = "World"
	world.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world.size = BG
	add_child(world)
	for layer in ["Sky", "Clouds", "Far", "Mid", "Near"]:
		var n: CanvasItem
		if layer == "Clouds":
			n = Node2D.new()
		else:
			var t := TextureRect.new()
			t.texture = load(DIR + "bg/bg_%s@2x.png" % layer.to_lower())
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_SCALE
			t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			t.size = BG
			n = t
		n.name = layer
		world.add_child(n)
		layers[layer] = n
	for c: Array in CLOUDS:
		var s := Sprite2D.new()
		s.texture = load(DIR + "bg/%s@2x.png" % c[0])
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		s.centered = false
		s.scale = Vector2.ONE * float(c[3]) * 0.5
		s.position = Vector2(c[1], c[2])
		layers["Clouds"].add_child(s)
		clouds.append(s)


func fit(vs: Vector2) -> void:
	bg_scale = maxf(vs.x / BG.x, vs.y / BG.y) * OVERSCAN
	world.scale = Vector2.ONE * bg_scale
	world.position = (vs - BG * bg_scale) * 0.5


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse_mode = true


func _process(delta: float) -> void:
	var vs := get_viewport_rect().size
	var target := Vector2.ZERO
	if mouse_mode:
		target = -((get_local_mouse_position() / vs) - Vector2(0.5, 0.5)).clampf(-0.5, 0.5) * 2.0
	parallax = parallax.lerp(target, 1.0 - exp(-6.0 * delta))
	for layer: String in PARALLAX:
		(layers[layer] as CanvasItem).set("position", parallax * float(PARALLAX[layer]) / bg_scale)
	for i in clouds.size():
		var c := clouds[i]
		c.position.x += float(CLOUDS[i][4]) * delta
		if c.position.x > BG.x:
			c.position.x = -c.texture.get_width() * c.scale.x
