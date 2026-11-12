shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;
// Cheap river water for mobile: scrolling procedural ripples, fresnel tint, no screen reads.

uniform vec3 shallow : source_color = vec3(0.16, 0.34, 0.33);
uniform vec3 deep : source_color = vec3(0.05, 0.14, 0.17);
uniform sampler2D ripple : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 flow = vec2(0.02, 0.07);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz * 0.11;
	vec3 n1 = texture(ripple, uv + TIME * flow).rgb;
	vec3 n2 = texture(ripple, uv * 1.7 - TIME * flow * 0.6 + 0.4).rgb;
	NORMAL_MAP = normalize(n1 + n2 - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.55;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(shallow, deep, 0.55) + fres * 0.08;
	ALPHA = mix(0.78, 0.95, fres);
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
