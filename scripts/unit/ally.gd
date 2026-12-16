class_name Ally
extends Unit
## A friendly stand-in for a party member. The game has no multiplayer, so skills that need a
## second person (Vigil Tether, Murmured Hastening, Hallowed Shelter, Troubadour ensembles) are
## aimed at an Ally. It stands where it is put, never attacks, and can hold a job and a weapon;
## a debug spawn or test places one next to the player.

const COLOR := Color(0.45, 0.8, 1.0)

var job := "fledgling"
var weapon_type := "unarmed"
var skill_levels: Dictionary[String, int] = {}
var display_name := "Kawan"


func _ready() -> void:
	max_hp = 500
	hp = max_hp
	head_y = -50.0
	race = "human"
	super._ready()


func skill_level(id: String) -> int:
	return skill_levels.get(id, 0)


## The skills a Troubadour partner would know: all of them at full level, for ensembles.
func learn_all_of_job() -> void:
	for id in SkillDB.ids_for_job(job):
		skill_levels[id] = SkillDB.get_skill(id).max_level


func pick_offset() -> Vector2:
	return Vector2(0, -34)


func pick_radius() -> float:
	return 22.0


func picked(world_pos: Vector2) -> bool:
	return (world_pos - (position + pick_offset())).length() <= pick_radius()


func _draw() -> void:
	draw_shadow(14.0)
	draw_circle(Vector2(0, -26), 14.0, COLOR)
	draw_circle(Vector2(0, -50), 9.0, COLOR.lightened(0.3))
	var font := ThemeDB.fallback_font
	var label := "%s (%s)" % [display_name, job]
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string_outline(font, Vector2(-w / 2.0, 16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(-w / 2.0, 16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COLOR)
	if has_buff("tp_vigil_tether_mark"):
		draw_arc(Vector2(0, -26), 20.0, 0.0, TAU, 20, Color(1, 0.81, 0.29), 2.0)
	draw_hp_bar(-62.0, 32.0)
	queue_redraw()
