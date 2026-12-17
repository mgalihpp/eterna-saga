class_name WorldProps
extends Node
## Everything a world map stands on its ground: the sprites of buildings, landmarks, props and dungeon pieces
## (y-sorted with the units), plus what those pieces bring with them: animation strips, fade-out when the player
## walks behind a tall piece, lights, particle emitters and sound loops. Lights, emitters and sound loops are
## only data until the player is near; a small pool of real nodes serves the closest ones (so Valcrest's 344
## windows and lamps and Hutan Getah's 569 leaf emitters cost no more than a handful).

const PX_SCALE := 0.5
## Lights and emitters this far from the camera (px) are not made.
const LIGHT_RANGE := 1300.0
const EMITTER_RANGE := 900.0
const LIGHT_POOL := 24
const EMITTER_POOL := 20
## A piece that stands in front of the player and covers him fades to this alpha, in about 0.15 s.
const FADED_ALPHA := 0.3
const FADE_SPEED := 4.7
## Only pieces at least this tall (px on screen) can cover a unit.
const FADE_MIN_HEIGHT := 56.0
## Where on a unit's body the cover test looks, above its feet (px): the chest and the head.
const COVER_POINTS: Array[float] = [-22.0, -52.0]
## Pieces are bucketed by their foot on a grid this big (px).
const FADE_BUCKET := 256
## How far (buckets) around a unit pieces are looked at.
const FADE_BUCKET_REACH := 2
const FADE_CHECK_SEC := 0.05
const NIGHT_LIGHT_BELOW := 0.75
## Props that are part of the ground plan (they have a footprint or run along it): they turn with the ground when the
## camera turns, like buildings, walls and dungeon pieces. Every other prop is a single thing standing up (a tree, a lamp,
## a barrel) and is stood back upright by the camera.
const GROUND_BOUND := ["fence_x", "fence_y", "hedge", "stall_a", "stall_b", "well", "haycart", "slate_cliff", "windmill_ruin", "sap_vat", "bench", "log_fallen", "slate_rock_s", "slate_rock_m", "slate_rock_l", "flower_bed", "warp_portal", "tall_grass", "wildflower", "reed", "fern", "mushroom_cluster"]
## Colour, radius (px) and energy of a light the map gives by cell.
const MAP_LIGHTS := {
	"lamp": {"radius": 150.0, "energy": 0.8},
	"torch": {"radius": 120.0, "energy": 0.8},
	"magic": {"radius": 90.0, "energy": 0.7},
}
## Light kinds that only burn after dark in a map with a day.
const DAYLIGHT_OFF := ["window", "lamp"]

var map: WorldMap
## Sprites that play a strip: [Sprite2D, frames, ms].
var anims: Array = []
## Pieces tall enough to cover a unit: {sprite, rect (world px), alpha, mask (opaque pixels), k}.
var fades: Array = []
var _fade_buckets: Dictionary = {}
## Pieces that are see-through or turning so, back to opaque once nothing covers a unit behind them.
var _fade_active: Array = []
var _fade_clock := 0.0
var _masks: Dictionary = {}
## Light sources: {pos, color, radius, energy, kind}.
var lights: Array[Dictionary] = []
## Particle emitters: {pos, kind}.
var emitters: Array[Dictionary] = []
## Sound loops: {pos, id, db, dist, bus}.
var loops: Array[Dictionary] = []
## How many pieces of each asset were placed (tests).
var placed: Dictionary = {}
## Brightness above which the town lamps are off, 0..1 (set by the map from the day-night tint).
var daylight := 0.0

var _light_nodes: Array[PointLight2D] = []
var _light_tex: GradientTexture2D
var _emitter_nodes: Array[CPUParticles2D] = []
var _emitter_slots: Array[int] = []
var _light_clock := 0.0
var _emit_clock := 0.0
var _clock := 0.0
var _sway_done: Dictionary = {}


## One art piece on its cell. `cell` is the min corner of its footprint.
func add(group: String, asset: String, cell: Vector2i) -> Sprite2D:
	var meta := WorldData.asset(group, asset)
	if meta.is_empty():
		push_error("WorldProps: unknown %s/%s" % [group, asset])
		return null
	var file2x := str(meta.get("file2x", ""))
	var use_2x := file2x != "" and ResourceLoader.exists(WorldData.ART % [group, file2x])
	var tex := WorldData.art_texture(group, file2x if use_2x else str(meta.file))
	var k := PX_SCALE if use_2x else 1.0
	var foot := int(meta.foot)
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.offset = -Vector2(float(meta.anchor[0]), float(meta.anchor[1])) / k
	s.scale = Vector2.ONE * k
	var anim: Variant = meta.get("anim")
	if anim is Dictionary:
		s.hframes = int(anim.frames)
	if foot == 1 and str(meta.blocks) == "none":
		s.position = map.cell_to_world(cell) + Vector2(0, -1)
	else:
		s.position = (map.cell_to_world(cell) + map.cell_to_world(cell + Vector2i.ONE * (foot - 1))) / 2.0
	s.z_index = int(meta.get("z_index", 0))
	s.name = "%s_%d_%d" % [asset, cell.x, cell.y]
	s.set_meta("asset", asset)
	if group == "props" and not asset in GROUND_BOUND:
		s.set_meta("billboard", true)
	map.units.add_child(s)
	placed[asset] = int(placed.get(asset, 0)) + 1
	if anim is Dictionary:
		anims.append([s, int(anim.frames), float(anim.ms)])
	var sway := float(meta.get("sway", 0.0))
	if sway > 0.0:
		s.set_meta("world_sway", snappedf(sway * 6.0 / k, 0.1))
		s.add_to_group("wind_props")
	_register_cover(s, tex, k, anim is Dictionary, str(meta.get("blocks", "")))
	for l: Dictionary in meta.get("lights", []):
		lights.append({
			"pos": s.position + Vector2(float(l.at[0]), float(l.at[1])),
			"color": Color.html(str(l.color)),
			"radius": float(l.get("radius", 100.0)),
			"energy": float(l.get("energy", 0.8)),
			"kind": str(l.get("kind", "lamp")),
		})
	for e: Dictionary in meta.get("emitters", []):
		emitters.append({"pos": s.position + Vector2(float(e.at[0]), float(e.at[1])), "kind": str(e.kind)})
	if meta.get("sound") != null and str(meta.sound) != "":
		add_loop(str(meta.sound), s.position + Vector2(0, -20), cell)
	return s


## A flat ground decal (cracks, tracks, puddles) on the ground layer, below everything that stands.
func add_decal(asset: String, cell: Vector2i, parent: Node2D) -> Sprite2D:
	var meta: Dictionary = WorldData.ground_table().get(asset, {})
	if meta.is_empty():
		push_error("WorldProps: unknown decal %s" % asset)
		return null
	var file2x := str(meta.get("file2x", ""))
	var use_2x := file2x != "" and ResourceLoader.exists("res://world/ground/" + file2x)
	var s := Sprite2D.new()
	s.texture = load("res://world/ground/" + (file2x if use_2x else str(meta.file))) as Texture2D
	var k := PX_SCALE if use_2x else 1.0
	s.centered = false
	s.offset = -Vector2(float(meta.anchor[0]), float(meta.anchor[1])) / k
	s.scale = Vector2.ONE * k
	var foot := int(meta.get("foot", 2))
	s.position = (map.cell_to_world(cell) + map.cell_to_world(cell + Vector2i.ONE * (foot - 1))) / 2.0
	parent.add_child(s)
	return s


## Sound loop settings of the audio pack (AUDIO_NOTES.md): volume dB, reach px, attenuation.
const LOOP_SETTINGS := {
	"loop_fountain": {"db": 0.0, "dist": 900.0},
	"loop_forge": {"db": -2.0, "dist": 700.0},
	"loop_torch": {"db": -8.0, "dist": 300.0},
	"loop_warp": {"db": -4.0, "dist": 400.0},
	"loop_canal": {"db": -2.0, "dist": 600.0},
	"loop_drip": {"db": -4.0, "dist": 400.0},
	"loop_seal_hum": {"db": -6.0, "dist": 500.0},
	"loop_frogs": {"db": -3.0, "dist": 700.0},
	"loop_windmill": {"db": -4.0, "dist": 600.0},
	"loop_market": {"db": -3.0, "dist": 800.0},
}
const SEWER_LOOPS := ["loop_torch", "loop_drip", "loop_seal_hum"]


func add_loop(id: String, pos: Vector2, _cell := Vector2i.ZERO) -> void:
	var st: Dictionary = LOOP_SETTINGS.get(id, {"db": -4.0, "dist": 500.0})
	var bus := "Sewer" if map.reverb == "sewer" and id in SEWER_LOOPS else "Ambience"
	loops.append({"pos": pos, "id": id, "db": float(st.db), "dist": float(st.dist), "bus": bus})


## Extra light of the map spec, by cell.
func add_map_light(cell: Vector2i, kind: String, color: String) -> void:
	var st: Dictionary = MAP_LIGHTS.get(kind, MAP_LIGHTS.magic)
	lights.append({
		"pos": map.cell_to_world(cell) + Vector2(0, -40),
		"color": Color.html(color),
		"radius": float(st.radius),
		"energy": float(st.energy),
		"kind": kind,
	})


func _ready() -> void:
	set_process(true)


func _process(delta: float) -> void:
	_clock += delta
	_animate()
	_fade(delta)
	_light_clock -= delta
	if _light_clock <= 0.0:
		_light_clock = 0.25
		_update_lights()
	_emit_clock -= delta
	if _emit_clock <= 0.0:
		_emit_clock = 0.5
		_update_emitters()


func _animate() -> void:
	var view := map.view_rect.grow(300.0)
	var ms := _clock * 1000.0
	for a: Array in anims:
		var s: Sprite2D = a[0]
		if view.has_point(s.position):
			s.frame = int(ms / float(a[2])) % int(a[1])


## Remembers a tall piece so it can fade when it stands between the camera and a unit: its drawn rectangle on the
## map, and which of its pixels are opaque (so the empty corners of a tree's picture never fade anything).
func _register_cover(s: Sprite2D, tex: Texture2D, k: float, animated: bool, blocks: String) -> void:
	if animated or tex == null or s.get_meta("asset", "") == "warp_portal":
		return
	var size := tex.get_size() * k
	if size.y < FADE_MIN_HEIGHT:
		return
	var rect := Rect2(s.position + s.offset * s.scale, size)
	var f := {"sprite": s, "rect": rect, "alpha": 1.0, "mask": _mask_of(tex), "k": k, "wants": false, "tex_size": tex.get_size()}
	fades.append(f)
	var key := _bucket_of(s.position)
	if not _fade_buckets.has(key):
		_fade_buckets[key] = []
	(_fade_buckets[key] as Array).append(f)


func _bucket_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / FADE_BUCKET), floori(p.y / FADE_BUCKET))


func _mask_of(tex: Texture2D) -> Image:
	if not _masks.has(tex):
		var img := tex.get_image()
		if img != null and img.is_compressed():
			img.decompress()
		_masks[tex] = img
	return _masks[tex]


## Is the point drawn over by an opaque pixel of this piece?
func _covers(f: Dictionary, p: Vector2) -> bool:
	var s: Sprite2D = f.sprite
	# The picture's own pixel under the point (the piece may be turned back upright by the camera).
	var px := s.to_local(p) - s.offset
	var size: Vector2 = f.tex_size
	if px.x < 0.0 or px.y < 0.0 or px.x >= size.x or px.y >= size.y:
		return false
	var mask: Image = f.mask
	if mask == null:
		return true
	return mask.get_pixel(int(px.x), int(px.y)).a > 0.16


## The pieces that cover a unit's body from the camera (they stand in front of it and draw over it).
func covering(unit: Node2D) -> Array:
	var out: Array = []
	if unit == null or not is_instance_valid(unit):
		return out
	var b := _bucket_of(unit.position)
	for dx in range(-FADE_BUCKET_REACH, FADE_BUCKET_REACH + 1):
		for dy in range(-FADE_BUCKET_REACH, FADE_BUCKET_REACH + 1):
			var list: Variant = _fade_buckets.get(b + Vector2i(dx, dy))
			if list == null:
				continue
			for f: Dictionary in list:
				var s: Sprite2D = f.sprite
				if s.position.y <= unit.position.y:
					continue
				for h in COVER_POINTS:
					if _covers(f, unit.to_global(Vector2(0, h))):
						out.append(f)
						break
	return out


func _fade(delta: float) -> void:
	if fades.is_empty() or map.player == null:
		return
	_fade_clock -= delta
	if _fade_clock <= 0.0:
		_fade_clock = FADE_CHECK_SEC
		for f: Dictionary in _fade_active:
			f.wants = false
		if GameSettings.occlusion:
			var units: Array = [map.player]
			var t: Unit = map.player.target
			if t != null and is_instance_valid(t) and not t.dead:
				units.append(t)
			for u in units:
				for f: Dictionary in covering(u):
					f.wants = true
					if not _fade_active.has(f):
						_fade_active.append(f)
	for i in range(_fade_active.size() - 1, -1, -1):
		var f: Dictionary = _fade_active[i]
		var s: Sprite2D = f.sprite
		var a := move_toward(float(f.alpha), FADED_ALPHA if f.wants else 1.0, delta * FADE_SPEED)
		f.alpha = a
		s.modulate.a = a
		if a >= 1.0 and not f.wants:
			_fade_active.remove_at(i)


## The alpha of the fading piece at `asset` standing nearest to a cell (tests).
func faded_alpha(sprite: Sprite2D) -> float:
	for f: Dictionary in fades:
		if f.sprite == sprite:
			return float(f.alpha)
	return 1.0


func _camera_pos() -> Vector2:
	return map.player.position if map.player != null else Vector2.ZERO


func _light_texture() -> GradientTexture2D:
	if _light_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.5, Color(1, 1, 1, 0.45))
		_light_tex = GradientTexture2D.new()
		_light_tex.gradient = g
		_light_tex.fill = GradientTexture2D.FILL_RADIAL
		_light_tex.fill_from = Vector2(0.5, 0.5)
		_light_tex.fill_to = Vector2(1.0, 0.5)
		_light_tex.width = 256
		_light_tex.height = 256
	return _light_tex


## Which lights burn: windows and lamps of a town only after dark, everything else always.
func light_on(l: Dictionary) -> bool:
	if map.has_daylight() and str(l.kind) in DAYLIGHT_OFF:
		return daylight < NIGHT_LIGHT_BELOW
	return true


func _update_lights() -> void:
	if not GameSettings.grading:
		for n in _light_nodes:
			n.enabled = false
		return
	var cam := _camera_pos()
	var near: Array[Dictionary] = []
	for l in lights:
		if (l.pos as Vector2).distance_to(cam) <= LIGHT_RANGE and light_on(l):
			near.append(l)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.pos as Vector2).distance_to(cam) < (b.pos as Vector2).distance_to(cam))
	while _light_nodes.size() < mini(near.size(), LIGHT_POOL):
		var n := PointLight2D.new()
		n.texture = _light_texture()
		n.shadow_enabled = false
		n.enabled = false
		map.add_child(n)
		_light_nodes.append(n)
	for i in _light_nodes.size():
		var n := _light_nodes[i]
		if i < near.size():
			var l: Dictionary = near[i]
			n.position = l.pos
			n.color = l.color
			n.energy = float(l.energy)
			n.texture_scale = float(l.radius) / 128.0
			n.enabled = true
		else:
			n.enabled = false


## How many lights are on at this moment (tests and the FPS check).
func lights_on() -> int:
	var n := 0
	for node in _light_nodes:
		if node.enabled:
			n += 1
	return n


func _update_emitters() -> void:
	var on := GameSettings.particles
	var cam := _camera_pos()
	var near: Array[int] = []
	if on:
		var dists: Array = []
		for i in emitters.size():
			var d := (emitters[i].pos as Vector2).distance_to(cam)
			if d <= EMITTER_RANGE:
				dists.append([d, i])
		dists.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for i in mini(dists.size(), EMITTER_POOL):
			near.append(dists[i][1])
	while _emitter_nodes.size() < mini(near.size(), EMITTER_POOL):
		var p := CPUParticles2D.new()
		p.emitting = false
		p.z_index = 20
		map.add_child(p)
		_emitter_nodes.append(p)
		_emitter_slots.append(-1)
	# Keep emitters that are still near where they are; give the free nodes to the new ones.
	var taken := {}
	for i in _emitter_nodes.size():
		if _emitter_slots[i] in near:
			taken[_emitter_slots[i]] = true
		else:
			_emitter_slots[i] = -1
	var todo: Array[int] = []
	for e in near:
		if not taken.has(e):
			todo.append(e)
	for i in _emitter_nodes.size():
		if _emitter_slots[i] == -1:
			if todo.is_empty():
				_emitter_nodes[i].emitting = false
				continue
			_emitter_slots[i] = todo.pop_back()
			_setup_emitter(_emitter_nodes[i], emitters[_emitter_slots[i]])


## How many particle emitters are running right now.
func emitters_on() -> int:
	var n := 0
	for p in _emitter_nodes:
		if p.emitting:
			n += 1
	return n


static func _setup_emitter(p: CPUParticles2D, e: Dictionary) -> void:
	var kind: String = e.kind
	var tex_file: String = {"steam": "smoke"}.get(kind, kind)
	p.texture = load("res://world/ground/particles/%s.png" % tex_file) as Texture2D
	p.position = e.pos
	p.local_coords = false
	p.amount = 6
	p.lifetime = 2.0
	p.direction = Vector2(0, -1)
	p.spread = 25.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 8.0
	p.initial_velocity_max = 20.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.0
	p.angular_velocity_min = 0.0
	p.angular_velocity_max = 0.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_POINT
	p.color = Color(1, 1, 1, 0.8)
	var m: CanvasItemMaterial = null
	match kind:
		"smoke", "steam":
			p.amount = 5
			p.lifetime = 3.2
			p.initial_velocity_min = 10.0
			p.initial_velocity_max = 18.0
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.2
			p.color = Color(0.9, 0.88, 0.85, 0.5)
		"spark":
			p.amount = 5
			p.lifetime = 0.8
			p.spread = 60.0
			p.gravity = Vector2(0, 90)
			p.initial_velocity_min = 25.0
			p.initial_velocity_max = 55.0
			p.scale_amount_min = 0.4
			p.scale_amount_max = 0.8
			m = CanvasItemMaterial.new()
			m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		"drip":
			p.amount = 1
			p.lifetime = 1.4
			p.direction = Vector2(0, 1)
			p.spread = 0.0
			p.gravity = Vector2(0, 260)
			p.initial_velocity_min = 0.0
			p.initial_velocity_max = 0.0
			p.explosiveness = 0.0
		"splash":
			p.amount = 4
			p.lifetime = 0.9
			p.spread = 40.0
			p.gravity = Vector2(0, 60)
			p.initial_velocity_min = 20.0
			p.initial_velocity_max = 40.0
		"leaf", "feather":
			p.amount = 3
			p.lifetime = 5.0
			p.direction = Vector2(0.4, 1)
			p.spread = 30.0
			p.gravity = Vector2(3, 8)
			p.initial_velocity_min = 8.0
			p.initial_velocity_max = 16.0
			p.angular_velocity_min = -90.0
			p.angular_velocity_max = 90.0
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 60.0
		"spore", "mote", "firefly":
			p.amount = 4
			p.lifetime = 5.0
			p.direction = Vector2(0, -1)
			p.spread = 180.0
			p.initial_velocity_min = 3.0
			p.initial_velocity_max = 9.0
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 40.0
			m = CanvasItemMaterial.new()
			m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = m
	p.restart()
	p.emitting = true
