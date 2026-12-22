shader_type spatial;
render_mode cull_back;
// Generated enemy models (one MultiMesh per type, see UnitBatch). The meshes are
// static, so the walk is done here: vertices below the hip swing about the hip,
// left and right legs in opposite phase (diagonal pairs for four-legged units),
// arms counter-swing, the body bobs and rolls a little, wings flap.
// Model space: feet at y = 0, height `h`, facing +Z.
// Vertex alpha: 1 body, 0.85 glowing body (lava cracks), 0.5 held item (rigid with the arm,
// never a leg), 0 held and glowing.
// INSTANCE_CUSTOM: r = gait phase (cycles), g = walk amount 0..1 (-1: dead, no breathing),
//                  b = status (0 none, 1 slowed, 2 poisoned, 3 frozen, 4 burning, 5 quenched), a = hit flash 0..1.

uniform float h = 1.8;
uniform float hip = 0.42;        // hip height / h
uniform float arm_x = 0.0;       // |x| / h beyond which a vertex belongs to an arm (0: no arms)
uniform float shoulder = 0.78;   // shoulder height / h
uniform float stride = 0.42;     // leg swing, radians
uniform float quad = 0.0;        // 1: four legs, diagonal pairs
uniform float wings = 0.0;       // 1: flap the wings (flyers)
uniform float sway = 1.0;
uniform float brightness = 1.0;
uniform vec3 accent : source_color = vec3(0.9, 0.85, 0.7);  // the type's rim colour (UnitModels.ACCENT)
uniform float accent_strength = 0.15;
uniform float accent_wash = 0.14;  // how far the body colour leans toward the accent (luminance kept)
const float RIM_POWER = 6.0;  // 3.5 lit most of a generated model (soft normals): whole units glowed in their colour

varying vec4 status;
varying float glow;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

// Rotate p about the X axis through (pivot_y, pivot_z).
vec3 rot_x(vec3 p, float pivot_y, float pivot_z, float a) {
	float dy = p.y - pivot_y;
	float dz = p.z - pivot_z;
	float c = cos(a);
	float s = sin(a);
	return vec3(p.x, pivot_y + dy * c - dz * s, pivot_z + dy * s + dz * c);
}

void vertex() {
	vec4 cd = INSTANCE_CUSTOM;
	float ph = cd.r * TAU;
	float walk = cd.g;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float hip_y = hip * h;
	if (walk > 0.001) {
		float side = clamp(v.x / (0.05 * h), -1.0, 1.0);
		if (quad > 0.5) {
			side *= clamp(v.z / (0.08 * h), -1.0, 1.0);
		}
		// Legs: full swing below the hip, fading out just above it.
		float leg = 1.0 - smoothstep(hip_y * 0.8, hip_y * 1.08, v.y);
		if (quad > 0.5) {
			leg *= 1.0 - smoothstep(0.42 * h, 0.52 * h, abs(v.z));  // the head hangs low but is not a leg
		}
		float held = step(COLOR.a, 0.75);
		float arm = 0.0;
		if (arm_x > 0.0) {
			arm = max(smoothstep(arm_x * h, (arm_x + 0.05) * h, abs(v.x)) * step(0.12 * h, v.y), held);
		}
		leg *= (1.0 - arm) * (1.0 - held);
		float a_leg = -sin(ph) * stride * walk * side;
		vec3 lv = rot_x(v, hip_y, 0.0, a_leg);
		v = mix(v, lv, leg);
		n = mix(n, rot_x(n, 0.0, 0.0, a_leg), leg);
		if (arm > 0.0) {
			float a_arm = sin(ph) * stride * 0.7 * walk * sign(v.x);
			v = mix(v, rot_x(v, shoulder * h, 0.0, a_arm), arm);
		}
		// Body: bob twice per stride, roll toward the planted foot.
		float upper = smoothstep(hip_y * 0.7, hip_y * 1.2, v.y);
		v.y += (0.5 - 0.5 * cos(2.0 * ph)) * 0.022 * h * walk;
		v.x += sin(ph) * 0.035 * sway * walk * (v.y - hip_y) * upper;
	}
	// Standing units breathe: the chest swells and sinks (not while frozen or dead).
	if (walk > -0.5 && walk < 0.999 && abs(cd.b - 3.0) > 0.5) {
		float chest = smoothstep(hip_y, shoulder * h, v.y) * (1.0 - walk);
		float breath = sin(TIME * 2.6 + cd.r * TAU);
		v.y += breath * 0.012 * h * chest;
		v.xz *= 1.0 + breath * 0.02 * chest;
	}
	if (wings > 0.5) {
		// Everything above the shoulders and away from the spine flaps about the
		// spine (Z axis) and a little about the shoulder line (X axis).
		float flap = sin(ph);
		float wing = smoothstep(0.5 * h, 0.66 * h, v.y) * smoothstep(0.04 * h, 0.14 * h, length(vec2(v.x, min(v.z, 0.0))));
		float sx = v.x >= 0.0 ? 1.0 : -1.0;
		float a = flap * 0.6 * wing * sx;
		float px = v.x;
		float py = v.y - 0.6 * h;
		v.x = px * cos(a) - py * sin(a);
		v.y = 0.6 * h + px * sin(a) + py * cos(a);
		v = mix(v, rot_x(v, 0.6 * h, -0.02 * h, flap * 0.35), wing);
	}
	VERTEX = v;
	NORMAL = dot(n, n) > 0.0001 ? normalize(n) : vec3(0.0, 1.0, 0.0);  // never NaN: glow would smear it
	glow = 1.0 - smoothstep(0.1, 0.4, COLOR.a) + step(0.8, COLOR.a) * step(COLOR.a, 0.9);
	COLOR.rgb = srgb_to_linear(COLOR.rgb);
	status = cd;
}

void fragment() {
	vec3 col = COLOR.rgb * brightness;
	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	// Luminance-kept tint, each channel capped at 2x: `accent` arrives linear, so a
	// saturated red or orange divided by its luminance reached 3-4x in one channel
	// and the 14 % wash painted whole units in it (checked on an RTX 4060).
	vec3 acc_lin = min(accent / max(dot(accent, vec3(0.2126, 0.7152, 0.0722)), 0.05), vec3(2.0));
	col = mix(col, acc_lin * luma, accent_wash * (1.0 - glow));
	int s = int(status.b + 0.5);
	if (s == 1) {
		col = mix(col, vec3(0.45, 0.75, 1.0), 0.35);
	} else if (s == 2) {
		col = mix(col, vec3(0.4, 0.9, 0.2), 0.3);
	} else if (s == 3) {
		col = mix(col, vec3(0.8, 0.95, 1.0), 0.65);
	} else if (s == 4) {
		col = mix(col, vec3(1.0, 0.42, 0.1), 0.35);
	} else if (s == 5) {
		col = mix(col, vec3(0.16, 0.2, 0.26), 0.3);  // crust cooled by frost: ash grey, a little blue
	}
	// Lava breathes; quenched lava dims to a dull red.
	float g = glow * (s == 5 ? 0.2 : 0.85 + 0.15 * sin(TIME * 2.3));
	col = mix(col, vec3(1.0, 0.92, 0.85), 0.5 * status.a);
	ALBEDO = col;
	// The flash stays under the glow threshold: brighter, it bloomed into a white
	// blob that hid the unit it was meant to point out.
	EMISSION = vec3(1.0, 0.92, 0.85) * 0.15 * status.a + (s == 3 ? vec3(0.08, 0.12, 0.16) : (s == 4 ? vec3(0.5, 0.16, 0.03) * (0.7 + 0.3 * sin(TIME * 13.0)) : vec3(0.0))) + COLOR.rgb * g * 1.6;
	// Coloured rim: edges facing away from the camera glow in the type's colour,
	// an outline that reads at game zoom on grass, ash and snow alike.
	float fr = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), RIM_POWER);  // abs: some generated models have inward normals, which lit the whole unit
	EMISSION += accent * fr * accent_strength;
	ROUGHNESS = s == 3 ? 0.25 : 0.85;
	// A soft rim keeps small dark figures readable against road and grass from the strategy camera.
	RIM = 0.45;
	RIM_TINT = 0.35;
	SPECULAR = s == 3 ? 0.6 : 0.3;
}
