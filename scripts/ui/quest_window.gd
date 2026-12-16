class_name QuestWindow
extends UiWindow
## "Quest" (Alt+U): the quests in progress with their goal, progress, where the items come from and the
## reward, then the finished ones. The small tracker at the top right stays as the always-on summary.

const SIZE := Vector2(360, 340)

var hud: Hud
var body: RichTextLabel
var _key := ""


func _init(h: Hud) -> void:
	super._init("Quest", SIZE)
	hud = h
	position = Vector2(300, 110)
	var well := UiKit.nine(content, "inset", Vector2.ZERO, content.size)
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.position = Vector2(8, 6)
	body.size = content.size - Vector2(16, 12)
	body.scroll_active = true
	body.add_theme_font_size_override("normal_font_size", UiKit.fs(12))
	body.add_theme_font_size_override("bold_font_size", UiKit.fs(13))
	body.add_theme_color_override("default_color", UiDB.color("text"))
	content.add_child(body)


func sync() -> void:
	if not visible or hud.player == null:
		return
	var text := render()
	if text != _key:
		_key = text
		body.text = text


## The BBCode of the whole window (also what the tests read).
func render() -> String:
	var p := hud.player
	var out := ""
	var open := p.active_quests()
	if open.is_empty():
		out += "[color=#6c523f]Belum ada quest berjalan.[/color]\n"
	for q in open:
		out += _entry(q, false)
	var done: Array[Dictionary] = []
	for qid: String in p.quests:
		if p.quests[qid] == Player.QUEST_DONE and NpcDB.has_quest(qid):
			done.append(NpcDB.find_quest(qid))
	if not done.is_empty():
		out += "\n[color=#6c523f]Selesai[/color]\n"
		for q in done:
			out += _entry(q, true)
	return out


func _entry(q: Dictionary, finished: bool) -> String:
	var p := hud.player
	var giver := str(NpcDB.get_npc(str(q.get("npc", ""))).get("name", "")) if NpcDB.has_npc(str(q.get("npc", ""))) else ""
	var s := "[b][color=#8a5a10]%s[/color][/b]%s\n" % [q.title, "  [color=#2f8a3a]✓ selesai[/color]" if finished else ""]
	if giver != "":
		s += "[color=#6c523f]Dari %s[/color]\n" % giver
	if not finished:
		for id in q.need:
			var have := mini(p.inventory.count(id), q.need[id])
			var col := "#2f8a3a" if have >= q.need[id] else "#b8402a"
			s += "[color=%s]%s Kumpulkan %s %d/%d[/color]\n" % [col, "✓" if have >= q.need[id] else "•", ItemDB.get_item(id).name, have, q.need[id]]
		if p.quest_ready(q):
			s += "Lengkap! Serahkan ke %s.\n" % (giver if giver != "" else "NPC pemberi quest")
		else:
			s += "%s\n" % NpcDB.source_text(q)
	var r: Dictionary = q.reward
	var parts: Array[String] = []
	if r.keping > 0:
		parts.append("%d Keping" % r.keping)
	if r.exp > 0:
		parts.append("%d EXP" % r.exp)
	for id in r["items"]:
		parts.append("%d %s" % [r["items"][id], ItemDB.get_item(id).name])
	if not parts.is_empty():
		s += "[color=#6c523f]Hadiah:[/color] %s\n" % ", ".join(parts)
	return s + "\n"
