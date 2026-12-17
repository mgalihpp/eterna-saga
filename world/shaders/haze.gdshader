// Eterna Saga - soft animated haze / fog band. Godot 4.x canvas_item.
// Two drifting layers of haze_512 make a slow moving fog; band_top / band_bottom (screen UV,
// 0 = top) limit it to a horizontal band (e.g. the lower half for morning mist, or the
// whole screen with band_top 0, band_bottom 1). Mix blend over the world, below the HUD.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D haze_tex : repeat_enable, filter_linear_mipmap, hint_default_transparent;
uniform vec4 haze_color : source_color = vec4(0.93, 0.91, 0.86, 1.0);
uniform float strength : hint_range(0.0, 1.0, 0.01) = 0.3;
uniform float speed : hint_range(0.0, 100.0, 0.5) = 8.0;
uniform vec2 direction = vec2(1.0, 0.2);
// World px covered by one texture repeat.
uniform float scale : hint_range(64.0, 4096.0, 1.0) = 900.0;
uniform float band_top : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float band_bottom : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform float band_soft : hint_range(0.0, 0.5, 0.01) = 0.15;
// Set every frame to the camera's top-left world position when this sits in a CanvasLayer.
uniform vec2 camera_offset = vec2(0.0, 0.0);
// Camera zoom: the layer is in screen px, the haze in world px (world = screen / zoom + camera_offset).
uniform float zoom : hint_range(0.1, 8.0, 0.01) = 1.0;

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 dir = normalize(direction + vec2(0.0001));
	vec2 p = world_pos / zoom + camera_offset;
	float a1 = texture(haze_tex, (p - dir * speed * TIME) / scale).a;
	float a2 = texture(haze_tex, (p * 1.37 + vec2(311.0, 173.0) - dir * speed * 1.6 * TIME) / scale).a;
	float density = smoothstep(0.15, 0.95, a1 * 0.65 + a2 * 0.45);
	float top = (band_top <= 0.0) ? 1.0 : smoothstep(band_top - band_soft, band_top + band_soft, SCREEN_UV.y);
	float bottom = (band_bottom >= 1.0) ? 1.0 : 1.0 - smoothstep(band_bottom - band_soft, band_bottom + band_soft, SCREEN_UV.y);
	float band = top * bottom;
	COLOR = vec4(haze_color.rgb, haze_color.a * density * band * strength);
}
