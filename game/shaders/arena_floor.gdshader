shader_type spatial;
render_mode specular_disabled;

varying vec2 ground;
uniform int map_id = 0;
uniform float map_time = 0.0;
uniform float cell_size = 60.0;
uniform float world_span = 360.0;
uniform vec2 fen_pool = vec2(52.0, 54.0);
uniform vec2 fen_radii = vec2(7.0, 4.4);
uniform vec2 vent = vec2(54.0, 53.0);
uniform float vent_radius = 3.35;
uniform float vent_period = 9.0;
uniform float vent_warning = 5.75;
uniform float vent_eruption = 7.25;
uniform float vent_end = 8.15;

float hash(vec2 cell) {
	vec3 seed = fract(vec3(cell.xyx) * 0.1031);
	seed += dot(seed, seed.yzx + 33.33);
	return fract((seed.x + seed.y) * seed.z);
}

float noise(vec2 world, float frequency) {
	float cells = round(world_span * frequency);
	vec2 point = world / world_span * cells;
	vec2 cell = floor(point);
	vec2 local = fract(point);
	local = local * local * (3.0 - 2.0 * local);
	return mix(mix(hash(mod(cell, cells)), hash(mod(cell + vec2(1.0, 0.0), cells)), local.x),
		mix(hash(mod(cell + vec2(0.0, 1.0), cells)), hash(mod(cell + 1.0, cells)), local.x), local.y);
}

vec2 periodic_wave(vec2 meters, vec2 frequency) {
	const float tau = 6.28318530718;
	return meters * (tau / world_span) * round(frequency * world_span / tau);
}

void vertex() {
	// World space, not mesh space: the plane follows the player, and a mesh-local
	// coordinate would drag the texture along with it.
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float patch = noise(ground, 0.12) * 0.66 + noise(ground, 0.38) * 0.34;
	float grain = noise(ground, 7.0);
	vec3 grass = mix(vec3(0.055, 0.136, 0.047), vec3(0.154, 0.250, 0.066), patch);
	grass *= mix(0.91, 1.10, grain);
	vec2 wrapped = mod(ground + world_span * 0.5, world_span) - world_span * 0.5;
	float curve = sin(wrapped.x * 0.107) * 4.2 + wrapped.x * 0.36 + 3.0;
	float edge = abs(wrapped.y - curve) + noise(ground, 0.54) * 0.8;
	float path = (1.0 - smoothstep(0.38, 1.40, edge)) * 0.76;
	path *= 1.0 - smoothstep(world_span * 0.5 - 12.0, world_span * 0.5 - 3.0, abs(wrapped.x));
	vec3 earth = mix(vec3(0.26, 0.212, 0.092), vec3(0.41, 0.326, 0.145), patch);
	// No arena edge: the map loops, so a radial "outside the arena" band would draw a
	// hard circle in the middle of an endless field (m07204).
	vec3 floor_color = mix(grass, earth, path);
	vec2 tile = mod(ground, cell_size);
	if (map_id == 1) {
		vec3 fen = mix(vec3(0.055, 0.103, 0.077), vec3(0.183, 0.234, 0.137), patch);
		vec2 waves = periodic_wave(ground, vec2(0.085, 0.16));
		float lane = sin(waves.y + sin(waves.x) * 1.8);
		fen = mix(fen, vec3(0.177, 0.165, 0.111), smoothstep(0.84, 0.99, lane) * 0.44);
		float basin = length((tile - fen_pool) / fen_radii);
		float ripples = 0.5 + 0.5 * sin(dot(periodic_wave(ground, vec2(2.8, 5.4)), vec2(1.0)) + noise(ground, 1.4) * 3.0 + map_time);
		vec3 water = mix(vec3(0.029, 0.124, 0.130), vec3(0.100, 0.236, 0.218), patch * 0.71 + ripples * 0.23);
		float shore = 1.0 - smoothstep(0.92, 1.08, basin);
		floor_color = mix(fen, water, shore);
		floor_color += vec3(0.065, 0.082, 0.063) * (1.0 - smoothstep(0.015, 0.10, abs(basin - 1.0)));
	} else if (map_id == 2) {
		vec3 ash = mix(vec3(0.085, 0.071, 0.087), vec3(0.243, 0.177, 0.155), patch);
		float fracture = abs(sin(dot(periodic_wave(ground, vec2(0.68, 0.25)), vec2(1.0)) + noise(ground, 0.7) * 2.1));
		ash = mix(ash, vec3(0.099, 0.060, 0.067), 1.0 - smoothstep(0.02, 0.24, fracture));
		float rim = length(tile - vent) / vent_radius;
		ash = mix(ash, vec3(0.075, 0.038, 0.045), (1.0 - smoothstep(0.83, 1.20, rim)) * 0.91);
		float beat = mod(map_time, vent_period);
		float warning = step(vent_warning, beat) * (1.0 - step(vent_eruption, beat));
		float burst = step(vent_eruption, beat) * (1.0 - step(vent_end, beat));
		float countdown = (beat - vent_warning) / (vent_eruption - vent_warning);
		float ring = 1.0 - smoothstep(0.02, 0.075, abs(rim - 1.0));
		float fill = 1.0 - smoothstep(countdown - 0.09, countdown + 0.03, rim);
		EMISSION = vec3(0.68, 0.18, 0.04) * (ring * (0.15 + 0.62 * warning)
			+ fill * warning * 0.29 + burst * (1.0 - smoothstep(0.84, 1.03, rim)) * (0.78 + grain * 0.83));
		floor_color = ash;
	}
	ALBEDO = floor_color * (map_id == 0 ? 1.0 : mix(0.91, 1.12, grain));
	ROUGHNESS = 1.0;
}
