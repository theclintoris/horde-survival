shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;

void fragment() {
	float distance_to_center = length((UV - vec2(0.5)) * 2.0);
	ALBEDO = vec3(0.055, 0.084, 0.025);
	ALPHA = (1.0 - smoothstep(0.18, 1.0, distance_to_center)) * 0.42;
}
