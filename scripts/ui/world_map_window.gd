class_name WorldMapWindow
extends UiWindow
## "Peta dunia" (Alt+M): the continent of Midvaria with the places of this part of the game marked by name and
## level, the player's own place ringed, and the places that come later shown dimmed. The picture and the places
## come from ui/worldmap/ (midvaria.png and regions.json, positions in the picture's own 1920x1080 pixels).

const IMAGE := "res://ui/worldmap/midvaria.png"
const REGIONS := "res://ui/worldmap/regions.json"
const SIZE := Vector2(780, 482)
## How much the 1920x1080 picture is shrunk to fit the window.
const SCALE := 0.38

var hud: Hud
var nodes: Array[Dictionary] = []
var markers: Dictionary = {}
var here_ring: Panel
var here_label: Label
var info: Label
var _picture: TextureRect
static var _data: Dictionary = {}


func _init(h: Hud) -> void:
	super._init("Peta dunia", SIZE)
	hud = h
	position = Vector2(220, 80)
	_picture = TextureRect.new()
	_picture.texture = load(IMAGE)
	_picture.stretch_mode = TextureRect.STRETCH_SCALE
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.size = Vector2(1920, 1080) * SCALE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(_picture)
	for n: Dictionary in regions().nodes:
		nodes.append(n)
		_add_marker(n)
	here_ring = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 0.85, 0.2, 0.25)
	sb.border_color = Color(1, 0.95, 0.4)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(20)
	here_ring.add_theme_stylebox_override("panel", sb)
	here_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	here_ring.visible = false
	content.add_child(here_ring)
	here_label = UiKit.label(content, "", 12, "text", Vector2(0, 0))
	info = UiKit.label(content, "", 12, "text", Vector2(0, _picture.size.y + 6))
	info.size = Vector2(_picture.size.x, 18)
	UiKit.outline(here_label)


static func regions() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(REGIONS, FileAccess.READ)
		_data = JSON.parse_string(f.get_as_text()) as Dictionary
	return _data


## "Lv 1-8" or "" for a node without a level.
static func level_text(n: Dictionary) -> String:
	var lv: Variant = n.get("level")
	if lv is Array and lv.size() == 2:
		return "Lv %d-%d" % [int(lv[0]), int(lv[1])]
	return ""


## The first-scope places get a coloured dot and say their name and level when the pointer is on them (the picture
## already prints the names); the rest of the continent stays a dim sketch.
func _add_marker(n: Dictionary) -> void:
	var r: Array = n.rect
	var open: bool = str(n.status) == "scope1"
	var c := Control.new()
	c.position = Vector2(float(r[0]), float(r[1])) * SCALE
	c.size = Vector2(float(r[2]), float(r[3])) * SCALE
	c.mouse_filter = Control.MOUSE_FILTER_STOP if open else Control.MOUSE_FILTER_IGNORE
	c.mouse_entered.connect(_show_info.bind(n))
	c.mouse_exited.connect(_show_info.bind({}))
	c.set_meta("node_id", str(n.id))
	content.add_child(c)
	markers[str(n.id)] = c
	if open:
		var dot := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#8a2f1c") if n.type == "town" else (Color("#2f6a8a") if n.type == "field" else Color("#4a3a6a"))
		sb.border_color = Color.WHITE
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		dot.add_theme_stylebox_override("panel", sb)
		dot.size = Vector2(12, 12)
		dot.position = c.size / 2.0 - dot.size / 2.0
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(dot)


func _show_info(n: Dictionary) -> void:
	if n.is_empty():
		sync()
		return
	var parts: Array[String] = [str(n.name)]
	if level_text(n) != "":
		parts.append(level_text(n))
	if n.get("note") != null:
		parts.append(str(n.note))
	info.text = "  ·  ".join(parts)


## The node of the map the player stands in ("" on a map that is not part of the world).
func here_id() -> String:
	var map := hud.map if hud != null else null
	if map == null:
		return ""
	return WorldData.id_of(map.scene_file_path)


func sync() -> void:
	var id := here_id()
	here_ring.visible = markers.has(id)
	if here_ring.visible:
		var c: Control = markers[id]
		here_ring.size = Vector2(40, 40)
		here_ring.position = c.position + c.size / 2.0 - here_ring.size / 2.0
		here_label.text = ""
		for n in nodes:
			if str(n.id) == id:
				var lv := level_text(n)
				info.text = "Kamu di sini: %s%s" % [n.name, ("  ·  " + lv) if lv != "" else ""]
	else:
		info.text = "Kamu di luar peta dunia."


func open() -> void:
	sync()
	super.open()
