class_name PlayerTag
extends Node2D
## The name over the local player's head, drawn like the other players' so everyone reads the same.

var player: Player


func _ready() -> void:
	z_index = 1


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var name_text := str(CharacterSession.character.get("name", ""))
	if name_text == "":
		return
	var font := UiDB.name_font()
	var head := -108.0
	var nw := font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string_outline(font, Vector2(-nw / 2.0, head), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.85))
	draw_string(font, Vector2(-nw / 2.0, head), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, RemotePlayer.NAME_COLOR)
	var sub := "%s  Lv.%d" % [str(SkillDB.job_info(player.job).name) if SkillDB.has_job(player.job) else player.job.capitalize(), player.level]
	var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	draw_string_outline(font, Vector2(-sw / 2.0, head + 12.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0, 0, 0, 0.85))
	draw_string(font, Vector2(-sw / 2.0, head + 12.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, RemotePlayer.JOB_COLOR)
