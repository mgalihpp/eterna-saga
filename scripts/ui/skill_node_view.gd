class_name SkillNodeView
extends Control
## One skill of the tree: a 62x54 cell with the 40 px slot at (11,7). Draws the state of the design page
## (locked, learnable, learned, maxed, quest, pending) and handles click / double-click / right-click / drag.

const CELL := Vector2(62, 54)
const SLOT_AT := Vector2(11, 7)

var win: SkillWindow
var id := ""
var node: Dictionary
var plus: TextureButton
var _hover := false


func _init(w: SkillWindow, n: Dictionary) -> void:
	win = w
	node = n
	id = n.id
	size = CELL
	custom_minimum_size = CELL
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2(n.col, n.row) * CELL
	plus = UiKit.tiny_button(self, "btn_plus", SLOT_AT + Vector2(31, -6), _plus_pressed)
	plus.size = Vector2(14, 14)
	plus.ignore_texture_size = true
	plus.stretch_mode = TextureButton.STRETCH_SCALE
	plus.name = "Plus"


func _plus_pressed() -> void:
	win.add_point(id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER:
		_hover = true
		win.hud.show_tip(SkillWindow.skill_tip(win.hud.player, win.plan, id), self)
		queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_hover = false
		win.hud.hide_tip(self)
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		win.select(id)
		if mb.double_click:
			win.add_point(id)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		win.select(id)
		win.remove_point(id)


func refresh() -> void:
	var st := win.state(id)
	plus.visible = st in ["learnable", "learned"] and win.plan.add_blocker(id) == "" and win.plan.planned(id) == 0
	queue_redraw()


func _draw() -> void:
	var st := win.state(id)
	var lvl := win.plan.level(id)
	var learned := win.hud.player.skill_level(id)
	var pend := win.plan.planned(id)
	var slot := Rect2(SLOT_AT, Vector2(40, 40))
	draw_style_box(UiKit.box("slot"), slot)
	if win.selected == id:
		draw_style_box(UiKit.box("slot_selected"), Rect2(SLOT_AT - Vector2(3, 3), Vector2(46, 46)))
	elif _hover:
		draw_style_box(UiKit.box("slot_hover"), Rect2(SLOT_AT - Vector2(3, 3), Vector2(46, 46)))
	var icon := UiDB.skill_icon(id)
	var inner := Rect2(SLOT_AT + Vector2(3, 3), Vector2(34, 34))
	if icon != null:
		var tint := Color.WHITE
		var lock_kind: String = win.hud.player.lock_info(id, win.plan.pending).kind
		if st == "locked" or (st == "quest" and learned == 0):
			tint = Color(0.55, 0.55, 0.55)
		draw_texture_rect(icon, inner, false, tint)
		if st == "locked":
			# Prerequisite: reddish. Another job: blue.
			draw_rect(inner, Color(0.16, 0.22, 0.42, 0.5) if lock_kind == "job" else Color(0.227, 0.165, 0.165, 0.35))
		elif st == "quest" and learned == 0:
			draw_rect(inner, Color(0.45, 0.32, 0.05, 0.4))
		elif st == "learnable":
			var c := UiDB.color("panel")
			draw_rect(inner, Color(c.r, c.g, c.b, 0.42))
	if st == "maxed":
		draw_style_box(UiKit.box("skill_max_ring"), Rect2(SLOT_AT + Vector2(-5, -5), Vector2(50, 50)))
	var font := UiDB.title_font()
	if (learned > 0 or pend > 0) or st == "learnable":
		var t := "%d/%d" % [lvl, node.max_lv]
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(10)).x
		var p := SLOT_AT + Vector2(37 - w, 36)
		draw_string_outline(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(10), 3, Color.html("#2a1810"))
		draw_string(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(10), Color.html("#fff2c0"))
	if st == "locked":
		draw_texture(UiDB.frame("skill_lock"), SLOT_AT + Vector2(-4, 29))
	elif st == "quest":
		draw_texture(UiDB.frame("skill_quest"), SLOT_AT + Vector2(-4, 29))
	if pend > 0:
		var t := "+%d" % pend
		var pw := maxf(24.0, font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(10)).x + 10.0)
		draw_style_box(UiKit.box("skill_pending"), Rect2(SLOT_AT + Vector2(28, -7), Vector2(pw, 13)))
		draw_string(font, SLOT_AT + Vector2(28 + (pw - font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(10)).x) / 2.0, 3), t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(10), Color.WHITE)
	var parents: Array = node.get("from_parent", [])
	if not parents.is_empty():
		var chip := SLOT_AT + Vector2(-7, -7)
		draw_style_box(UiKit.box("skill_parent_chip"), Rect2(chip, Vector2(18, 18)))
		var pi := UiDB.skill_icon(str(parents[0]))
		if pi != null:
			draw_texture_rect(pi, Rect2(chip + Vector2(2, 2), Vector2(14, 14)), false)


func _get_drag_data(_at: Vector2) -> Variant:
	var s := SkillDB.get_skill(id)
	if s.type != "active" or win.hud.player.skill_level(id) < 1:
		return null
	win.hud.hide_tip()
	var pic := TextureRect.new()
	pic.texture = UiDB.skill_icon(id)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.size = Vector2(34, 34)
	pic.position = Vector2(-17, -17)
	pic.modulate = Color(1, 1, 1, 0.85)
	var holder := Control.new()
	holder.add_child(pic)
	set_drag_preview(holder)
	return {"kind": "skill", "id": id}
