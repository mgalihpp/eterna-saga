class_name UiDB
## The design page's UI data (res://ui/): ui_spec.json (colours, 9-slice margins, layout), skill_icons.json,
## skill_tree.json, and the PNG atlases (skills, items, status). Everything is read once and cached.

const SPEC_PATH := "res://ui/ui_spec.json"
const TREE_PATH := "res://ui/skill_tree.json"
const ICONS_PATH := "res://ui/skill_icons.json"
const FRAME_PATH := "res://ui/frames/%s.png"
const MENU_PATH := "res://ui/icons/menu/%s.png"
const SKILL_ATLAS := "res://ui/icons/skills/skills_atlas_64.png"
const ITEM_ATLAS := "res://ui/icons/items/items_atlas_64.png"
const STATUS_ATLAS := "res://ui/icons/status/status_atlas_48.png"

static var _spec: Dictionary = {}
static var _tree: Dictionary = {}
static var _icons: Dictionary = {}
static var _frames: Dictionary = {}
static var _atlas_cache: Dictionary = {}


static func _read(path: String) -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		push_error("UiDB: cannot read %s" % path)
		return {}
	return d


static func spec() -> Dictionary:
	if _spec.is_empty():
		_spec = _read(SPEC_PATH)
	return _spec


static func tree() -> Dictionary:
	if _tree.is_empty():
		_tree = _read(TREE_PATH)
	return _tree


static func skill_icons() -> Dictionary:
	if _icons.is_empty():
		_icons = _read(ICONS_PATH).get("icons", {})
	return _icons


## The design page uses Fredoka One for window titles, numbers and damage numbers. The project ships the Fredoka
## variable font, so this is it at its heaviest weight (700), which is Fredoka One. Inter (body) is the project
## default font.
static var _title_font: Font

static func title_font() -> Font:
	if _title_font == null:
		var fv := FontVariation.new()
		fv.base_font = load("res://ui/fonts/Fredoka-Variable.ttf")
		fv.variation_opentype = {2003265652: 700.0}  # "wght"
		_title_font = fv
	return _title_font


## Overhead names: Inter Bold (the design page).
static var _calm_font: Font

## Body text of the NPC windows: Inter at the UI weight but without the extra letter spacing of the default
## font, which looks gappy at small sizes.
static func calm_font() -> Font:
	if _calm_font == null:
		var fv := FontVariation.new()
		fv.base_font = load("res://ui/fonts/Inter-Variable.ttf")
		fv.variation_opentype = {2003265652: 540.0}
		fv.spacing_glyph = 0
		_calm_font = fv
	return _calm_font


static var _name_font: Font

static func name_font() -> Font:
	if _name_font == null:
		var fv := FontVariation.new()
		fv.base_font = load("res://ui/fonts/Inter-Variable.ttf")
		fv.variation_opentype = {2003265652: 700.0}  # "wght"
		_name_font = fv
	return _name_font


static func color(name: String) -> Color:
	return Color.html(spec().colors[name])


static func frame(name: String) -> Texture2D:
	if not _frames.has(name):
		_frames[name] = load(FRAME_PATH % name)
	return _frames[name]


## [left, top, right, bottom] 9-slice margins of a frame.
static func margins(name: String) -> Array:
	return spec().frames[name].margins


static func menu_icon(name: String) -> Texture2D:
	return load(MENU_PATH % name)


static func _region(atlas_path: String, rect: Array) -> Texture2D:
	var key := "%s%s" % [atlas_path, rect]
	if not _atlas_cache.has(key):
		var t := AtlasTexture.new()
		t.atlas = load(atlas_path)
		t.region = Rect2(rect[0], rect[1], rect[2], rect[3])
		_atlas_cache[key] = t
	return _atlas_cache[key]


static func has_skill_icon(id: String) -> bool:
	return skill_icons().has(id)


static func skill_icon(id: String) -> Texture2D:
	var e: Variant = skill_icons().get(id)
	return null if e == null else _region(SKILL_ATLAS, e.atlas_64)


## Icon of a design-page item id (ramuan_hp_kecil, icon_leaf ...), or null.
static func item_icon(ui_id: String) -> Texture2D:
	var e: Variant = spec().items.get(ui_id)
	return null if e == null else _region(ITEM_ATLAS, e.atlas_64)


static func status_icon(id: String) -> Texture2D:
	var e: Variant = spec().status_icons.get(id)
	return null if e == null else _region(STATUS_ATLAS, e.atlas_48)


## The tree layout of a job (nodes, lines, tabs, points) from skill_tree.json.
static func job_tree(job: String) -> Dictionary:
	return tree().jobs[job]


## The tree node dictionary of a skill, {} when it has none.
static func node(skill_id: String) -> Dictionary:
	var job: String = SkillDB.get_skill(skill_id).job
	for n: Dictionary in job_tree(job).nodes:
		if n.id == skill_id:
			return n
	return {}
