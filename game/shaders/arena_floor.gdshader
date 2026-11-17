shader_type spatial;
render_mode specular_disabled;

varying vec2 floor_position;

void vertex() {
	floor_position = VERTEX.xz;
}

void fragment() {
	vec2 grid = floor_position / 2.0;
	vec2 edge = min(fract(grid), 1.0 - fract(grid));
	vec2 line = 1.0 - smoothstep(vec2(0.0), max(fwidth(grid) * 1.1, vec2(0.006)), edge);
	ALBEDO = mix(vec3(0.15, 0.20, 0.24), vec3(0.205, 0.27, 0.30), max(line.x, line.y));
	ROUGHNESS = 1.0;
}
