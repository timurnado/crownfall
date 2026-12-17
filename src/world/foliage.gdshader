shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
// Tree crowns built from alpha-tested leaf cards. Normals point out of the
// crown (set on the mesh) so a canopy shades as one soft volume. Vertex colour
// R carries baked occlusion (dark inside / underneath); GBA the card's own facing,
// used to fade cards seen edge-on (they would otherwise read as sticks).

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float wind = 0.1;
global uniform float snow_cover;  // Frostpeak: snow on the tops of crowns
#include "res://src/world/clouds.gdshaderinc"
uniform float alpha_cut = 0.25;  // below the atlas mean coverage, so far mips stay solid instead of vanishing

varying float tree_rand;
varying float grove;
varying vec3 card_view_n;
// Leaf colour per tree and per grove: neighbours share a lean (fresh, yellow-green,
// olive, blue-green) and each tree shifts a little within it, so a forest is not
// one green. Kept multiplicative around 1, so biome tints stay as tuned.
const vec3 LEANS[4] = vec3[4](vec3(1.0), vec3(1.1, 1.06, 0.72), vec3(0.86, 0.9, 0.74), vec3(0.86, 1.0, 1.08));

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	tree_rand = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
	// smooth over ~40 m: a cheap value noise of the trunk position
	vec2 g = origin.xz * 0.025;
	vec2 gi = floor(g);
	vec2 gf = smoothstep(0.0, 1.0, fract(g));
	float h00 = fract(sin(dot(gi, vec2(127.1, 311.7))) * 43758.5453);
	float h10 = fract(sin(dot(gi + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float h01 = fract(sin(dot(gi + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float h11 = fract(sin(dot(gi + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	grove = mix(mix(h00, h10, gf.x), mix(h01, h11, gf.x), gf.y);
	float sway = sin(TIME * 1.2 + origin.x * 0.4 + origin.z * 0.3 + VERTEX.y) * wind * clamp(VERTEX.y * 0.15, 0.0, 1.0);
	VERTEX.x += sway;
	VERTEX.z += sway * 0.6;
	card_view_n = (MODELVIEW_MATRIX * vec4(COLOR.gba * 2.0 - 1.0, 0.0)).xyz;
}

void fragment() {
	vec4 leaf = texture(leaf_tex, UV);
	vec3 col = leaf.rgb * tint;
	col *= mix(0.8, 1.15, tree_rand);
	// the grove's lean, blended between its two nearest, plus this tree's own nudge
	float lean = clamp(grove * 3.0 + (tree_rand - 0.5) * 0.9, 0.0, 2.999);
	int li = int(floor(lean));
	col *= mix(LEANS[li], LEANS[li + 1], smoothstep(0.25, 0.75, lean - float(li)));
	col = mix(col, col * vec3(1.18, 1.02, 0.7), smoothstep(0.86, 1.0, tree_rand) * 0.5);
	col *= mix(0.35, 1.0, COLOR.r);
	// outer, lit parts of the crown (baked occlusion high) carry the snow, the inside stays green
	float snow = snow_cover * smoothstep(0.45, 0.85, COLOR.r + (leaf.g - 0.35) * 0.5 + (tree_rand - 0.5) * 0.25) * 0.9;
	col = mix(col, vec3(0.86, 0.9, 0.96) * mix(0.55, 1.0, COLOR.r), snow);
	ALBEDO = col * cloud_shade((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, TIME);
	float facing = abs(dot(normalize(card_view_n), VIEW));
	ALPHA = leaf.a * smoothstep(0.1, 0.38, facing);
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 0.8;
	SPECULAR = 0.12;
	BACKLIGHT = vec3(0.12, 0.16, 0.05);
}
