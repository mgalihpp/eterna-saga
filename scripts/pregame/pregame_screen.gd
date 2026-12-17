class_name PregameScreen
extends Control
## One screen of the pre-game flow. Pregame (the root) swaps screens in and out of its stage; a screen lays itself out at
## the spec's rects (1920x1080 design units) and tells Pregame where to go next.

## Keycap hints at the bottom right: [[key, label], ...].
var key_hints: Array = []
## Veil over the meadow behind this screen (spec veil.alpha).
var veil_alpha := 0.28
## Logo rect (login, server, loading); an empty Rect2 hides the logo and its rays.
var logo_rect := Rect2()
var host: Pregame
var net: NetClient:
	get:
		return host.net


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = PregameKit.DESIGN


## Called once the screen is in the tree and host is set.
func open(_args := {}) -> void:
	pass


## Esc: back one step. Default does nothing.
func esc() -> void:
	pass


func message(text: String, kind := "info") -> void:
	if host != null:
		host.status_message = text
		host.status_kind = kind
