shader_type spatial;
// Birds wheeling over the valley, all in one MultiMesh (one draw call).
// INSTANCE_CUSTOM.r = wing angle (radians); wing vertices are those with |x| > 0.1,
// hinged at x = +-0.03 and rotated about the body's long axis.

uniform vec4 color : source_color = vec4(0.12, 0.11, 0.1, 1.0);

void vertex() {
	if (abs(VERTEX.x) > 0.1) {
		float s = sign(VERTEX.x);
		float a = INSTANCE_CUSTOM.r * s;
		vec2 p = vec2(VERTEX.x - s * 0.03, VERTEX.y);
		VERTEX.xy = vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a)) + vec2(s * 0.03, 0.0);
	}
}

void fragment() {
	ALBEDO = color.rgb;
	ROUGHNESS = 0.9;
}
