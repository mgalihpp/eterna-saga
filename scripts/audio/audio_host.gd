extends Node
## Autoload "AudioHost": owns the audio player nodes of AudioManager and drives its clock.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioManager.setup(self)


func _process(delta: float) -> void:
	AudioManager.tick(delta)
