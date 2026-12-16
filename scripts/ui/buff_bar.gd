class_name BuffBar
extends Control
## Status icons under the portrait ring: buffs on the first row, debuffs and ailments on the second with
## a red frame. Each icon carries its seconds left. At most MAX_ICONS icons show per row; the rest fold
## into a "+N" chip whose tooltip lists them. Hovering an icon asks the HUD for a tooltip (name, effect,
## time left) through tip_requested / tip_hidden; an open tooltip is refreshed as the seconds tick.

signal tip_requested(data: Dictionary, owner: Object)
signal tip_hidden(owner: Object)

const MAX_ICONS := 10
const CELL := 26.0
const GAP := 4.0
const ROW_H := 40.0
const BAD_COLOR := Color("#d23c32")
const GOOD_COLOR := Color("#6b4a38")

const STAT_LABELS := {
	"atk": "ATK", "matk": "MATK", "def": "DEF", "mdef": "MDEF", "aspd": "ASPD", "move": "Gerak",
	"move_speed": "Gerak", "cast": "Waktu cast", "crit": "Crit", "flee": "FLEE", "hit": "HIT",
	"maxhp": "Max HP", "maxsp": "Max SP", "hp_regen": "Regen HP", "sp_regen": "Regen SP",
	"agi": "AGI", "dex": "DEX", "int": "INT", "vit": "VIT", "str": "STR", "luk": "LUK",
	"soft_def": "DEF lunak", "sp_cost": "Biaya SP", "potion_heal": "Efek ramuan",
}

var rows: Array[Array] = [[], []]
var _cells: Array[Array] = [[], []]
var _overflow: Array[Dictionary] = [{}, {}]
var _chips: Array = [null, null]
var _structure := ""
var _hover: Control
var _hover_data: Callable


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(MAX_ICONS * (CELL + GAP) + CELL + 6.0, ROW_H * 2.0)


## Everything the player has on, as entries for set_entries(): buffs, then debuffs, then ailments.
static func collect(player: Player) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if player.pearls > 0:
		out.append({"key": "pearls", "icon": UiDB.skill_icon("mk_pearlcall"), "name": "Chi Pearl", "effect": "%d Chi Pearl terkumpul." % player.pearls, "left": INF, "badge": str(player.pearls), "bad": false})
	for id in player.buffs:
		var b: Buff = player.buffs[id]
		if b.id in ["hidden", "tp_performing"]:
			continue
		var icon := UiDB.skill_icon(b.id)
		if icon == null:
			icon = UiDB.status_icon(b.id)
		var effect := effect_text(b.stats)
		if b.count >= 0:
			effect += ("\n" if effect != "" else "") + "Sisa %d serangan." % b.count
		out.append({"key": "buff:" + b.id, "icon": icon, "name": b.name, "effect": effect, "left": b.left, "badge": "", "bad": b.kind == "debuff"})
	for st in player.statuses:
		var info: Dictionary = UiDB.spec().status_icons.get(st, {})
		out.append({"key": "status:" + st, "icon": UiDB.status_icon(st), "name": info.get("name", st), "effect": status_effect(st), "left": player.statuses[st], "badge": "", "bad": true})
	return out


static func status_effect(st: String) -> String:
	return {
		"poison": "Kehilangan HP tiap detik.", "bleed": "Kehilangan HP tiap detik.",
		"stun": "Tidak bisa bergerak atau menyerang.", "freeze": "Membeku, tidak bisa bergerak.",
		"stone": "Membatu, tidak bisa bergerak.", "sleep": "Tertidur sampai terkena serangan.",
		"curse": "LUK turun dan serangan meleset.", "silence": "Tidak bisa memakai skill.",
		"blind": "HIT dan FLEE turun.", "confuse": "Arah gerak kacau.",
	}.get(st, "")


## "ATK +5%" lines from a buff's modifier dictionary.
static func effect_text(stats: Dictionary) -> String:
	var lines: Array[String] = []
	for key: String in stats:
		var v := float(stats[key])
		var pct := key.ends_with("_pct")
		var base := key.trim_suffix("_pct").trim_suffix("_flat").trim_suffix("_hard")
		var label: String = STAT_LABELS.get(base, base.replace("_", " ").capitalize())
		var n := str(snappedf(v, 0.1)).trim_suffix(".0")
		lines.append("%s %s%s%s" % [label, "+" if v >= 0.0 else "", n, "%" if pct else ""])
	return "\n".join(lines)


static func time_text(left: float) -> String:
	if left == INF or left > 99999.0:
		return ""
	var s := ceili(left)
	return "%dm" % ceili(s / 60.0) if s >= 100 else "%ds" % s


static func _long_time(left: float) -> String:
	if left == INF or left > 99999.0:
		return "Sampai dilepas"
	var s := ceili(left)
	return "%d dtk" % s if s < 60 else "%d mnt %d dtk" % [s / 60, s % 60]


func set_entries(entries: Array) -> void:
	rows = [[], []]
	for e: Dictionary in entries:
		rows[1 if e.get("bad", false) else 0].append(e)
	var shape := []
	for r in 2:
		shape.append(rows[r].map(func(e: Dictionary) -> String: return e.key))
	var structure := JSON.stringify(shape)
	if structure != _structure:
		_structure = structure
		_rebuild()
	else:
		_refresh()
	if _hover != null and is_instance_valid(_hover):
		tip_requested.emit(_hover_data.call(), self)


func visible_count(row: int) -> int:
	return mini(rows[row].size(), MAX_ICONS)


func overflow_count(row: int) -> int:
	return maxi(rows[row].size() - MAX_ICONS, 0)


func chip(row: int) -> Control:
	return _chips[row]


func cell(row: int, i: int) -> Control:
	return _cells[row][i]


func _rebuild() -> void:
	_hover = null
	tip_hidden.emit(self)
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_cells = [[], []]
	_chips = [null, null]
	for r in 2:
		var y := r * ROW_H
		var list: Array = rows[r]
		for i in mini(list.size(), MAX_ICONS):
			var c := _make_cell(list[i], r, Vector2(i * (CELL + GAP), y))
			_cells[r].append(c)
		if list.size() > MAX_ICONS:
			_chips[r] = _make_chip(r, Vector2(MAX_ICONS * (CELL + GAP), y))
	_refresh()


func _frame(bad: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color("#2a1a22e6") if bad else Color("#f4e6c8f2")
	s.border_color = BAD_COLOR if bad else GOOD_COLOR
	s.set_border_width_all(2)
	s.set_corner_radius_all(3)
	return s


func _make_cell(e: Dictionary, row: int, pos: Vector2) -> Control:
	var bad: bool = e.get("bad", false)
	var c := Panel.new()
	c.position = pos
	c.size = Vector2(CELL, CELL)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.add_theme_stylebox_override("panel", _frame(bad))
	add_child(c)
	var pic := TextureRect.new()
	pic.name = "Icon"
	pic.texture = e.icon
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.position = Vector2(2, 2)
	pic.size = Vector2(CELL - 4, CELL - 4)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(pic)
	if bad:
		var mark := ColorRect.new()
		mark.name = "RedMark"
		mark.color = BAD_COLOR
		mark.position = Vector2(CELL - 7, 0)
		mark.size = Vector2(7, 7)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(mark)
	var t := UiKit.outline(UiKit.label(c, "", 10, "title", Vector2(0, CELL - 1)))
	t.name = "Timer"
	t.size = Vector2(CELL, 14)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if bad:
		t.add_theme_color_override("font_color", Color("#ff9a8a"))
	var badge := UiKit.outline(UiKit.label(c, "", 10, "title", Vector2(0, 0)))
	badge.name = "Badge"
	badge.size = Vector2(CELL - 2, 14)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	var idx := _cells[row].size()
	c.mouse_entered.connect(func() -> void: _enter(c, func() -> Dictionary: return _tip_of(rows[row][idx])))
	c.mouse_exited.connect(func() -> void: _leave(c))
	return c


func _make_chip(row: int, pos: Vector2) -> Control:
	var c := Panel.new()
	c.name = "More%d" % row
	c.position = pos
	c.size = Vector2(CELL + 6, CELL)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.add_theme_stylebox_override("panel", _frame(row == 1))
	add_child(c)
	var l := UiKit.label(c, "", 11, "title")
	l.name = "Text"
	l.size = c.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", Color("#ffb4a8") if row == 1 else UiDB.color("title"))
	c.mouse_entered.connect(func() -> void: _enter(c, func() -> Dictionary: return _overflow_tip(row)))
	c.mouse_exited.connect(func() -> void: _leave(c))
	return c


func _refresh() -> void:
	for r in 2:
		var list: Array = rows[r]
		for i in _cells[r].size():
			var c: Control = _cells[r][i]
			var e: Dictionary = list[i]
			(c.get_node("Timer") as Label).text = time_text(e.left)
			(c.get_node("Badge") as Label).text = e.get("badge", "")
		var ch: Control = _chips[r]
		if ch != null:
			(ch.get_node("Text") as Label).text = "+%d" % overflow_count(r)


func _tip_of(e: Dictionary) -> Dictionary:
	var bad: bool = e.get("bad", false)
	var rows_out := [["Sisa waktu", _long_time(e.left), "#ff8a6a" if bad else "#f2c14e"]]
	return {"icon": e.icon, "title": e.name, "sub": "Debuff" if bad else "Buff", "body": e.get("effect", ""), "rows": rows_out}


func _overflow_tip(row: int) -> Dictionary:
	var list: Array = rows[row]
	var rows_out := []
	for i in range(MAX_ICONS, list.size()):
		var e: Dictionary = list[i]
		var t := time_text(e.left)
		rows_out.append([e.name, t if t != "" else "-"])
	return {"title": "+%d lainnya" % overflow_count(row), "sub": "Debuff" if row == 1 else "Buff", "rows": rows_out}


func _enter(c: Control, data: Callable) -> void:
	_hover = c
	_hover_data = data
	tip_requested.emit(data.call(), self)


func _leave(c: Control) -> void:
	if _hover == c:
		_hover = null
	tip_hidden.emit(self)
