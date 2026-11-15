// Cloud shadows: soft patches of shade drifting over the land with the wind.
// cloud_shadow = how dark a patch gets (0 = clear sky), set per level by
// WorldBuilder; cloud_wind = drift in metres per second (x, z).
// Darkens the albedo, not the light: one cheap noise lookup per pixel, no extra pass.
global uniform float cloud_shadow;
global uniform vec2 cloud_wind;

float cloud_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float cloud_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cloud_hash(i), cloud_hash(i + vec2(1.0, 0.0)), f.x),
		mix(cloud_hash(i + vec2(0.0, 1.0)), cloud_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Albedo multiplier at a world position: 1 in sunlight, down to 1 - cloud_shadow under a cloud.
float cloud_shade(vec3 world_pos, float time) {
	if (cloud_shadow <= 0.0) {
		return 1.0;
	}
	vec2 p = (world_pos.xz - cloud_wind * time) * 0.018;
	float n = cloud_noise(p) * 0.65 + cloud_noise(p * 2.3 + 7.1) * 0.35;
	return 1.0 - cloud_shadow * smoothstep(0.48, 0.66, n);
}
