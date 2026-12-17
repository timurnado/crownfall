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
// Per-biome colour (WorldBuilder.BIOMES) and, in the Ashen Lands, the glow of
// lava on the river bed and lower banks.
uniform vec3 forest_tint : source_color = vec3(1.0);
uniform vec3 rock_tint : source_color = vec3(1.0);
uniform vec3 dirt_tint : source_color = vec3(1.0);
uniform vec3 road_tint : source_color = vec3(0.92, 0.88, 0.82);
uniform float lava_glow = 0.0;
// Broad patches (~200 m) leaning toward this colour (WorldBuilder.BIOMES ground_vary):
// dry grass, darker ash, blue-shaded snow. Breaks the ground up at the widest zoom.
uniform vec3 ground_vary : source_color = vec3(1.0);
#include "res://src/world/clouds.gdshaderinc"

varying vec3 wpos;
varying vec3 wnrm;
varying float view_dist;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	view_dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec2 uv = wpos.xz;
	float macro = texture(macro_noise, uv * 0.011).r;
	float macro2 = texture(macro_noise, uv * 0.043 + 0.37).r;

	// The coarse layer is turned 37 degrees, so its repeats never line up with the
	// fine one's; from far away (the widest zoom) the fine 6 m repeat fades into it.
	vec2 ruv = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv;
	float far = smoothstep(45.0, 120.0, view_dist);
	vec3 grass = texture(grass_tex, uv * 0.16).rgb * grass_tint;
	grass = mix(grass, texture(grass_tex, ruv * 0.047).rgb * grass_tint, mix(0.45, 0.72, far));
	grass *= mix(0.72, 1.18, macro);
	float patches = smoothstep(0.38, 0.72, texture(macro_noise, ruv * 0.0048 + 0.29).r);
	vec3 vary = mix(vec3(1.0), ground_vary, patches * 0.85);
	grass *= vary;
	vec3 forest = texture(forest_tex, uv * 0.14).rgb * mix(0.75, 1.05, macro2) * forest_tint * mix(vec3(1.0), vary, 0.6);
	vec3 rock = texture(rock_tex, uv * 0.09).rgb * mix(0.8, 1.1, macro2) * rock_tint;
	vec3 road = texture(road_tex, uv * 0.22).rgb * road_tint;
	vec3 dirt = texture(dirt_tex, uv * 0.15).rgb * dirt_tint;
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
	float low = smoothstep(water_y + 0.7, water_y - 0.2, wpos.y);
	col *= mix(1.0, 0.55, low);
	// Lava: scorched banks glow in cracks just above the flow.
	// (a wide, soft band: a tight one shows the terrain triangles' zigzag contour)
	float near_lava = smoothstep(water_y + 2.6, water_y - 0.6, wpos.y) * lava_glow;
	// veins only on gentle ground: on the steep bank the top-down pattern streaks
	float vein = smoothstep(0.66, 0.82, texture(macro_noise, uv * 0.31 + 0.13).r) * near_lava * near_lava * smoothstep(0.75, 0.92, wnrm.y);
	EMISSION = vec3(1.0, 0.33, 0.06) * (vein * 0.8 + near_lava * near_lava * 0.18);

	vec3 n_grass = texture(grass_nrm, uv * 0.16).rgb;
	vec3 n_rock = texture(rock_nrm, uv * 0.09).rgb;
	vec3 n_road = texture(road_nrm, uv * 0.22).rgb;
	vec3 nrm = mix(n_grass, n_rock, max(w_rock, w_bed));
	nrm = mix(nrm, n_road, w_paved);

	ALBEDO = col * cloud_shade(wpos, TIME);
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 1.1;
	ROUGHNESS = mix(0.95, 0.78, w_paved);
	SPECULAR = 0.25;
}
