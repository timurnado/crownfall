shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
// Flowing lava for the Ashen Lands, in place of river water: a dark cooling crust
// broken by glowing cracks, drifting along the river's course (the same flow map
// as water.gdshader, two phases so it never stretches). Hotter mid-stream, crust
// thicker at the banks. Emission only, no screen reads: cheap on phones.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;  // seamless NoiseTexture2D (WorldBuilder._water)
uniform sampler2D flow_map : filter_linear, repeat_disable;  // GroundDetail.flow_map
uniform float map_extent = 100.0;
uniform vec2 flow = vec2(0.02, 0.07);
uniform float speed = 0.05;
uniform vec3 crust : source_color = vec3(0.07, 0.05, 0.045);
uniform vec3 hot : source_color = vec3(1.0, 0.36, 0.06);
uniform vec3 core : source_color = vec3(1.0, 0.6, 0.2);
uniform float glow = 2.6;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float cracks(vec2 uv) {
	// isolines of two noise octaves: thin bright veins between crust plates
	float n = texture(noise_tex, uv).r * 0.65 + texture(noise_tex, uv * 2.7 + 0.31).r * 0.35;
	return smoothstep(0.41, 0.48, abs(fract(n * 4.0) - 0.5));
}

void fragment() {
	vec2 muv = wpos.xz / (2.0 * map_extent) + 0.5;
	float inside = step(0.0, muv.x) * step(muv.x, 1.0) * step(0.0, muv.y) * step(muv.y, 1.0);
	vec4 fm = texture(flow_map, muv);
	// direction averaged over ~6 m: the raw map changes abruptly between river
	// segments, which shows as seams in slowly moving crust
	float o = 6.0 / (2.0 * map_extent);
	vec2 fr = texture(flow_map, muv + vec2(o, o)).rg + texture(flow_map, muv + vec2(-o, o)).rg
		+ texture(flow_map, muv + vec2(o, -o)).rg + texture(flow_map, muv + vec2(-o, -o)).rg;
	vec2 f = mix(flow / speed, (fr * 0.25 - 0.5) * 2.0, inside) * speed;
	float bank = fm.b * inside;  // 1 at the banks

	vec2 uv = wpos.xz * 0.035;
	float t0 = fract(TIME * 0.12);
	float t1 = fract(TIME * 0.12 + 0.5);
	float w = abs(t0 - 0.5) * 2.0;
	// small offsets per phase: a long pull shears the pattern where the flow bends
	float c = mix(cracks(uv - f * t0 * 3.0), cracks(uv - f * t1 * 3.0 + 0.37), w);
	// large molten patches drift slowly on their own (flow-mapped they shear into chevrons at bends)
	float heat_noise = texture(noise_tex, uv * 0.6 + vec2(TIME * 0.004, TIME * 0.0027)).r;
	// open molten patches mid-stream, crust at the banks
	float molten = smoothstep(0.7, 0.92, heat_noise) * (1.0 - bank * 0.9) * 0.75;
	float heat = clamp(max(c * (1.0 - bank * 0.5), molten), 0.0, 1.0);
	float pulse = 0.85 + 0.15 * sin(TIME * 1.7 + heat_noise * 9.0);
	vec3 h = mix(hot, core, smoothstep(0.6, 1.0, heat_noise) * molten);
	ALBEDO = mix(crust, h * 0.5, heat);
	EMISSION = h * heat * glow * pulse + hot * 0.05 * (1.0 - bank);
	ROUGHNESS = mix(0.9, 0.5, heat);
	SPECULAR = 0.2;
}
