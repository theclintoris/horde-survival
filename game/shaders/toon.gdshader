shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform vec3 albedo = vec3(0.35, 0.55, 0.85);

instance uniform vec4 status_tint : source_color = vec4(0.0);

void fragment() {
	ALBEDO = mix(albedo, status_tint.rgb, status_tint.a);
}
