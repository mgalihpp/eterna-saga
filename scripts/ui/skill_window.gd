class_name SkillWindow
extends UiWindow
## Alt+S: the skill tree of the design page. One tab per job of the player's line, the 7-column grid of
## skill_tree.json, the lines between skills, a detail panel, and the footer (Pin ke hotbar, Reset, Batal,
## Terapkan). Clicking a skill's + (or double-clicking it) plans a point; right-click takes it back. Nothing
## is learned until Terapkan: SkillPlan holds the plan and Player.learn_skill applies it, so the rules
## (requirements, job line, points, quest skills) are always the real ones.

const GRID_INSET := Rect2(10, 60, 442, 332)
const GRID_ORIGIN := Vector2(14, 64)
const CELL := Vector2(62, 54)
const DETAIL := Rect2(460, 60, 190, 332)

var hud: Hud
var plan: SkillPlan
## Skill id -> its SkillNodeView, for every job of the line (not only the shown tab).
var rows: Dictionary = {}
var nodes: Dictionary = {}
var selected := ""
var shown_job := ""
var tab_buttons := {}
var grids := {}
var points_label: Label
var points_num: Label
var job_level_label: Label
var pin_button: Button
var apply_button: Button
var cancel_button: Button
var reset_button: Button
var job_button: Button
var hint_label: Label
var detail_name: Label
var detail_sub: Label
var detail_level: Label
var detail_level_title: Label
var detail_pips: Pips
var detail_body: RichTextLabel
var detail_icon: TextureRect
var detail_minus: TextureButton
var detail_plus: TextureButton
var detail_pending: Label
var _built_job := ""
var _key := ""
var _tabs_box := Control.new()


func _init(h: Hud) -> void:
	super("Skill", Vector2(660, 438))
	hud = h


func mark_dirty() -> void:
	_key = ""


func build() -> void:
	plan = SkillPlan.new(hud.player)
	plan.changed.connect(mark_dirty)
	add_child(_tabs_box)
	job_level_label = UiKit.label(self, "", 11, "muted", Vector2(430, 36))
	job_level_label.size = Vector2(110, 16)
	job_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	points_num = UiKit.label(self, "", 15, "gold_dk", Vector2(548, 32))
	points_num.size = Vector2(20, 20)
	points_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	points_label = UiKit.label(self, "Poin skill", 11, "muted", Vector2(574, 36))
	UiKit.nine(self, "inset", GRID_INSET.position, GRID_INSET.size)
	UiKit.nine(self, "inset", DETAIL.position, DETAIL.size)
	_build_detail()
	pin_button = UiKit.button(self, "Pin ke hotbar", "normal", _pin)
	pin_button.position = Vector2(12, 400)
	pin_button.size = Vector2(104, 28)
	job_button = UiKit.button(self, "Ganti job...", "gold", _job_button_pressed)
	job_button.position = Vector2(122, 400)
	job_button.size = Vector2(96, 28)
	reset_button = UiKit.button(self, "Reset", "normal", _reset)
	reset_button.position = Vector2(398, 400)
	reset_button.size = Vector2(70, 28)
	cancel_button = UiKit.button(self, "Batal", "normal", plan.cancel)
	cancel_button.position = Vector2(474, 400)
	cancel_button.size = Vector2(80, 28)
	apply_button = UiKit.button(self, "Terapkan", "primary", _apply)
	apply_button.position = Vector2(560, 400)
	apply_button.size = Vector2(90, 28)
	hint_label = UiKit.label(self, "", 11, "muted", Vector2(226, 406))
	_rebuild()


func _build_detail() -> void:
	var d := DETAIL.position
	var frame := UiKit.nine(self, "slot", d + Vector2(9, 9), Vector2(40, 40))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_icon = TextureRect.new()
	detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	detail_icon.position = d + Vector2(12, 12)
	detail_icon.size = Vector2(34, 34)
	detail_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(detail_icon)
	detail_name = UiKit.label(self, "", 14, "header", d + Vector2(56, 8))
	detail_name.size = Vector2(128, 20)
	detail_name.clip_text = true
	detail_sub = UiKit.label(self, "", 10, "muted", d + Vector2(56, 29))
	_rule(d + Vector2(8, 57))
	detail_level_title = UiKit.label(self, "Level", 11, "muted", d + Vector2(8, 62))
	detail_level = UiKit.label(self, "", 12, "text", d + Vector2(100, 61))
	detail_level.size = Vector2(80, 16)
	detail_level.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	detail_pips = Pips.new()
	detail_pips.position = d + Vector2(8, 80)
	add_child(detail_pips)
	detail_body = RichTextLabel.new()
	detail_body.bbcode_enabled = true
	detail_body.position = d + Vector2(8, 94)
	detail_body.size = Vector2(174, 206)
	detail_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_body.add_theme_font_size_override("normal_font_size", UiKit.fs(11))
	detail_body.add_theme_font_size_override("bold_font_size", UiKit.fs(11))
	detail_body.add_theme_color_override("default_color", UiDB.color("text"))
	add_child(detail_body)
	detail_minus = UiKit.tiny_button(self, "btn_minus", d + Vector2(8, 308), func() -> void: remove_point(selected))
	detail_plus = UiKit.tiny_button(self, "btn_plus", d + Vector2(31, 308), func() -> void: add_point(selected))
	for t: TextureButton in [detail_minus, detail_plus]:
		t.ignore_texture_size = true
		t.stretch_mode = TextureButton.STRETCH_SCALE
		t.size = Vector2(18, 18)
	detail_pending = UiKit.label(self, "", 10, "good", d + Vector2(56, 310))
	detail_pending.size = Vector2(126, 14)
	detail_pending.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _rule(pos: Vector2) -> void:
	var rule := ColorRect.new()
	rule.color = Color(UiDB.color("line"), 0.3)
	rule.position = pos
	rule.size = Vector2(174, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rule)


# --- structure ---------------------------------------------------------------------------

## Tabs and grids follow the player's job line; rebuilt when the job changes.
func _rebuild() -> void:
	var p := hud.player
	_built_job = p.job
	rows.clear()
	nodes.clear()
	tab_buttons.clear()
	for c in grids.values():
		remove_child(c)
		c.queue_free()
	grids.clear()
	for c in _tabs_box.get_children():
		_tabs_box.remove_child(c)
		c.queue_free()
	var chain := SkillDB.job_chain(p.job)
	for i in chain.size():
		var j := chain[i]
		var b := Button.new()
		b.text = SkillDB.job_info(j).name
		b.position = Vector2(12 + i * 110, 32)
		b.size = Vector2(106, 24)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", UiKit.fs(12))
		b.pressed.connect(show_job.bind(j))
		b.name = "Tab_" + j
		_tabs_box.add_child(b)
		tab_buttons[j] = b
		var g := Grid.new(self, j)
		g.position = GRID_ORIGIN
		g.visible = false
		add_child(g)
		grids[j] = g
		for n: Dictionary in UiDB.job_tree(j).nodes:
			nodes[n.id] = n
			var v := SkillNodeView.new(self, n)
			g.add_child(v)
			rows[n.id] = v
	var kids := SkillDB.children_of(p.job)
	if kids.size() <= 3:
		for k in kids.size():
			var lock := Button.new()
			lock.text = SkillDB.job_info(kids[k]).name
			lock.icon = UiDB.frame("skill_lock")
			lock.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			lock.position = Vector2(12 + (chain.size() + k) * 110, 32)
			lock.size = Vector2(106, 24)
			lock.disabled = true
			var why := p.change_job_blocker(kids[k])
			lock.tooltip_text = "Butuh job %s. %s" % [SkillDB.job_info(kids[k]).name, "Syarat ganti job: " + why if why != "" else "Syarat terpenuhi: tekan tombol Ganti job."]
			lock.focus_mode = Control.FOCUS_NONE
			lock.add_theme_font_size_override("font_size", UiKit.fs(12))
			for st in ["normal", "hover", "pressed", "disabled"]:
				lock.add_theme_stylebox_override(st, UiKit.box("tab_inactive"))
			lock.add_theme_color_override("font_disabled_color", UiDB.color("muted"))
			_tabs_box.add_child(lock)
	show_job(p.job if grids.has(p.job) else chain[0])
	if selected == "" or not nodes.has(selected):
		selected = ""
	_key = ""


func show_job(j: String) -> void:
	shown_job = j
	for id: String in grids:
		(grids[id] as Grid).visible = id == j
	_style_tabs()
	if selected != "" and nodes.has(selected) and SkillDB.get_skill(selected).job != j:
		selected = ""
	mark_dirty()


func _style_tabs() -> void:
	for id: String in tab_buttons:
		var b: Button = tab_buttons[id]
		var frame := "tab_active" if id == shown_job else "tab_inactive"
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, UiKit.box(frame))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var col := UiDB.color("text") if id == shown_job else UiDB.color("muted")
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, col)


# --- state and actions -----------------------------------------------------------------------

## "locked", "learnable", "learned", "maxed" or "quest" for a skill, counting the planned points.
func state(id: String) -> String:
	var n: Dictionary = nodes[id]
	if n.quest and not hud.player.quest_skills_open:
		return "quest"
	var lvl := plan.level(id)
	if lvl >= n.max_lv:
		return "maxed"
	if hud.player.requirement_problem(id, plan.pending) != "":
		return "learned" if lvl > 0 else "locked"
	return "learned" if lvl > 0 else "learnable"


func select(id: String) -> void:
	selected = id
	mark_dirty()


func add_point(id: String) -> bool:
	if id == "" or not nodes.has(id):
		return false
	var why := plan.add_blocker(id)
	if why != "":
		hud.add_message("Skill: %s" % why)
		return false
	return plan.add(id)


func remove_point(id: String) -> bool:
	return id != "" and plan.remove(id)


func _apply() -> void:
	var n := plan.apply()
	hud.add_message("%d poin skill dipakai." % n)
	hud.hide_tip()


func _reset() -> void:
	plan.cancel()
	var back := hud.player.reset_skills()
	hud.add_message("Semua skill direset: %d poin kembali." % back)
	mark_dirty()


func _pin() -> void:
	if selected == "" or hud.player.skill_level(selected) < 1 or SkillDB.get_skill(selected).type != "active":
		hud.add_message("Pilih skill aktif yang sudah dipelajari dulu.")
		return
	hud.add_message("%s dipasang di F%d" % [SkillDB.get_skill(selected).name, hud.pin_skill(selected) + 1])


## True while _change_job asks, so the HUD can tell this request from any other Player.ask().
var job_request_open := false


var _job_click_frame := -100


## Remembers a real left-button release over the job button (seen before the GUI turns it into `pressed`).
func _input(event: InputEvent) -> void:
	super._input(event)
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and visible and job_button.get_global_rect().has_point(mb.position):
		_job_click_frame = Engine.get_process_frames()


## A press counts only when the pointer is on the button and a real mouse release over it just happened.
func _job_button_pressed() -> void:
	var fresh := Engine.get_process_frames() - _job_click_frame <= 2
	if job_button.is_hovered() and fresh:
		_change_job()
	else:
		log_job_attempt("refused: hovered=%s fresh=%s" % [job_button.is_hovered(), fresh])


## Writes who asked for the job panel into user://job_panel.log (build, job, level, stack).
func log_job_attempt(what: String) -> void:
	var f := FileAccess.open("user://job_panel.log", FileAccess.READ_WRITE if FileAccess.file_exists("user://job_panel.log") else FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line("[%s] build=%s job=%s lv=%d %s" % [Time.get_datetime_string_from_system(), GameSettings.BUILD, hud.player.job, hud.player.job_level, what])
	for fr: Dictionary in get_stack():
		f.store_line("    %s:%d %s" % [fr.source, fr.line, fr.function])
	f.close()


## Only the "Ganti job..." button calls this, and only a job whose conditions are met is offered.
## Nothing else in the window (+, Terapkan, Batal, Reset, Pin, a skill icon) can open the job panel.
func _change_job() -> void:
	var p := hud.player
	var kids: Array = SkillDB.children_of(p.job).filter(func(j: String) -> bool: return p.change_job_blocker(j) == "")
	if kids.is_empty():
		var why := p.change_job_blocker(SkillDB.children_of(p.job)[0]) if not SkillDB.children_of(p.job).is_empty() else "tidak ada job lanjutan"
		hud.add_message("Belum bisa ganti job: %s" % why)
		return
	var names: Array = kids.map(func(j: String) -> String: return SkillDB.job_info(j).name)
	log_job_attempt("opened")
	job_request_open = true
	p.ask("Ganti job ke:", names, func(i: int) -> void: p.change_job(kids[i]))
	job_request_open = false


func sync() -> void:
	var p := hud.player
	if p == null:
		return
	if p.job != _built_job:
		_rebuild()
	if not visible:
		return
	var key := JSON.stringify([p.skill_levels, plan.pending, p.skill_points, p.job_level, p.job, selected, shown_job])
	if key == _key:
		return
	_key = key
	_refresh()


func _refresh() -> void:
	var p := hud.player
	job_level_label.text = "Job Lv %d" % p.job_level
	points_num.text = str(plan.points_left())
	for id: String in rows:
		(rows[id] as SkillNodeView).refresh()
	for g: Grid in grids.values():
		g.queue_redraw()
	apply_button.disabled = plan.total() == 0
	cancel_button.disabled = plan.total() == 0
	var learned_any := false
	for id: String in p.skill_levels:
		learned_any = learned_any or not SkillDB.get_skill(id).quest
	reset_button.disabled = not learned_any and plan.total() == 0
	var can_pin: bool = selected != "" and p.skill_level(selected) > 0 and SkillDB.get_skill(selected).type == "active"
	pin_button.disabled = not can_pin
	var kids := SkillDB.children_of(p.job)
	job_button.visible = not kids.is_empty()
	var first_why := p.change_job_blocker(kids[0]) if not kids.is_empty() else ""
	job_button.disabled = first_why != ""
	job_button.tooltip_text = first_why if first_why != "" else "Pilih job lanjutan"
	_refresh_detail()


func _refresh_detail() -> void:
	var has := selected != "" and nodes.has(selected)
	for c: CanvasItem in [detail_icon, detail_name, detail_sub, detail_level, detail_level_title, detail_pips, detail_body, detail_minus, detail_plus]:
		c.visible = has
	detail_pending.text = ""
	if not has:
		detail_name.visible = true
		detail_name.text = "Pilih skill"
		detail_body.visible = true
		detail_body.text = ""
		return
	var s := SkillDB.get_skill(selected)
	var n: Dictionary = nodes[selected]
	detail_icon.texture = UiDB.skill_icon(selected)
	detail_name.text = s.name
	var kind := "Aktif" if s.type == "active" else "Pasif"
	if n.quest:
		kind = "Quest"
	detail_sub.text = "%s%s" % [kind, "" if str(s.element) in ["", "null", "<null>", "neutral", "netral"] or s.element == null else " / " + str(s.element).capitalize()]
	var lvl := plan.level(selected)
	detail_level.text = "%d/%d" % [lvl, n.max_lv]
	detail_pips.set_levels(hud.player.skill_level(selected), plan.planned(selected), n.max_lv)
	var text := ""
	var lock := hud.player.lock_info(selected, plan.pending)
	if lock.kind != "" and not (lock.kind == "quest" and hud.player.skill_level(selected) > 0):
		var lc: String = {"job": "#2a5aa8", "prereq": "#b8402a", "quest": "#8a6a2a"}[lock.kind]
		text += "[color=%s]🔒 %s[/color]\n\n" % [lc, lock.text]
	var lines := plan.requirement_lines(selected)
	if not lines.is_empty():
		text += "[color=#6c523f]Syarat[/color]\n"
		for l in lines:
			var col := "#2f8a3a" if l.ok else "#b8402a"
			text += "[color=%s]%s %s%s[/color]\n" % [col, "✓" if l.ok else "✗", l.text, " (%s)" % l.parent_job if l.parent_job != "" else ""]
	if not (n.required_by as Array).is_empty():
		var opens: Array = (n.required_by as Array).map(func(x: Variant) -> String: return SkillDB.get_skill(str(x)).name)
		text += "[color=#6c523f]Membuka[/color]\n%s\n" % ", ".join(opens)
	text += "\n" + str(s.desc)
	detail_body.text = text
	detail_plus.disabled = plan.add_blocker(selected) != ""
	detail_minus.disabled = not plan.can_remove(selected)
	if plan.planned(selected) > 0:
		detail_pending.text = "+%d belum diterapkan" % plan.planned(selected)


# --- tooltip text -----------------------------------------------------------------------------

## Tooltip data of a skill: name, kind, description and, while it cannot be learned, what it needs.
static func skill_tip(player: Player, plan: SkillPlan, id: String) -> Dictionary:
	var pl := plan if plan != null else SkillPlan.new(player)
	var s := SkillDB.get_skill(id)
	var lvl := pl.level(id)
	var lines := pl.requirement_lines(id)
	var req: Array = []
	for l in lines:
		req.append({"text": "%s%s" % [l.text, " (%s)" % l.parent_job if l.parent_job != "" else ""], "ok": l.ok})
	var rows: Array = [["Level", "%d / %d" % [lvl, s.max_level]]]
	var cast := player.skill_cast(id)
	if not cast.is_empty() and s.type == "active":
		rows.append(["SP", str(cast.sp)])
	var tip := {
		"icon": UiDB.skill_icon(id),
		"title": s.name,
		"sub": "Aktif" if s.type == "active" else "Pasif",
		"rows": rows,
		"body": str(s.desc),
		"req": req,
	}
	var lock := player.lock_info(id, pl.pending)
	if lock.kind == "prereq":
		tip.head = "Terkunci. Butuh:"
	elif lock.kind != "":
		tip.warn = lock.text
	return tip


# --- inner classes ----------------------------------------------------------------------------

## Level pips: gold learned, green planned, empty.
class Pips extends Control:
	var learned := 0
	var planned := 0
	var total := 0

	func set_levels(l: int, p: int, t: int) -> void:
		learned = l
		planned = p
		total = t
		custom_minimum_size = Vector2(174, 8)
		size = custom_minimum_size
		queue_redraw()

	func _draw() -> void:
		var gap := 4.0
		var w := (174.0 - gap * (total - 1)) / maxf(total, 1)
		for i in total:
			var c := Color.html("#e8dcc0")
			if i < learned:
				c = UiDB.color("gold")
			elif i < learned + planned:
				c = Color.html("#5cb84a")
			var r := Rect2(i * (w + gap), 0, w, 8)
			draw_rect(r, c)
			draw_rect(r, Color(UiDB.color("line"), 0.55), false, 1.0)


## Background, quest strip and the lines between skills of one job tab.
class Grid extends Control:
	var win: SkillWindow
	var job := ""

	func _init(w: SkillWindow, j: String) -> void:
		win = w
		job = j
		size = Vector2(434, 324)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var tree := UiDB.job_tree(job)
		var dot := UiDB.frame("skill_tree_dot")
		draw_rect(Rect2(Vector2(-4, -4), Vector2(442, 332)), UiDB.color("inset"))
		for cx in 7:
			for cy in 6:
				draw_texture(dot, Vector2(cx, cy) * CELL)
		var qrow: int = tree.quest_row
		draw_line(Vector2(0, qrow * CELL.y - 3), Vector2(434, qrow * CELL.y - 3), Color.html("#a07c5a"), 1.0)
		var font := ThemeDB.fallback_font
		var qt := "Skill quest (0 poin)"
		draw_string(font, Vector2(430 - font.get_string_size(qt, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(10)).x, qrow * CELL.y + 8), qt, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(10), UiDB.color("muted"))
		var met_lines: Array = []
		var unmet_lines: Array = []
		for l: Dictionary in tree.lines:
			var met := win.plan.level(str(l["from"])) >= int(l.level)
			(met_lines if met else unmet_lines).append(l)
		for l: Dictionary in unmet_lines:
			_line(l, Color.html("#a07c5a"), 2.0, true)
		for l: Dictionary in met_lines:
			_line(l, Color.html("#c8902a"), 2.6, false)
			_line(l, Color(1.0, 0.914, 0.659, 0.8), 1.0, false)

	func _line(l: Dictionary, color: Color, width: float, dashed: bool) -> void:
		var pts: Array = l.points
		var dotted: bool = l.kind == "any"
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1]) * CELL
			var b := Vector2(pts[i + 1][0], pts[i + 1][1]) * CELL
			if a.is_equal_approx(b):
				continue
			if dotted:
				draw_dashed_line(a, b, color, width, 3.2, true)
			elif dashed:
				draw_dashed_line(a, b, color, width, 4.5, true)
			else:
				draw_line(a, b, color, width, true)
		if width > 2.0 and pts.size() >= 2:
			var last := Vector2(pts[-1][0], pts[-1][1]) * CELL
			var prev := Vector2(pts[-2][0], pts[-2][1]) * CELL
			var horizontal := absf(last.x - prev.x) > absf(last.y - prev.y)
			var tex := UiDB.frame("skill_arrow_right" if horizontal else "skill_arrow_down")
			draw_texture(tex, last - tex.get_size() / 2.0, color)
