shader_type spatial;
render_mode specular_disabled;

varying vec2 ground;

float hash(vec2 cell) {
	vec3 seed = fract(vec3(cell.xyx) * 0.1031);
	seed += dot(seed, seed.yzx + 33.33);
	return fract((seed.x + seed.y) * seed.z);
}

float noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	local = local * local * (3.0 - 2.0 * local);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), local.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + 1.0), local.x), local.y);
}

void vertex() {
	// World space, not mesh space: the plane follows the player, and a mesh-local
	// coordinate would drag the texture along with it.
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float patch = noise(ground * 0.12) * 0.66 + noise(ground * 0.38) * 0.34;
	float grain = noise(ground * 7.0);
	vec3 grass = mix(vec3(0.055, 0.136, 0.047), vec3(0.154, 0.250, 0.066), patch);
	grass *= mix(0.91, 1.10, grain);
	float curve = sin(ground.x * 0.107) * 4.2 + ground.x * 0.36 + 3.0;
	float edge = abs(ground.y - curve) + noise(ground * 0.54) * 0.8;
	float path = (1.0 - smoothstep(0.38, 1.40, edge)) * 0.76;
	vec3 earth = mix(vec3(0.26, 0.212, 0.092), vec3(0.41, 0.326, 0.145), patch);
	float boundary = smoothstep(38.5, 45.5, length(ground));
	vec3 wild_grass = vec3(0.063, 0.122, 0.035) * mix(0.70, 1.18, patch);
	ALBEDO = mix(mix(grass, earth, path), wild_grass, boundary * 0.87);
	ROUGHNESS = 1.0;
}
