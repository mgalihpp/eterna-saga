// Eterna Saga - water (canal, pond, sludge). Godot 4.x canvas_item.
// Put this on the CanvasItem that draws the water cells with the same screen-space UV as the
// ground (UV = world px / 128) and texture = tiles/water_canal.png or tiles/sludge_water.png.
// Motion: flow-map style scroll of two noise layers (two phases blended so the scroll never
// stretches), cel-banded ripple highlights, depth tint, and foam where edge_mask is white.
shader_type canvas_item;

// R/G/B = three tileable noise layers (ground/overlays/water_noise_256.png). Import with repeat on.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap, hint_default_black;
// Optional flow map in map space (RG = direction, 0.5 = still). Sampled like edge_mask.
uniform sampler2D flow_map : filter_linear, hint_default_black;
uniform bool use_flow_map = false;
uniform vec2 flow_direction = vec2(1.0, 0.5);
uniform float flow_speed : hint_range(0.0, 2.0, 0.01) = 0.12;
// How far one flow cycle drags the noise (in noise UV).
uniform float flow_strength : hint_range(0.0, 1.0, 0.01) = 0.25;
// World px -> noise UV. 1/256 = one noise tile per 256 world px.
uniform float noise_scale : hint_range(0.0005, 0.02, 0.0005) = 0.004;
uniform float detail_scale : hint_range(0.5, 6.0, 0.1) = 2.3;
uniform float detail_speed : hint_range(0.0, 1.0, 0.01) = 0.05;

uniform vec4 shallow_color : source_color = vec4(0.42, 0.68, 0.66, 1.0);
uniform vec4 deep_color : source_color = vec4(0.16, 0.34, 0.42, 1.0);
// 0 = texture colour only, 1 = full depth tint.
uniform float depth_strength : hint_range(0.0, 1.0, 0.01) = 0.45;

uniform vec4 ripple_color : source_color = vec4(0.86, 0.96, 0.92, 1.0);
uniform float ripple_strength : hint_range(0.0, 1.0, 0.01) = 0.45;
// Ripples are flat contour lines of the moving noise (cel look).
uniform float ripple_density : hint_range(1.0, 16.0, 0.1) = 4.5;
uniform float ripple_speed : hint_range(0.0, 2.0, 0.01) = 0.2;
uniform float ripple_width : hint_range(0.01, 0.5, 0.01) = 0.1;
// Share of the surface that shows ripple lines.
uniform float ripple_coverage : hint_range(0.0, 1.0, 0.01) = 0.45;
// Wobble of the base texture, in texture UV.
uniform float distortion : hint_range(0.0, 0.05, 0.001) = 0.012;

// Shore mask in map space: white = edge (foam + shallow), black = open water.
uniform sampler2D edge_mask : filter_linear, hint_default_black;
uniform bool use_edge_mask = false;
// World rect the edge_mask / flow_map covers: xy = top-left world px, zw = size in world px.
uniform vec4 edge_mask_rect = vec4(0.0, 0.0, 2048.0, 2048.0);
uniform vec4 foam_color : source_color = vec4(0.96, 0.97, 0.92, 0.9);
uniform float foam_width : hint_range(0.0, 1.0, 0.01) = 0.35;
uniform float foam_speed : hint_range(0.0, 4.0, 0.01) = 1.2;

varying vec2 world_pos;
varying vec4 vert_color;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vert_color = COLOR;
}

void fragment() {
	vec2 nuv = world_pos * noise_scale;
	vec2 muv = (world_pos - edge_mask_rect.xy) / max(edge_mask_rect.zw, vec2(1.0));

	vec2 flow = normalize(flow_direction + vec2(0.0001));
	if (use_flow_map) {
		vec2 f = texture(flow_map, muv).rg * 2.0 - 1.0;
		flow = (length(f) > 0.01) ? f : vec2(0.0);
	}

	// Two phases half a cycle apart; each fades out exactly when it jumps back.
	float t = TIME * flow_speed;
	float ph0 = fract(t);
	float ph1 = fract(t + 0.5);
	float w = abs(ph0 * 2.0 - 1.0);
	vec2 uv0 = nuv - flow * ph0 * flow_strength;
	vec2 uv1 = nuv - flow * ph1 * flow_strength + vec2(0.37, 0.61);
	float n_flow = mix(texture(noise_tex, uv0).r, texture(noise_tex, uv1).r, w);

	// Second layer: finer detail drifting across the flow.
	vec2 side = vec2(-flow.y, flow.x);
	vec2 duv = nuv * detail_scale + side * TIME * detail_speed + flow * TIME * detail_speed * 0.5;
	float n_detail = texture(noise_tex, duv).g;

	float n = n_flow * 0.6 + n_detail * 0.4;

	// Base texture, gently wobbled.
	vec2 wobble = (vec2(n_flow, n_detail) - 0.5) * distortion;
	vec4 base = texture(TEXTURE, UV + wobble);

	float edge = use_edge_mask ? texture(edge_mask, muv).r : 0.0;

	// Depth tint: open water darker, shore shallow.
	float depth = clamp(1.0 - edge, 0.0, 1.0) * (0.75 + 0.25 * n);
	vec3 col = mix(base.rgb, base.rgb * mix(shallow_color.rgb, deep_color.rgb, depth) * 1.6, depth_strength);

	// Ripples: thin flat contour lines that crawl with the flow, broken up by the detail layer.
	float r = n + (texture(noise_tex, duv * 1.7 - flow * TIME * 0.03).b - 0.5) * 0.2;
	float v = fract(r * ripple_density - TIME * ripple_speed);
	float line_d = abs(v - 0.5) * 2.0;
	float line = 1.0 - smoothstep(ripple_width, ripple_width + 0.04, line_d);
	line *= smoothstep(1.0 - ripple_coverage, 1.0 - ripple_coverage + 0.12, n_detail);
	col = mix(col, ripple_color.rgb, line * ripple_strength);

	// Foam: a broken line that laps in and out along the white edge mask.
	if (use_edge_mask && foam_width > 0.0) {
		float lap = 0.5 + 0.5 * sin(TIME * foam_speed + n_detail * 6.2832);
		float foam_edge = 1.0 - foam_width * (0.65 + 0.35 * lap);
		float foam = smoothstep(foam_edge, foam_edge + 0.04, edge + (n_flow - 0.5) * 0.3);
		col = mix(col, foam_color.rgb, foam * foam_color.a);
	}

	COLOR = vec4(col, base.a) * vert_color;
}
