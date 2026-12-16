class_name QuestTracker
extends Control
## The HUD quest tracker: a cream panel with a plum title bar (same as the other HUD panels). Each open quest
## shows its title, then one row per item with the item icon, a status dot, "name  have/need" and a thin
## progress bar, then where the item drops. A full count turns the dot into a green check and says to hand in.

const WIDTH := 236.0
const PAD := 12.0
const BODY_Y := 33.0

var plain_text := ""
var _panel: Control
var _body: VBoxContainer


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _ready() -> void:
	_panel = UiKit.panel(self, Vector2.ZERO, Vector2(WIDTH, 80), "Quest")
	_body = VBoxContainer.new()
	_body.position = Vector2(PAD, BODY_Y)
	_body.custom_minimum_size = Vector2(WIDTH - PAD * 2.0, 0)
	_body.size = Vector2(WIDTH - PAD * 2.0, 0)
	_body.add_theme_constant_override("separation", 5)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.minimum_size_changed.connect(_fit)
	_panel.add_child(_body)
	size = _panel.size


## Called every frame by the HUD; rebuilds only when the text changes.
func refresh(player: Player) -> void:
	var open := player.active_quests()
	visible = not open.is_empty()
	if open.is_empty():
		plain_text = ""
		return
	var text := _describe(player, open)
	if text != plain_text:
		plain_text = text
		_rebuild(player, open)
	size = _panel.size


func _describe(player: Player, open: Array[Dictionary]) -> String:
	var lines: Array[String] = []
	for q in open:
		lines.append(q.title)
		for line in player.quest_progress_lines(q):
			lines.append("  Kumpulkan " + line)
		lines.append("  Lengkap! Serahkan ke NPC pemberi quest." if player.quest_ready(q) else "  " + NpcDB.source_text(q))
	return "\n".join(lines)


func _rebuild(player: Player, open: Array[Dictionary]) -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	for qi in open.size():
		var q: Dictionary = open[qi]
		if qi > 0:
			var sep := ColorRect.new()
			sep.color = UiDB.color("line2")
			sep.custom_minimum_size = Vector2(0, 1)
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_body.add_child(sep)
		_body.add_child(_title_row(q, player.quest_ready(q)))
		for id: String in q.need:
			_body.add_child(_item_row(id, player.inventory.count(id), q.need[id]))
		if player.quest_ready(q):
			_body.add_child(_note("Lengkap! Serahkan ke NPC pemberi quest.", "good", true))
		else:
			_body.add_child(_note(NpcDB.source_text(q), "muted", false))
	_fit()


func _fit() -> void:
	if _panel == null:
		return
	var h := BODY_Y + _body.get_combined_minimum_size().y + 10.0
	_panel.size.y = h
	(_panel.get_child(0) as Control).size.y = h
	size = _panel.size


static func _text(text: String, px: int, color: String, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiKit.fs(px))
	l.add_theme_color_override("font_color", UiDB.color(color))
	if bold:
		l.add_theme_font_override("font", UiDB.title_font())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _title_row(q: Dictionary, ready: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.texture = UiDB.menu_icon("scroll")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(18, 18)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var t := _text(q.title, 14, "good" if ready else "text", true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(t)
	return row


func _item_row(id: String, have: int, need: int) -> Control:
	var done := have >= need
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	row.add_child(_Dot.new(done))
	var item := ItemDB.get_item(id)
	if item.icon != null:
		var ic := TextureRect.new()
		ic.texture = item.icon
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(22, 22)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
	var label := _text(item.name, 13, "text")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var count := _text("%d/%d" % [mini(have, need), need], 13, "good" if done else "text", true)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(count)
	var bar := UiBar.new("bar_fill_job_exp", Vector2(WIDTH - PAD * 2.0, 8))
	bar.set_values(mini(have, need), need)
	bar.size_flags_horizontal = Control.SIZE_FILL
	box.add_child(bar)
	return box


func _note(text: String, color: String, bold: bool) -> Label:
	var l := _text(text, 12, color, bold)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(WIDTH - PAD * 2.0, 0)
	return l


## The small status dot of an objective: a gold ring while open, a green disc with a check once complete.
class _Dot extends Control:
	var done := false

	func _init(is_done: bool) -> void:
		done = is_done
		custom_minimum_size = Vector2(14, 14)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var c := size / 2.0
		if done:
			draw_circle(c, 6.5, UiDB.color("good"))
			draw_polyline(PackedVector2Array([c + Vector2(-3, 0), c + Vector2(-1, 2.5), c + Vector2(3.5, -2.5)]), UiDB.color("title"), 2.0, true)
		else:
			draw_circle(c, 6.0, UiDB.color("line2"))
			draw_circle(c, 4.2, UiDB.color("gold"))
