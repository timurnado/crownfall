shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;
// Cheap river water for mobile: ripples scroll along the river's own course
// (flow map, two phases blended so they never stretch), foam lines the banks.
// No screen reads.

uniform vec3 shallow : source_color = vec3(0.2, 0.36, 0.3);
uniform vec3 deep : source_color = vec3(0.05, 0.15, 0.17);
// the sky colour at the horizon (WorldBuilder: the biome's sky_horizon), mirrored at grazing angles
uniform vec3 sky : source_color = vec3(0.72, 0.8, 0.86);
uniform sampler2D ripple : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D flow_map : filter_linear, repeat_disable;  // GroundDetail.flow_map
uniform float map_extent = 100.0;
uniform vec2 flow = vec2(0.02, 0.07);  // outside the map
uniform float speed = 0.12;
// Frostpeak: the river is frozen over (still, pale, opaque, cracked).
uniform float frozen = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 muv = wpos.xz / (2.0 * map_extent) + 0.5;
	float inside = step(0.0, muv.x) * step(muv.x, 1.0) * step(0.0, muv.y) * step(muv.y, 1.0);
	vec4 fm = texture(flow_map, muv);
	vec2 f = mix(flow / speed, (fm.rg - 0.5) * 2.0, inside) * speed;
	float foam_line = fm.b * inside;

	vec2 uv = wpos.xz * 0.11;
	float clock = TIME * (1.0 - frozen);
	float t0 = fract(clock * 0.25);
	float t1 = fract(clock * 0.25 + 0.5);
	float w = abs(t0 - 0.5) * 2.0;  // weight of phase 1
	vec3 a = texture(ripple, uv - f * t0 * 4.0).rgb + texture(ripple, uv * 1.7 - f * t0 * 2.4 + 0.4).rgb;
	vec3 b = texture(ripple, uv - f * t1 * 4.0 + 0.27).rgb + texture(ripple, uv * 1.7 - f * t1 * 2.4 + 0.67).rgb;
	vec3 n = mix(a, b, w);
	NORMAL_MAP = normalize(n - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.55;

	// Foam: broken up by the ripple pattern, drifting with the current, pulsing gently.
	float breakup = texture(ripple, uv * 2.3 - f * clock * 1.5).r;
	float foam = smoothstep(0.3, 0.95, foam_line * (0.35 + 0.9 * breakup) + 0.1 * sin(TIME * 1.3 + wpos.x * 0.3)) * 0.7;
	// Streaks in fast water.
	float streak = smoothstep(0.62, 0.8, breakup) * smoothstep(0.35, 0.9, length(f) / speed) * 0.25 * inside;
	foam = max(foam, streak);

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	// shallow and see-through at the banks, dark in the channel (flow map A: depth);
	// a slow broad swell of light and dark so the river is not one flat band
	float depth = mix(0.7, fm.a, inside);
	float swell = texture(ripple, uv * 0.13 + f * clock * 0.4).g;
	vec3 col = mix(shallow, deep, smoothstep(0.0, 0.85, depth)) * mix(0.88, 1.12, swell);
	col = mix(col, sky * 0.55, fres * 0.45);
	ALBEDO = mix(col, vec3(0.82, 0.86, 0.84), foam * 0.85);
	ALPHA = mix(mix(mix(0.6, 0.86, smoothstep(0.0, 0.6, depth)), 0.97, fres), 0.96, foam);
	ROUGHNESS = mix(0.08, 0.7, foam);
	METALLIC = 0.0;
	SPECULAR = mix(0.6, 0.2, foam);
	if (frozen > 0.0) {
		// ice: blue-white sheet, snow drifts along the banks, darker clear patches and cracks
		float drift = smoothstep(0.15, 0.7, foam_line * (0.5 + breakup));
		float clear = smoothstep(0.55, 0.75, texture(ripple, uv * 0.35 + 0.21).g);
		float crack = smoothstep(0.03, 0.0, abs(texture(ripple, uv * 0.6).r - 0.5)) * 0.6;
		vec3 ice = mix(vec3(0.62, 0.76, 0.84), vec3(0.32, 0.48, 0.58), clear);
		ice = mix(ice, vec3(0.9, 0.93, 0.97), drift);
		ice = mix(ice, vec3(0.86, 0.92, 0.96), crack);
		ALBEDO = mix(ALBEDO, ice, frozen);
		ALPHA = mix(ALPHA, 1.0, frozen);
		ROUGHNESS = mix(ROUGHNESS, mix(0.12, 0.8, drift), frozen);
		NORMAL_MAP_DEPTH = mix(0.55, 0.15, frozen);
	}
}
