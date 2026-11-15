shader_type spatial;
// Object-space triplanar PBR for blockout structures (stone, wood, slate):
// no UVs or tangents needed, texture sticks to the object. Vertex colour (linear)
// multiplies the tint, so tints of one texture can share a surface (MeshKit._base).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tex_scale = 0.35;
uniform float roughness = 0.9;
uniform float normal_strength = 0.8;
// Frostpeak: snow settles on up-facing surfaces (WorldBuilder sets it per biome).
global uniform float snow_cover;
#include "res://src/world/clouds.gdshaderinc"
uniform float snow_amount = 1.0;  // 0: never snowed on (build plots must stay readable)

varying vec3 opos;
varying vec3 onrm;

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
}

void fragment() {
	vec3 n = normalize(onrm);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec2 ux = opos.zy * tex_scale;
	vec2 uy = opos.xz * tex_scale;
	vec2 uz = opos.xy * tex_scale;
	ALBEDO = (texture(albedo_tex, ux).rgb * w.x + texture(albedo_tex, uy).rgb * w.y + texture(albedo_tex, uz).rgb * w.z) * tint * COLOR.rgb;
	// UDN blend: perturb the geometric normal with each projection's tangent-space detail.
	vec2 tx = (texture(normal_tex, ux).xy * 2.0 - 1.0) * normal_strength;
	vec2 ty = (texture(normal_tex, uy).xy * 2.0 - 1.0) * normal_strength;
	vec2 tz = (texture(normal_tex, uz).xy * 2.0 - 1.0) * normal_strength;
	vec3 pn = normalize(n + vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z);
	vec3 wn = normalize((MODEL_MATRIX * vec4(pn, 0.0)).xyz);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float lum = dot(ALBEDO, vec3(0.33));
	float snow = snow_cover * snow_amount * smoothstep(0.5, 0.8, wn.y + (lum - 0.3) * 0.5);
	ALBEDO = mix(ALBEDO, vec3(0.84, 0.88, 0.94), snow) * cloud_shade((MODEL_MATRIX * vec4(opos, 1.0)).xyz, TIME);
	ROUGHNESS = mix(roughness, 0.75, snow);
	SPECULAR = 0.3;
}
