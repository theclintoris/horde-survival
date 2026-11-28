shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
instance uniform vec4 glow_color : source_color = vec4(1.0);
uniform float soft_edge = 0.0;
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float mask = mix(1.0, smoothstep(1.0, 0.15, r), soft_edge);
	ALBEDO = glow_color.rgb;
	EMISSION = glow_color.rgb * 1.6;
	ALPHA = glow_color.a * mask;
}
