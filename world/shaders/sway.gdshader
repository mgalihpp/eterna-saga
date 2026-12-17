// Eterna Saga - wind sway for foliage props (meta sway > 0). Godot 4.x canvas_item.
// Moves vertices sideways in proportion to their height above the sprite's bottom edge, so
// the base stays planted and the top bends. Each instance gets its own phase from its world
// position, so a row of trees never moves in lockstep.
// Set strength = meta sway * 6 (px at the top) per prop, or share one material per sway value.
shader_type canvas_item;

// Horizontal offset in px at the very top of the sprite.
uniform float strength : hint_range(0.0, 40.0, 0.1) = 4.0;
// Sway cycles per second (radians/s scale).
uniform float speed : hint_range(0.0, 10.0, 0.01) = 1.3;
// Extra slow gust on top of the sway.
uniform float gust_strength : hint_range(0.0, 1.0, 0.01) = 0.35;
uniform float gust_speed : hint_range(0.0, 2.0, 0.01) = 0.21;
uniform vec2 wind_direction = vec2(1.0, 0.0);
// >1 keeps the lower part stiffer (trunks), 1 = linear bend.
uniform float bend_power : hint_range(0.5, 4.0, 0.05) = 1.6;
// true: height from UV.y (whole texture per sprite, not atlas regions).
// false: height from VERTEX.y with bottom_y (local y of the sprite's bottom edge) and height_px.
uniform bool use_uv_height = true;
uniform float bottom_y = 0.0;
uniform float height_px = 128.0;

void vertex() {
	float h;
	if (use_uv_height) {
		h = 1.0 - UV.y;
	} else {
		h = (bottom_y - VERTEX.y) / max(height_px, 1.0);
	}
	h = pow(clamp(h, 0.0, 1.0), bend_power);

	vec2 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	float phase = dot(origin, vec2(0.0123, 0.0217)) * 6.2832;
	float sway = sin(TIME * speed + phase) * 0.7 + sin(TIME * speed * 2.3 + phase * 1.7) * 0.3;
	float gust = (sin(TIME * gust_speed + origin.x * 0.0021) * 0.5 + 0.5) * gust_strength;

	vec2 dir = normalize(wind_direction + vec2(0.0001));
	VERTEX += dir * (sway + gust) * strength * h;
	// A tiny dip keeps the bend looking like an arc instead of a shear.
	VERTEX.y += abs(sway) * strength * 0.08 * h;
}
