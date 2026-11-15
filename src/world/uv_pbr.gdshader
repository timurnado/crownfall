shader_type spatial;
render_mode cull_disabled;
// UV-mapped PBR for roofs (MeshKit.pbr_uv): what a StandardMaterial3D with
// vertex colour (sRGB) as tint did, plus snow settling on up-facing slopes in
// Frostpeak (the snow_cover global, set per biome by WorldBuilder).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float roughness = 0.9;
uniform vec2 uv_scale = vec2(1.0);
global uniform float snow_cover;

void vertex() {
	UV *= uv_scale;
}

void fragment() {
	vec3 vc = COLOR.rgb;
	vec3 vc_lin = mix(vc / 12.92, pow((vc + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), vc));
	vec3 col = texture(albedo_tex, UV).rgb * albedo_color.rgb * vc_lin;
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float lum = dot(col, vec3(0.33));
	float snow = snow_cover * smoothstep(0.3, 0.6, up + (lum - 0.25) * 0.4) * 0.82;
	ALBEDO = mix(col, vec3(0.8, 0.84, 0.9), snow);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = mix(1.0, 0.6, snow);
	ROUGHNESS = mix(roughness, 0.8, snow);
}
