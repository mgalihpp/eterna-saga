class_name WorldMap
extends MovementMap
## A map of the world pack (Valcrest, Padang Embun, Hutan Getah, Lereng Sabak, Saluran Bawah F1 and F2), built from
## res://data/maps/<map_id>.json: its size, collision rows, baked ground chunks, art objects and decals, NPCs,
## warps, zones (safe, music, sound), monster spawn rules and atmosphere. One scene per map sets map_id; the scene
## path is the key the save, the Pigeon Gate and the NPCs use. Same controls as every other map.
## Walking onto an enabled warp fades out, saves the arrival spot and loads the next map; a disabled warp (a road to
## a town that does not exist yet) stays blocked and says so when clicked.

signal warped(warp: Dictionary)

const FADE_SEC := 0.25
const VEIL_LAYER := 20
const CLEAR_COLOR := Color("#121812")
## Seconds between two checks of the time of day (lamps, ambience).
const DAY_TICK := 1.0
const CLOSED_MSG_GAP_MSEC := 1200
## Tiles with a surface other than grass show as path on the minimap.
const PATH_SURFACES := ["stone", "wood", "dirt", "sand", "mud"]
## Camera room around the map diamond (px).
const CAMERA_MARGIN := 96
## Within this many cells of a gate counts as arriving through it.
const ARRIVAL_REACH := 6

@export var map_id := ""

## Tests set this to watch where a warp goes instead of changing scene: navigate.call(scene_path, arrival_cell).
static var navigate := Callable()
## The map that is loaded after a warp fades in from black.
static var fade_in_next := false

var spec: Dictionary = {}
## "town", "field" or "dungeon".
var type := ""
var reverb := ""
var warps: Array[Dictionary] = []
var zones: Array[Dictionary] = []
var props: WorldProps
var loops: WorldLoops
var sky: WorldSky
## Cells that are not grass (path, plaza, planks ...) for the minimap: cell -> "dirt".
var ground: Dictionary[Vector2i, String] = {}

var _arrivals: Array[Vector2i] = []
## Where the training dummies stand (they are units, made once the player is in).
var dummy_cells: Array[Vector2i] = []
var _warp_at: Dictionary = {}
var _puddles: Dictionary = {}
var _veil: ColorRect
var _warping := false
var _day_clock := 0.0
var _closed_msg_at := -10000
var _old_clear := Color.BLACK


func _ready() -> void:
	spec = WorldData.map(map_id)
	if spec.is_empty():
		push_error("WorldMap: no map spec for '%s'" % map_id)
		return
	type = str(spec.type)
	reverb = str(spec.get("reverb", "")) if spec.get("reverb") != null else ""
	map_size = Vector2i(int(spec.size[0]), int(spec.size[1]))
	_old_clear = RenderingServer.get_default_clear_color()
	RenderingServer.set_default_clear_color(CLEAR_COLOR)
	super()
	player.step_finished.connect(_on_step_warp)
	_place_dummies()
	_limit_camera()
	loops = WorldLoops.new()
	loops.name = "Loops"
	add_child(loops)
	loops.setup(self)
	sky = WorldSky.new()
	sky.name = "Sky"
	add_child(sky)
	sky.setup(self)
	_face_away_from_gate()
	if fade_in_next:
		fade_in_next = false
		_veil_rect().color.a = 1.0
		_fade_to(0.0)


## Arriving at a gate (within a few cells of one), the player looks out into the map, away from the gate.
func _face_away_from_gate() -> void:
	var best := 9999
	var from := Vector2i.ZERO
	for w in warps:
		for wc: Vector2i in w.cells:
			var d := (player.cell - wc).abs()
			var dist := maxi(d.x, d.y)
			if dist < best:
				best = dist
				from = wc
	if best <= ARRIVAL_REACH:
		player.face_cell(player.cell * 2 - from)


func _exit_tree() -> void:
	RenderingServer.set_default_clear_color(_old_clear)


## The ground is baked sprites (see _build_ground); nothing is painted.
func paint_ground(_canvas: CanvasItem) -> void:
	pass


func start_cell() -> Vector2i:
	var spawns: Array = spec.player_spawns
	return WorldData.cell_of(spawns[randi() % spawns.size()])


# --- building the map --------------------------------------------------------------------

func _place_obstacles() -> void:
	var rows: Array = spec.collision.rows
	for y in map_size.y:
		var row := str(rows[y])
		for x in map_size.x:
			if row[x] != ".":
				astar.set_point_solid(Vector2i(x, y))
	_read_zones()
	_read_warps()
	for w in warps:
		if not w.enabled:
			for c: Vector2i in w.cells:
				astar.set_point_solid(c)
	props = WorldProps.new()
	props.name = "Props"
	props.map = self
	add_child(props)
	_build_ground()
	_build_objects()
	for l: Dictionary in spec.lights:
		props.add_map_light(WorldData.cell_of(l.cell), str(l.kind), str(l.color))
	for npc_id in NpcDB.ids_on(scene_file_path):
		if NpcDB.is_present(npc_id):
			add_npc(npc_id)


func _read_zones() -> void:
	for z: Dictionary in spec.zones:
		var d := z.duplicate()
		d.rect = WorldData.rect_of(z.rect)
		zones.append(d)


func _read_warps() -> void:
	for w: Dictionary in spec.warps:
		var cells: Array[Vector2i] = []
		for c: Array in w.cells:
			cells.append(WorldData.cell_of(c))
		var d := {"id": str(w.id), "cells": cells, "to": str(w.to), "to_cell": WorldData.cell_of(w.to_cell), "label": str(w.label), "enabled": bool(w.enabled)}
		for c in cells:
			_warp_at[c] = warps.size()
		warps.append(d)


## The baked ground chunks (one Sprite2D each) and the flat decals, behind everything that stands.
func _build_ground() -> void:
	var bake := DataFile.read(WorldData.BAKE % [map_id, "bake.json"])
	for ch: Dictionary in bake.chunks:
		var s := Sprite2D.new()
		s.texture = load(WorldData.BAKE % [map_id, ch.file]) as Texture2D
		s.centered = false
		s.position = Vector2(float(ch.pos[0]), float(ch.pos[1]))
		ground_layer.add_child(s)
	for d: Dictionary in spec.decals:
		var at := WorldData.cell_of(d.cell)
		props.add_decal(str(d.asset), at, ground_layer)
		if d.asset == "puddle":
			for dy in 2:
				for dx in 2:
					_puddles[at + Vector2i(dx, dy)] = true
	for y in map_size.y:
		for x in map_size.x:
			var c := Vector2i(x, y)
			if WorldData.surface_at(spec, c) in PATH_SURFACES and WorldData.tile_at(spec, c) != "":
				ground[c] = "dirt"


func _build_objects() -> void:
	var portal_cells := {}
	for o: Dictionary in spec.objects:
		if o.asset == "warp_portal":
			portal_cells[WorldData.cell_of(o.cell)] = true
			continue
		if o.asset == "training_dummy":
			dummy_cells.append(WorldData.cell_of(o.cell))
			continue
		props.add(str(o.group), str(o.asset), WorldData.cell_of(o.cell))
	# One portal in the middle of each gate, not one per cell.
	for w in warps:
		var mid := Vector2.ZERO
		var n := 0
		for c: Vector2i in w.cells:
			if portal_cells.has(c):
				mid += cell_to_world(c)
				n += 1
		if n == 0:
			continue
		var s := props.add("props", "warp_portal", w.cells[0])
		s.position = mid / float(n) + Vector2(0, -1)


## The practice dummies of the training yard: units the player can attack. Their cell is open (units stand on open
## cells, and the path to a target ends on its cell).
func _place_dummies() -> void:
	for c in dummy_cells:
		var d := TrainingDummy.make()
		d.home = c
		add_unit(d, c)
		astar.set_point_solid(c, false)


func _limit_camera() -> void:
	var cam: Camera2D = player.get_node_or_null("Camera2D")
	if cam == null:
		return
	cam.limit_left = -map_size.y * int(TILE_SIZE.x / 2.0) - CAMERA_MARGIN
	cam.limit_right = map_size.x * int(TILE_SIZE.x / 2.0) + CAMERA_MARGIN
	cam.limit_top = -CAMERA_MARGIN
	cam.limit_bottom = (map_size.x + map_size.y) * int(TILE_SIZE.y / 2.0) + CAMERA_MARGIN


# --- what the cells are --------------------------------------------------------------------

func is_safe(c: Vector2i) -> bool:
	for z in zones:
		if z.kind == "safe" and (z.rect as Rect2i).has_point(c):
			return true
	return false


## True where the zone of this kind covers the cell (vending, no_vending ...).
func in_zone(kind: String, c: Vector2i) -> bool:
	for z in zones:
		if z.kind == kind and (z.rect as Rect2i).has_point(c):
			return true
	return false


## Song of the innermost "music" zone at a cell ("" when none).
func music_at(c: Vector2i) -> String:
	var bgm := ""
	for z in zones:
		if z.kind == "music" and (z.rect as Rect2i).has_point(c):
			bgm = str(z.bgm)
	return bgm


## Footstep surface under a cell: a puddle is water, else the surface of the ground tile.
func surface_at_cell(c: Vector2i) -> String:
	if _puddles.has(c):
		return "water"
	return WorldData.surface_at(spec, c)


func has_daylight() -> bool:
	return bool(spec.atmosphere.get("time_of_day", false))


## Tests and GameFeel: no ambient leaves and dust of the test maps, the sky makes the particles.
func own_particles() -> bool:
	return true


## The colour the map's CanvasModulate gets besides the day-night tint: the map's ambient light, darker in a dungeon.
func color_grade() -> Color:
	var a: Dictionary = spec.atmosphere
	var c := Color.html(str(a.get("ambient_light", "#ffffff")))
	var dark := float(a.get("darkness", 0.0))
	if dark > 0.0:
		var base := Color("#3a4448")
		c = base * clampf(1.0 - (dark - 0.6) * 1.5, 0.5, 1.0) if dark >= 0.6 else Color.WHITE.lerp(base, dark / 0.6)
	return c


## Monster spawn rules of the spec: {id, count, area: Rect2i, respawn: [min, max]}.
func monster_rules() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: Dictionary in spec.monster_spawns:
		out.append({"id": str(s.id), "count": int(s.count), "area": WorldData.rect_of(s.area), "respawn": [float(s.respawn_sec[0]), float(s.respawn_sec[1])]})
	return out


## Distance in cells (Chebyshev) from a cell to the nearest warp cell or arrival cell (where a gate of another
## map, or Ratri's Pigeon Gate, drops the player): nothing waits there.
func warp_distance(c: Vector2i) -> int:
	var best := 9999
	for w in warps:
		for wc: Vector2i in w.cells:
			var d := (c - wc).abs()
			best = mini(best, maxi(d.x, d.y))
	for a in arrival_cells():
		var d := (c - a).abs()
		best = mini(best, maxi(d.x, d.y))
	return best


## Every cell where the player appears when coming to this map: the gates of other maps that lead here.
func arrival_cells() -> Array[Vector2i]:
	if _arrivals.is_empty():
		for id in WorldData.IDS:
			for w: Dictionary in WorldData.map(id).warps:
				if bool(w.enabled) and str(w.to) == map_id:
					_arrivals.append(WorldData.cell_of(w.to_cell))
		for spawn: Array in spec.player_spawns:
			_arrivals.append(WorldData.cell_of(spawn))
	return _arrivals


# --- warps ----------------------------------------------------------------------------------

func warp_at(c: Vector2i) -> Dictionary:
	return warps[_warp_at[c]] if _warp_at.has(c) else {}


func _walk_to(goal: Vector2i) -> void:
	var w := warp_at(goal)
	if not w.is_empty() and not w.enabled:
		if Time.get_ticks_msec() - _closed_msg_at > CLOSED_MSG_GAP_MSEC:
			_closed_msg_at = Time.get_ticks_msec()
			hud.add_message("%s belum dibuka" % w.label)
		return
	super(goal)


func _on_step_warp(c: Vector2i) -> void:
	var w := warp_at(c)
	if not w.is_empty() and w.enabled:
		go_warp(w)


## Fades out, saves the arrival cell of the next map and loads it (or hands it to `navigate` in a test).
func go_warp(w: Dictionary) -> void:
	if _warping:
		return
	_warping = true
	var scene := WorldData.scene_of(str(w.to))
	if hud != null and hud.auto != null:
		hud.auto.leaving_map(str(w.to) == "valcrest")
	if not navigate.is_valid():
		_fade_to(1.0)
		await get_tree().create_timer(FADE_SEC).timeout
	var arrive: Vector2i = w.to_cell
	var online := get_node_or_null("OnlineWorld") as OnlineWorld
	if online != null:
		# The server walks the character through the warp (it checks the character really stands there).
		if not await online.warp(str(w.id)):
			_warping = false
			_fade_to(0.0)
			return
		SaveGame.write(player)
	else:
		SaveGame.write(player, scene, arrive)
	fade_in_next = true
	warped.emit(w)
	if navigate.is_valid():
		navigate.call(scene, w.to_cell)
	else:
		get_tree().change_scene_to_file(scene)


func _veil_rect() -> ColorRect:
	if _veil == null:
		var layer := CanvasLayer.new()
		layer.layer = VEIL_LAYER
		add_child(layer)
		_veil = ColorRect.new()
		_veil.color = Color(0, 0, 0, 0)
		_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
		_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_veil)
	return _veil


func _fade_to(alpha: float) -> void:
	var t := create_tween()
	t.tween_property(_veil_rect(), "color:a", alpha, FADE_SEC)


# --- time of day ----------------------------------------------------------------------------

func _process(delta: float) -> void:
	super(delta)
	_day_clock -= delta
	if _day_clock <= 0.0:
		_day_clock = DAY_TICK
		_follow_day()


## Brightness 0..1 of the day-night tint (lamps and windows burn below WorldProps.NIGHT_LIGHT_BELOW), and the town's
## day or night ambience.
func _follow_day() -> void:
	if feel == null or props == null:
		return
	var tint := GameFeel.tint_at(feel.clock) if has_daylight() else Color.WHITE
	props.daylight = 0.299 * tint.r + 0.587 * tint.g + 0.114 * tint.b
	var amb := str(AudioManager.manifest.get("maps", {}).get(map_id, {}).get("ambience", ""))
	if amb.ends_with("_day") and has_daylight():
		AudioManager.play_ambience(amb.trim_suffix("_day") + ("_night" if sky != null and sky.is_night() else "_day"))
