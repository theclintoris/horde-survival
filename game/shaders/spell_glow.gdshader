shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

instance uniform vec4 glow_color : source_color = vec4(1.0);
instance uniform vec2 beat_clock = vec2(0.0);
uniform int profile = 0;

varying vec3 local_point;

float band(float radius, float center, float width) {
	return 1.0 - smoothstep(width * 0.24, width, abs(radius - center));
}

void vertex() {
	local_point = VERTEX;
}

void fragment() {
	float age = beat_clock.x;
	float progress = beat_clock.y;
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float angle = atan(p.y, p.x);
	float mask = 1.0;
	float core = 0.16;

	if (profile == 1) {
		// A travelling highlight rides a fine, stationary boundary.
		float sweep = pow(max(0.0, cos(angle * 3.0 - age * 14.0)), 3.0);
		mask = band(r, 0.962, 0.033) * (0.54 + sweep * 0.46);
		mask = max(mask, band(r, 0.89, 0.027) * sweep * 0.7);
		core = band(r, 0.962, 0.018) * (0.35 + sweep * 0.34);
	} else if (profile == 2) {
		float ripple = band(r, mix(0.12, 0.89, progress), 0.13);
		mask = (1.0 - smoothstep(0.13, 1.0, r)) * 0.62 + ripple * 0.3;
		core = ripple * 0.26;
	} else if (profile == 3) {
		float ticks = smoothstep(0.78, 0.99, cos(angle * 12.0));
		float diamonds = smoothstep(0.52, 0.94, cos(angle * 6.0));
		float runes = ticks * (smoothstep(0.71, 0.76, r) - smoothstep(0.89, 0.93, r));
		mask = max(runes, max(band(r, 0.69, 0.023), diamonds * band(r, 0.87, 0.054)));
		core = ticks * (0.30 + 0.24 * sin(angle * 2.0 - age * 10.0));
	} else if (profile == 4) {
		float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
		float rim = pow(1.0 - facing, 2.65);
		float ripple = band(local_point.y, fract(age * 0.9) * 2.0 - 1.0, 0.18);
		mask = 0.09 + rim * 0.70 + ripple * 0.27;
		core = rim * 0.30 + ripple * 0.18;
	} else if (profile == 5) {
		float z = clamp(local_point.z, 0.0, 1.0);
		float surge = pow(max(0.0, sin(z * 29.0 - age * 64.0)), 2.0);
		mask = (1.0 - smoothstep(0.87, 1.0, z)) * (0.68 + surge * 0.32);
		core = 0.28 + surge * 0.42;
	} else {
		float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
		core = pow(facing, 2.0) * 0.30 + (1.0 - progress) * 0.21;
	}
	vec3 tint = glow_color.rgb;
	ALBEDO = mix(tint, vec3(1.0, 0.97, 0.90), clamp(core, 0.0, 0.72));
	EMISSION = tint * (0.34 + core * 0.82);
	ALPHA = glow_color.a * clamp(mask, 0.0, 1.0);
}
