shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_test_disabled, fog_disabled;
// Camera-facing health bars: one MultiMesh for every enemy (BattleView).
// INSTANCE_CUSTOM: r = health fill, g = shield fill, b = boss (1 = wide bar).

varying float fill;
varying float shield;
varying float boss;

void vertex() {
	fill = INSTANCE_CUSTOM.r;
	shield = INSTANCE_CUSTOM.g;
	boss = INSTANCE_CUSTOM.b;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX.xy *= mix(1.0, 2.2, boss);
}

void fragment() {
	vec2 uv = UV;
	float border = step(uv.x, 0.03) + step(0.97, uv.x) + step(uv.y, 0.14) + step(0.86, uv.y);
	vec3 hp = mix(vec3(0.85, 0.16, 0.12), vec3(0.35, 0.82, 0.25), smoothstep(0.2, 0.7, fill));
	hp = mix(hp, vec3(0.9, 0.2, 0.75), boss * 0.6);
	vec3 col = mix(vec3(0.08), hp, step(uv.x, fill));
	if (shield > 0.0 && uv.y < 0.42) {
		col = mix(col, vec3(0.45, 0.75, 1.0), step(uv.x, shield));
	}
	ALBEDO = mix(col, vec3(0.02), clamp(border, 0.0, 1.0));
	ALPHA = 0.95;
}
