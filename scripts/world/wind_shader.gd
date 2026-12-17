class_name WindShader
extends RefCounted
## A gentle sway for trees and bushes: the top of the sprite moves, the base stays planted.

const CODE := """
shader_type canvas_item;
uniform float strength = 8.0;
varying float sway;
void vertex() {
	float h = 1.0 - UV.y;
	float phase = MODEL_MATRIX[3].x * 0.013 + MODEL_MATRIX[3].y * 0.007;
	VERTEX.x += sin(TIME * 1.3 + phase) * strength * h * h;
}
"""

const WORLD_SHADER := "res://world/shaders/sway.gdshader"

static var _shader: Shader
static var _world_by_strength: Dictionary = {}
static var _by_strength: Dictionary = {}


## One shared material per strength (props of one kind share it).
static func material_for(node: Node) -> ShaderMaterial:
	if node.has_meta("world_sway"):
		return _world_material(float(node.get_meta("world_sway")))
	var s := float(node.get_meta("sway", 8.0))
	if not _by_strength.has(s):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = CODE
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("strength", s)
		_by_strength[s] = m
	return _by_strength[s]


## The pack's own sway shader (strength = sway * 6 px at the top of the sprite), one material per strength.
static func _world_material(strength: float) -> ShaderMaterial:
	if not _world_by_strength.has(strength):
		var m := ShaderMaterial.new()
		m.shader = load(WORLD_SHADER) as Shader
		m.set_shader_parameter("strength", strength)
		_world_by_strength[strength] = m
	return _world_by_strength[strength]
