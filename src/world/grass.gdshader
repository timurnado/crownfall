shader_type spatial;
render_mode cull_disabled;
// Grass tufts (GroundDetail.tuft_mesh). The root takes the terrain's own grass
// colour at that spot (same texture, tint and macro noise as terrain.gdshader),
// so tufts grow out of the ground instead of sitting on it; tips go lighter and
// drier. Vertex colour R = height along the blade, also the wind weight.

uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 grass_tint : source_color = vec3(0.78, 0.92, 0.62);
uniform float wind = 0.08;
#include "res://src/world/clouds.gdshaderinc"

varying vec3 ground;
varying float along;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	along = COLOR.r;
	float w = along * along;
	float t = TIME * 1.6 + origin.x * 0.21 + origin.z * 0.17;
	VERTEX.x += (sin(t) + 0.4 * sin(t * 2.3)) * wind * w;
	VERTEX.z += cos(t * 0.8) * wind * 0.6 * w;
	// Ground colour under the tuft, sampled once per vertex (the tuft is small).
	vec2 uv = origin.xz;
	float macro = textureLod(macro_noise, uv * 0.011, 0.0).r;
	vec3 g = textureLod(grass_tex, uv * 0.16, 4.0).rgb * grass_tint;
	g = mix(g, textureLod(grass_tex, uv * 0.047, 4.0).rgb * grass_tint, 0.45);
	ground = g * mix(0.72, 1.18, macro) * cloud_shade(origin, TIME);
}

void fragment() {
	vec3 tip = ground * vec3(1.12, 1.12, 0.8);
	ALBEDO = mix(ground * 0.7, tip, along);
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	BACKLIGHT = vec3(0.1, 0.14, 0.04);
}
