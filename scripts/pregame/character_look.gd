class_name CharacterLook
## The looks a character can have: gender, hair style (4 per gender) and hair colour (9). Sheets live under
## res://ui/pregame/sprites. A character is three stacked layers on one cell: hair back, body (hair removed), hair front.
## The hair sheets are grey; hair/hair_recolor.gdshader paints them with a 256x1 ramp per colour.

const DIR := "res://ui/pregame/"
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
