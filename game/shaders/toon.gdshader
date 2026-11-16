shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform vec3 albedo = vec3(0.35, 0.55, 0.85);

void fragment() {
	ALBEDO = albedo;
}
