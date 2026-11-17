shader_type spatial;
render_mode unshaded;

instance uniform vec4 bolt_color : source_color = vec4(0.56, 0.85, 1.0, 1.0);

void fragment() {
	ALBEDO = bolt_color.rgb;
	EMISSION = bolt_color.rgb;
}
