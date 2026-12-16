class_name MonsterSprites
## Monster sprite sheets, described by res://assets/sprites/monsters/frames.json.
## One sheet per monster and animation ({id}_{anim}_s.png, the sprite-size sheet that
## matches the player's scale). Rows = the 8 facings in Unit.DIR_NAMES order,
## columns = frames. Each monster entry overrides the shared "anims" timing per animation
## and gives the cell size (cell_s) and the ground point (fractions of the cell).

const PATH := "res://assets/sprites/monsters/frames.json"
const SHEET := "res://assets/sprites/monsters/%s_%s_s.png"

static var _cache: Dictionary = {}


static func has_monster(id: String) -> bool:
	return _raw().monsters.has(id)


## anim name -> {texture, frames, ms, loop, hit_frame (-1 = none), hold_last, cell, ground}.
## cell is the frame size in pixels; ground is the pixel offset of the ground point
## from the frame's top left corner.
static func anims(id: String) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var raw := _raw()
	var out := {}
	for anim: String in raw.monsters[id]:
		var a: Dictionary = raw.anims.get(anim, {}).merged(raw.monsters[id][anim], true)
		var cell := Vector2(a.cell_s[0], a.cell_s[1])
		var tex: Texture2D = load(SHEET % [id, anim])
		if tex == null:
			push_error("MonsterSprites: missing sheet %s" % (SHEET % [id, anim]))
			continue
		out[anim] = {
			"texture": tex,
			"frames": int(a.frames),
			"ms": float(a.ms),
			"loop": bool(a.loop),
			"hit_frame": int(a.get("hit_frame", -1)),
			"hold_last": bool(a.get("hold_last", false)),
			"cell": cell,
			"ground": Vector2(a.ground[0], a.ground[1]) * cell,
		}
	_cache[id] = out
	return out


static func _raw() -> Dictionary:
	if not _cache.has("_raw"):
		_cache["_raw"] = DataFile.read(PATH)
	return _cache["_raw"]
