class_name TitleSettings
extends SettingsWindow
## The in-game Pengaturan window, opened from the main menu. There is no HUD, map or player here, so the
## parts of the window that talk to them are answered locally or hidden; every real setting is unchanged.


func _init() -> void:
	super._init(null)
	for c in content.get_children():
		if c is Button and (c as Button).text.begins_with("Simpan game"):
			c.visible = false


func _apply_feel() -> void:
	pass


func reset_panels() -> void:
	GameSettings.reset_panels()
	GameSettings.save_file()
	_status.text = "Posisi panel dikembalikan."


func replay_tours() -> void:
	GameSettings.reset_tours()
	GameSettings.save_file()
	_status.text = "Tutorial akan muncul lagi di dalam game."
