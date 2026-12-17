extends Node
## Drives an OnlineClient from the scene tree: it polls the socket every frame and keeps the client alive across scene changes.

var client: OnlineClient


func _process(delta: float) -> void:
	if client != null:
		client.poll(delta)
