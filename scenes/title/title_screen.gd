class_name TitleScreen
extends Control
## Start screen: the title music plays here (AudioManager "title"), then "Mulai" loads the game map.

const GAME_SCENE := "res://scenes/test/grassland_test.tscn"

var start_button: Button
var quit_button: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.12, 0.1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	var title := Label.new()
	title.text = "Eterna Saga"
	title.add_theme_font_size_override("font_size", 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := Label.new()
	sub.text = "Petualangan dimulai dari gerbang padang rumput"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.modulate = Color(1, 1, 1, 0.7)
	box.add_child(sub)
	start_button = Button.new()
	start_button.text = "Mulai Game"
	start_button.custom_minimum_size = Vector2(240, 44)
	start_button.pressed.connect(start_game)
	box.add_child(start_button)
	quit_button = Button.new()
	quit_button.text = "Keluar"
	quit_button.custom_minimum_size = Vector2(240, 44)
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	box.add_child(quit_button)
	AudioManager.title_screen()
	start_button.grab_focus()


func start_game() -> void:
	get_tree().change_scene_to_file(GAME_SCENE)
