shader_type spatial;
render_mode diffuse_toon, specular_disabled;

instance uniform vec4 status_tint : source_color = vec4(0.0);
instance uniform float hit_flash = 0.0;
instance uniform float rally_glow = 0.0;

void fragment() {
	vec3 base_color = mix(COLOR.rgb, status_tint.rgb, status_tint.a * 0.57);
	ALBEDO = mix(base_color, vec3(1.0, 0.78, 0.57), hit_flash * 0.64);
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.1);
	EMISSION = hit_flash * vec3(0.38, 0.09, 0.045)
			+ rally_glow * (0.28 + rim * 0.94) * vec3(1.0, 0.68, 0.22);
	ROUGHNESS = 0.94;
}
