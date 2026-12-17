class_name CharacterLook
## The looks a character can have: gender, hair style (4 per gender) and hair colour (9). A character is four stacked
## layers on one cell: hair back, job body (hair removed), hair front, then OVER (hats and headgear, a weapon or arm in
## front of the head, attack effects). Job layers live under res://assets/sprites/player (see job_sheet / hair_sheet);
## res://ui/pregame/sprites keeps the creation screen's own Fledgling sheets and thumbs.
## The hair sheets are grey; hair/hair_recolor.gdshader paints them with a 256x1 ramp per colour.

const DIR := "res://ui/pregame/"
const JOB_DIR := "res://assets/sprites/player/"
## Which shared hair set each job uses per gender and anim (identical hair sheets are stored once).
const HAIR_SETS := JOB_DIR + "hair/hair_sets.json"
## Layer order, bottom to top. "body" and "over" are per job; "back" and "front" are the hair.
const LAYERS: Array[String] = ["back", "body", "front", "over"]
const GENDERS: Array[String] = ["m", "f"]
const GENDER_LABELS := {"m": "Laki-laki", "f": "Perempuan"}
const DEFAULT_COLOR := "kayu"
const STYLES := {
	"m": [{"id": "jabrik", "label": "Jabrik"}, {"id": "mangkok", "label": "Mangkok"},
		{"id": "belah", "label": "Belah Samping"}, {"id": "ikat", "label": "Ikat Panjang"}],
	"f": [{"id": "lurus", "label": "Panjang Lurus"}, {"id": "bob", "label": "Bob"},
		{"id": "kuncirdua", "label": "Kuncir Dua"}, {"id": "kuda", "label": "Kuncir Kuda"}],
}
## The 8 facings, in the row order of every sheet.
const DIR_NAMES: Array[String] = ["S", "SW", "W", "NW", "N", "NE", "E", "SE"]
const DIR_LABELS: Array[String] = ["Depan", "Depan kiri", "Kiri", "Belakang kiri", "Belakang", "Belakang kanan", "Kanan", "Depan kanan"]

static var _colors: Array = []
static var _shader: Shader
static var _ramps: Dictionary = {}
static var _sets: Dictionary = {}


static func styles(gender: String) -> Array:
	return STYLES.get(gender, STYLES.m)


static func style_ids(gender: String) -> Array[String]:
	var out: Array[String] = []
	for s: Dictionary in styles(gender):
		out.append(str(s.id))
	return out


static func default_style(gender: String) -> String:
	return style_ids(gender)[0]


static func style_label(gender: String, id: String) -> String:
	for s: Dictionary in styles(gender):
		if s.id == id:
			return str(s.label)
	return id.capitalize()


## [{id, label, base, ramp}] from hair_colors.json.
static func colors() -> Array:
	if _colors.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "hair/hair_colors.json"))
		if d is Dictionary:
			_colors = d.get("colors", [])
	return _colors


static func color_ids() -> Array[String]:
	var out: Array[String] = []
	for c: Dictionary in colors():
		out.append(str(c.id))
	return out


static func color_label(id: String) -> String:
	for c: Dictionary in colors():
		if c.id == id:
			return str(c.label)
	return id.capitalize()


static func is_valid(gender: String, style: String, color: String) -> bool:
	return gender in GENDERS and style in style_ids(gender) and color in color_ids()


static func ramp(color: String) -> Texture2D:
	if not _ramps.has(color):
		_ramps[color] = load(DIR + "hair/ramps/hair_%s.png" % color)
	return _ramps[color]


## A material that paints the grey hair sheets in `color`. One per layer (they are cheap).
static func material(color: String) -> ShaderMaterial:
	if _shader == null:
		_shader = load(DIR + "hair/hair_recolor.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("ramp", ramp(color if color in color_ids() else DEFAULT_COLOR))
	return m


## `part` is "body", or "<style>_back" / "<style>_front". `anim` is idle, walk, atk or die.
static func ingame_sheet(gender: String, part: String, anim: String) -> Texture2D:
	return load(DIR + "sprites/ingame/%s_%s_%s.png" % [gender, part, anim])


static func preview_sheet(gender: String, part: String) -> Texture2D:
	return load(DIR + "sprites/preview/%s_%s_idle.png" % [gender, part])


static func thumb(gender: String, part: String) -> Texture2D:
	return load(DIR + "thumbs/%s_%s.png" % [gender, part])


## Hair set id for a job ("fledgling", "vanguard", ...). `anim` is idle, walk, atk, die or idle_pv.
static func hair_set(job: String, gender: String, anim: String) -> String:
	if _sets.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(HAIR_SETS))
		if d is Dictionary:
			_sets = d.get("hair_set", {})
	return str(_sets.get(gender, {}).get(anim, {}).get(job, job))


## True when this job has the hair-free body and over sheets (every job of the pack does).
static func has_job_layers(job: String, gender: String) -> bool:
	return ResourceLoader.exists(job_sheet_path(job, gender, "idle", "body"))


static func job_sheet_path(job: String, gender: String, anim: String, part: String) -> String:
	return JOB_DIR + "%s/%s_%s_%s_%s.png" % [job, job, gender, anim, part]


## `part` is "body" or "over". `anim` is idle, walk, atk, die, or idle_pv (1.5x idle for select and creation).
static func job_sheet(job: String, gender: String, anim: String, part: String) -> Texture2D:
	return load(job_sheet_path(job, gender, anim, part))


## The grey hair sheet of `style` (`side` back or front) fitted to `job`.
static func hair_sheet(job: String, gender: String, style: String, side: String, anim: String) -> Texture2D:
	return load(JOB_DIR + "hair/%s/%s_%s_%s_%s.png" % [hair_set(job, gender, anim), gender, style, side, anim])
