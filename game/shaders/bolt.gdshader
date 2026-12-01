shader_type spatial;
render_mode unshaded, shadows_disabled, blend_mix, depth_draw_never;

instance uniform vec4 bolt_color : source_color = vec4(0.56, 0.85, 1.0, 1.0);
instance uniform float phase = 0.0;
instance uniform float wake = 0.0;

varying float longitudinal;

void vertex() {
	longitudinal = VERTEX.z;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float head = smoothstep(-0.17, 0.13, longitudinal);
	float wave = 0.78 + 0.22 * sin(phase * 39.0 - longitudinal * 31.0);
	float core = mix(0.18 + 0.64 * pow(facing, 2.0), head * facing * 0.38, wake);
	ALBEDO = mix(bolt_color.rgb, vec3(1.0, 0.98, 0.91), core);
	EMISSION = bolt_color.rgb * (0.52 + core * 0.45);
	ALPHA = mix(1.0, head * wave * (0.48 + facing * 0.46), wake);
}
