shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;

instance uniform float urgency = 0.0;

void fragment() {
	float radius = length((UV - 0.5) * 2.0);
	float edge = (1.0 - smoothstep(0.9, 1.0, radius)) * smoothstep(0.73, 0.84, radius);
	float interior = (1.0 - smoothstep(0.67, 0.99, radius)) * 0.18;
	ALBEDO = mix(vec3(0.55, 0.065, 0.015), vec3(0.92, 0.24, 0.045), urgency);
	ALPHA = (edge * 0.72 + interior) * (0.35 + 0.65 * urgency);
}
