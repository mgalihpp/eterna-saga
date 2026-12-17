class_name WorldData
## The data of the world maps (Valcrest, the three fields and Saluran Bawah): map specs from
## res://data/maps/<id>.json, the meta of the art groups (buildings, landmarks, props, dungeon, ground) from
## res://world/<group>/<group>.json, and the lookups that turn a cell into a ground tile or a footstep surface.
## Each map has a scene res://scenes/world/<id>.tscn; the scene path is the key of the save, the Pigeon Gate and the NPCs.

const IDS: Array[String] = ["valcrest", "padang_embun", "hutan_getah", "lereng_sabak", "saluran_1", "saluran_2"]
const SCENE := "res://scenes/world/%s.tscn"
const SPEC := "res://data/maps/%s.json"
const GROUPS: Array[String] = ["buildings", "landmarks", "props", "dungeon"]
const ART := "res://world/%s/%s"
const BAKE := "res://world/maps/%s/%s"
const GROUND_JSON := "res://world/ground/ground.json"
## Footstep sets the audio pack has (footstep_<surface>_1..4).
const SURFACES: Array[String] = ["grass", "stone", "wood", "dirt", "water", "sand", "mud"]

## Tiles whose steps differ from the "surface" of ground.json: the audio pack gives sewer moss the mud steps.
const STEP_OVERRIDE := {"sewer_moss": "mud"}

static var _maps: Dictionary = {}
static var _meta: Dictionary = {}
static var _ground: Dictionary = {}


static func scene_of(id: String) -> String:
	return SCENE % id


## The map id of a scene path, or "" when the scene is not one of the world maps.
static func id_of(scene_path: String) -> String:
	for id in IDS:
		if scene_path == SCENE % id:
			return id
	return ""


static func has_map(id: String) -> bool:
	return id in IDS


## The map spec (JSON as it is, rows kept as Strings).
static func map(id: String) -> Dictionary:
	if not _maps.has(id):
		_maps[id] = DataFile.read(SPEC % id)
	return _maps[id]


## Meta of one art asset (anchor, foot, blocks, sound, lights, anim ...), or {} when the group has no such id.
static func asset(group: String, id: String) -> Dictionary:
	if not _meta.has(group):
		_meta[group] = DataFile.read(ART % [group, group + ".json"])
	return _meta[group].get(id, {})


## The tile table of ground.json (tiles, overlays, particles, decals, LUTs, shaders).
static func ground_table() -> Dictionary:
	if _ground.is_empty():
		_ground = DataFile.read(GROUND_JSON)
	return _ground


## Texture of an art asset: the @2x file when there is one (the sprite is then drawn at scale 0.5).
static func art_texture(group: String, file: String) -> Texture2D:
	return load(ART % [group, file]) as Texture2D


## Ground tile id under a cell ("grass", "cobble" ... or "" for the void of a dungeon).
static func tile_at(spec: Dictionary, c: Vector2i) -> String:
	var rows: Array = spec.ground.rows
	if c.y < 0 or c.y >= rows.size() or c.x < 0 or c.x >= str(rows[c.y]).length():
		return ""
	var key := str(rows[c.y])[c.x]
	var tile: Variant = spec.ground.legend.get(key)
	return "" if tile == null else str(tile)


## Footstep surface of a cell: the surface of its ground tile (grass, stone, wood, dirt, water, sand, mud).
static func surface_at(spec: Dictionary, c: Vector2i) -> String:
	var tile := tile_at(spec, c)
	if tile == "":
		return "stone"
	var t: Dictionary = ground_table().get(tile, {})
	var s := str(STEP_OVERRIDE.get(tile, t.get("surface", "grass")))
	return s if s in SURFACES else "grass"


## Final walkability of a cell from the collision rows ('.' walk).
static func is_walk(spec: Dictionary, c: Vector2i) -> bool:
	var rows: Array = spec.collision.rows
	if c.y < 0 or c.y >= rows.size() or c.x < 0 or c.x >= str(rows[c.y]).length():
		return false
	return str(rows[c.y])[c.x] == "."


static func rect_of(a: Array) -> Rect2i:
	return Rect2i(int(a[0]), int(a[1]), int(a[2]) - int(a[0]) + 1, int(a[3]) - int(a[1]) + 1)


static func cell_of(a: Array) -> Vector2i:
	return Vector2i(int(a[0]), int(a[1]))
