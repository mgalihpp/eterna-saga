class_name WorldSky
extends Node
## The look of a world map from its "atmosphere" block (MAP_SPEC.md): the colour grade of the map's LUT, drifting
## cloud shadows, a haze, light shafts in the forest, drizzle on the highland, and the particles that fly through
## the view (dust, petals, leaves, spores, fireflies at night ...). The day-night tint and the dungeon's darkness
## are GameFeel's CanvasModulate (the map hands it the colour through color_grade()).
## The three full-screen layers sit between the world (layer 0) and the HUD (Hud.HUD_LAYER):
## cloud shadows 3, haze 4, grade 5. Only the grade reads the screen.

const SHADER_DIR := "res://world/shaders/"
const LUT_DIR := "res://world/ground/luts/"
const OVERLAY_DIR := "res://world/ground/overlays/"
const PARTICLE_DIR := "res://world/ground/particles/"
const GRADE_LAYER := 5
const HAZE_LAYER := 4
const CLOUD_LAYER := 3
const GRADE_INTENSITY := 0.85
## Particles that fly through the view: amount, lifetime s, speed px/s, direction, spread deg, gravity, size, alpha, additive, night only.
const FLYERS := {
	"dust": {"amount": 26, "life": 7.0, "speed": [4.0, 12.0], "dir": Vector2(1, -0.2), "spread": 60.0, "grav": Vector2.ZERO, "size": [1.0, 2.0], "alpha": 0.35, "add": false, "night": false},
	"petal": {"amount": 18, "life": 9.0, "speed": [10.0, 26.0], "dir": Vector2(1, 0.5), "spread": 25.0, "grav": Vector2(4, 8), "size": [1.2, 2.0], "alpha": 0.9, "add": false, "night": false, "spin": 90.0},
	"leaf": {"amount": 14, "life": 9.0, "speed": [14.0, 34.0], "dir": Vector2(1, 0.45), "spread": 25.0, "grav": Vector2(6, 10), "size": [1.0, 1.6], "alpha": 0.9, "add": false, "night": false, "spin": 90.0},
	"feather": {"amount": 6, "life": 10.0, "speed": [6.0, 14.0], "dir": Vector2(1, 0.7), "spread": 40.0, "grav": Vector2(2, 6), "size": [0.8, 1.2], "alpha": 0.9, "add": false, "night": false, "spin": 60.0},
	"spore": {"amount": 22, "life": 8.0, "speed": [3.0, 8.0], "dir": Vector2(0, -1), "spread": 90.0, "grav": Vector2(0, -2), "size": [0.8, 1.5], "alpha": 0.7, "add": true, "night": false},
	"firefly": {"amount": 16, "life": 7.0, "speed": [3.0, 9.0], "dir": Vector2(0, -1), "spread": 180.0, "grav": Vector2.ZERO, "size": [0.9, 1.4], "alpha": 0.95, "add": true, "night": true},
	"mote": {"amount": 20, "life": 8.0, "speed": [2.0, 6.0], "dir": Vector2(0, -1), "spread": 180.0, "grav": Vector2.ZERO, "size": [0.7, 1.2], "alpha": 0.6, "add": true, "night": false},
}
## Particle ids of a map's atmosphere that the camera does not carry (the dungeon's drips come from its props).
const NOT_FLYERS := ["drip"]
const SHAFTS := 9
## A drizzle runs this long, then stops this long (s), both with some spread.
const DRIZZLE_ON := 80.0
const DRIZZLE_OFF := 130.0

var map: WorldMap
var atmosphere: Dictionary = {}
var camera: Camera2D
var grade: ColorRect
var clouds: ColorRect
var haze: ColorRect
var layers: Array[CanvasLayer] = []
var flyers: Dictionary = {}
var shafts: Array[Sprite2D] = []
var rain: CPUParticles2D
var raining := false
var _time := 0.0
var _rain_until := 0.0
var _rain_next := 40.0


func setup(m: WorldMap) -> void:
	map = m
	atmosphere = m.spec.atmosphere
	camera = m.player.get_node_or_null("Camera2D")
	if str(atmosphere.get("lut", "")) != "":
		grade = _screen_rect(GRADE_LAYER, "Grade", SHADER_DIR + "grade.gdshader")
		var mat := grade.material as ShaderMaterial
		mat.set_shader_parameter("lut", load(LUT_DIR + "%s.png" % atmosphere.lut))
		mat.set_shader_parameter("intensity", GRADE_INTENSITY)
	var c := float(atmosphere.get("cloud_shadows", 0.0))
	if c > 0.0:
		clouds = _screen_rect(CLOUD_LAYER, "CloudShadows", SHADER_DIR + "cloud_shadows.gdshader")
		var cm := clouds.material as ShaderMaterial
		cm.set_shader_parameter("shadow_tex", load(OVERLAY_DIR + "cloud_shadow_512.png"))
		cm.set_shader_parameter("strength", c)
		cm.set_shader_parameter("speed", 10.0 + 70.0 * c)
	var h := float(atmosphere.get("haze", 0.0))
	if h > 0.0:
		haze = _screen_rect(HAZE_LAYER, "Haze", SHADER_DIR + "haze.gdshader")
		var hm := haze.material as ShaderMaterial
		hm.set_shader_parameter("haze_tex", load(OVERLAY_DIR + "haze_512.png"))
		hm.set_shader_parameter("haze_color", Color.html(str(atmosphere.get("fog_color", "#d8c8b0"))))
		hm.set_shader_parameter("strength", h)
		if map.type == "dungeon":
			hm.set_shader_parameter("band_top", 0.55)
	for id: String in atmosphere.get("particles", []):
		if FLYERS.has(id) and camera != null:
			flyers[id] = _make_flyer(id)
	if bool(atmosphere.get("light_shafts", false)):
		_make_shafts()
	if str(atmosphere.get("weather", "")) == "drizzle" and camera != null:
		rain = _make_rain()
	apply_settings()


func _screen_rect(layer_no: int, node_name: String, shader_path: String) -> ColorRect:
	var layer := CanvasLayer.new()
	layer.layer = layer_no
	layer.name = node_name + "Layer"
	map.add_child(layer)
	layers.append(layer)
	var r := ColorRect.new()
	r.name = node_name
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load(shader_path) as Shader
	r.material = mat
	layer.add_child(r)
	return r


func _make_flyer(id: String) -> CPUParticles2D:
	var f: Dictionary = FLYERS[id]
	var p := CPUParticles2D.new()
	p.name = "Fly_" + id
	p.texture = load(PARTICLE_DIR + "%s.png" % id) as Texture2D
	p.amount = int(f.amount)
	p.lifetime = float(f.life)
	p.preprocess = float(f.life)
	p.local_coords = false
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(760, 440)
	p.direction = f.dir
	p.spread = float(f.spread)
	p.gravity = f.grav
	p.initial_velocity_min = float(f.speed[0])
	p.initial_velocity_max = float(f.speed[1])
	p.scale_amount_min = float(f.size[0])
	p.scale_amount_max = float(f.size[1])
	var spin := float(f.get("spin", 0.0))
	p.angular_velocity_min = -spin
	p.angular_velocity_max = spin
	p.color = Color(1, 1, 1, float(f.alpha))
	p.z_index = 90
	if bool(f.add):
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		p.material = m
	camera.add_child(p)
	return p


func _make_rain() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = "Drizzle"
	p.texture = load(PARTICLE_DIR + "rain_streak.png") as Texture2D
	p.amount = 90
	p.lifetime = 0.9
	p.local_coords = false
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(760, 440)
	p.direction = Vector2(-0.25, 1)
	p.spread = 4.0
	p.initial_velocity_min = 520.0
	p.initial_velocity_max = 640.0
	p.rotation = deg_to_rad(15.0)
	p.color = Color(0.85, 0.92, 1.0, 0.45)
	p.z_index = 90
	p.emitting = false
	camera.add_child(p)
	return p


## Light shafts of Hutan Getah: warm beams on the ground of the forest clearings (open 3x3 patches of walkable cells).
func _make_shafts() -> void:
	var tex := load(OVERLAY_DIR + "light_shaft.png") as Texture2D
	var meta: Dictionary = WorldData.ground_table().get("light_shaft", {})
	var anchor := Vector2(float(meta.anchor[0]), float(meta.anchor[1])) if not meta.is_empty() else Vector2(60, 560)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map.map_id)
	var tries := 0
	while shafts.size() < SHAFTS and tries < 4000:
		tries += 1
		var c := Vector2i(rng.randi_range(6, map.map_size.x - 7), rng.randi_range(6, map.map_size.y - 7))
		if not _open(c, 2) or map.is_safe(c):
			continue
		var s := Sprite2D.new()
		s.texture = tex
		s.centered = false
		s.offset = -anchor
		s.position = map.cell_to_world(c)
		s.z_index = 15
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		s.material = m
		s.modulate = Color(1, 0.95, 0.75, 0.0)
		s.set_meta("phase", rng.randf() * TAU)
		map.add_child(s)
		shafts.append(s)


func _open(c: Vector2i, r: int) -> bool:
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			if not map.is_walkable(c + Vector2i(x, y)):
				return false
	return true


## Switches every part on or off by the Pengaturan toggles.
func apply_settings() -> void:
	for l in layers:
		l.visible = GameSettings.grading
	for id in flyers:
		var p: CPUParticles2D = flyers[id]
		p.visible = GameSettings.particles
		p.emitting = GameSettings.particles and (not bool(FLYERS[id].night) or is_night())
	if rain != null:
		rain.visible = GameSettings.particles
	for s in shafts:
		s.visible = GameSettings.grading


## True between dusk and dawn of the day-night cycle of GameFeel.
func is_night() -> bool:
	if map.feel == null or not map.has_daylight():
		return false
	return map.feel.clock >= 0.56 and map.feel.clock <= 0.94


func _process(delta: float) -> void:
	_time += delta
	if camera != null and (clouds != null or haze != null):
		var vp := map.get_viewport().get_visible_rect().size
		var zoom := camera.zoom.x
		var top_left := camera.get_screen_center_position() - vp / (2.0 * zoom)
		for r in [clouds, haze]:
			if r != null:
				var m := (r as ColorRect).material as ShaderMaterial
				m.set_shader_parameter("camera_offset", top_left)
				m.set_shader_parameter("zoom", zoom)
	var night := is_night()
	for id in flyers:
		if bool(FLYERS[id].night):
			(flyers[id] as CPUParticles2D).emitting = GameSettings.particles and night
	for s in shafts:
		var wave := 0.5 + 0.5 * sin(_time * 0.35 + float(s.get_meta("phase")))
		var dim := 0.0 if night else 1.0
		s.modulate.a = lerpf(s.modulate.a, (0.1 + 0.2 * wave) * dim, minf(delta * 2.0, 1.0))
	if rain != null:
		_drizzle()


func _drizzle() -> void:
	if not raining and _time >= _rain_next:
		raining = true
		_rain_until = _time + DRIZZLE_ON * randf_range(0.7, 1.3)
	elif raining and _time >= _rain_until:
		raining = false
		_rain_next = _time + DRIZZLE_OFF * randf_range(0.7, 1.3)
	rain.emitting = raining and GameSettings.particles
