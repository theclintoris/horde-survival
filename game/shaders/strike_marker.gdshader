shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;

instance uniform float urgency = 0.0;
instance uniform int footprint = 0;
instance uniform vec4 warning_tint : source_color = vec4(0.98, 0.49, 0.18, 1.0);

void fragment() {
	float radius = length((UV - 0.5) * 2.0);
	float edge = (1.0 - smoothstep(0.9, 1.0, radius)) * smoothstep(0.73, 0.84, radius);
	float interior = (1.0 - smoothstep(0.67, 0.99, radius)) * 0.18;
	vec2 point = (UV - 0.5) * 2.0;
	if (footprint == 1) {
		float border = max(abs(point.x), abs(point.y));
		edge = smoothstep(0.73, 0.88, border) * (1.0 - smoothstep(0.95, 1.0, border));
		float arrows = abs(fract((point.y + abs(point.x) * 0.48) * 2.0 - urgency) - 0.5);
		interior = (0.12 + 0.14 * (1.0 - smoothstep(0.035, 0.10, arrows))) * (1.0 - smoothstep(0.94, 1.0, border));
	} else if (footprint == 2) {
		float inner = smoothstep(0.46, 0.50, radius);
		edge += (1.0 - smoothstep(0.014, 0.08, abs(radius - 0.49))) * 0.67;
		interior *= inner;
	} else if (footprint == 3) {
		float spread = (1.0 + point.y) * 0.48 + 0.055;
		float margin = spread - abs(point.x);
		float mask = smoothstep(0.0, 0.05, margin);
		edge = mask * max(1.0 - smoothstep(0.08, 0.15, margin), 1.0 - smoothstep(0.02, 0.09, abs(point.y - 0.86)));
		interior = mask * 0.22;
	}
	ALBEDO = warning_tint.rgb * mix(0.7, 1.1, urgency);
	ALPHA = (edge * 0.72 + interior) * (0.35 + 0.65 * urgency);
}
