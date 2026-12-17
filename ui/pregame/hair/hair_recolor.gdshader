shader_type canvas_item;
// Eterna Saga hair recolour. Hair sheets are baked in a grey ramp (line .08, shade .36, base .62, light .88).
// The red of the grey value picks a colour from a 256x1 ramp (hair/ramps/hair_<id>.png).
// Saturated pixels (hair ties) pass through unchanged.
uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;   // modulate * self_modulate (fades, death tint) keep working
}

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float sat = max(t.r, max(t.g, t.b)) - min(t.r, min(t.g, t.b));
	vec3 mapped = texture(ramp, vec2(clamp(t.r, 0.0, 1.0) * (255.0 / 256.0) + 0.5 / 256.0, 0.5)).rgb;
	float k = smoothstep(0.04, 0.14, sat);
	COLOR = vec4(mix(mapped, t.rgb, k), t.a) * v_modulate;
}
