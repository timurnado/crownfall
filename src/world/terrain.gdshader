shader_type spatial;
// Splat terrain. Vertex colour: R = road, G = forest floor, B = river bed.
// Rock is blended in by slope. World-space UVs, macro noise breaks up tiling.

uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pebble_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D road_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 grass_tint : source_color = vec3(0.78, 0.92, 0.62);
uniform float water_y = -1.5;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = wpos.xz;
	float macro = texture(macro_noise, uv * 0.011).r;
	float macro2 = texture(macro_noise, uv * 0.043 + 0.37).r;

	vec3 grass = texture(grass_tex, uv * 0.16).rgb * grass_tint;
	grass = mix(grass, texture(grass_tex, uv * 0.047).rgb * grass_tint, 0.45);
	grass *= mix(0.72, 1.18, macro);
	vec3 forest = texture(forest_tex, uv * 0.14).rgb * mix(0.75, 1.05, macro2);
	vec3 rock = texture(rock_tex, uv * 0.09).rgb * mix(0.8, 1.1, macro2);
	vec3 road = texture(road_tex, uv * 0.22).rgb * vec3(0.92, 0.88, 0.82);
	vec3 dirt = texture(dirt_tex, uv * 0.15).rgb;
	vec3 pebble = texture(pebble_tex, uv * 0.2).rgb * 0.8;

	float slope = 1.0 - wnrm.y;
	float w_forest = COLOR.g * smoothstep(0.25, 0.6, macro2 + COLOR.g * 0.4);
	float w_rock = smoothstep(0.16, 0.34, slope + (macro2 - 0.5) * 0.12);
	float w_bed = COLOR.b;
	// Worn dirt shoulder around the paved centre of the road.
	float w_shoulder = smoothstep(0.05, 0.55, COLOR.r + (macro2 - 0.5) * 0.35);
	float w_paved = smoothstep(0.55, 0.85, COLOR.r + (texture(macro_noise, uv * 0.2).r - 0.5) * 0.3);

	vec3 col = mix(grass, forest, w_forest);
	col = mix(col, rock, w_rock);
	col = mix(col, pebble, w_bed);
	col = mix(col, dirt, w_shoulder * (1.0 - w_bed * 0.6));
	col = mix(col, road, w_paved);
	// Wet darkening near and under the water line.
	col *= mix(1.0, 0.55, smoothstep(water_y + 0.7, water_y - 0.2, wpos.y));

	vec3 n_grass = texture(grass_nrm, uv * 0.16).rgb;
	vec3 n_rock = texture(rock_nrm, uv * 0.09).rgb;
	vec3 n_road = texture(road_nrm, uv * 0.22).rgb;
	vec3 nrm = mix(n_grass, n_rock, max(w_rock, w_bed));
	nrm = mix(nrm, n_road, w_paved);

	ALBEDO = col;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 1.1;
	ROUGHNESS = mix(0.95, 0.78, w_paved);
	SPECULAR = 0.25;
}
