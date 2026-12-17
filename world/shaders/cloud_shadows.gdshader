// Eterna Saga - drifting cloud shadows. Godot 4.x canvas_item.
// Multiplies whatever is below by a plum shadow tint wherever cloud_shadow_512 has alpha.
// Use on a ColorRect / Sprite2D that covers the map above the ground layer (world space,
// camera_offset = 0), or on a full-screen ColorRect in a CanvasLayer and set camera_offset
// every frame to the camera's top-left world position so the clouds stay put on the ground.
shader_type canvas_item;
render_mode blend_mul, unshaded;

uniform sampler2D shadow_tex : repeat_enable, filter_linear_mipmap, hint_default_transparent;
uniform float strength : hint_range(0.0, 1.0, 0.01) = 0.35;
// World px per second.
uniform float speed : hint_range(0.0, 200.0, 0.5) = 18.0;
uniform vec2 direction = vec2(1.0, 0.35);
// World px covered by one 512 texture repeat (1536 = clouds 3x the texture size).
uniform float scale : hint_range(128.0, 8192.0, 1.0) = 1536.0;
uniform vec2 camera_offset = vec2(0.0, 0.0);
// Camera zoom: the layer is in screen px, the clouds in world px (world = screen / zoom + camera_offset).
uniform float zoom : hint_range(0.1, 8.0, 0.01) = 1.0;

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 p = world_pos / zoom + camera_offset - normalize(direction + vec2(0.0001)) * speed * TIME;
	vec4 s = texture(shadow_tex, p / scale);
	float a = clamp(s.a * strength, 0.0, 1.0);
	// blend_mul: output 1.0 leaves the ground untouched.
	COLOR = vec4(mix(vec3(1.0), s.rgb * 1.6, a), 1.0);
}
