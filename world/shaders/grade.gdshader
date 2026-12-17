// Eterna Saga - colour grade with a 16x16x16 LUT laid out as a 256 x 16 strip
// (16 slices along x, slice = blue, x inside slice = red, y = green):
// luts/grade_town.png, grade_forest.png, grade_highland.png, grade_sewer.png, grade_neutral.png.
// Put on a full-screen ColorRect in a CanvasLayer above the world and below the HUD.
// Import the LUT PNGs with filter linear, mipmaps off; no sRGB hint here, values are used raw.
// Cross-fade between maps by tweening intensity (or swap lut while intensity is 0).
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D lut : repeat_disable, filter_linear;
uniform float intensity : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform float lut_size = 16.0;

vec3 lut_sample(vec3 c) {
	float n = lut_size;
	c = clamp(c, 0.0, 1.0);
	float b = c.b * (n - 1.0);
	float b0 = floor(b);
	float b1 = min(b0 + 1.0, n - 1.0);
	float f = b - b0;
	// Texel centres inside one slice.
	float x = (c.r * (n - 1.0) + 0.5) / (n * n);
	float y = (c.g * (n - 1.0) + 0.5) / n;
	vec3 s0 = texture(lut, vec2(x + b0 / n, y)).rgb;
	vec3 s1 = texture(lut, vec2(x + b1 / n, y)).rgb;
	return mix(s0, s1, f);
}

void fragment() {
	vec4 src = textureLod(screen_texture, SCREEN_UV, 0.0);
	vec3 graded = lut_sample(src.rgb);
	COLOR = vec4(mix(src.rgb, graded, intensity), 1.0);
}
