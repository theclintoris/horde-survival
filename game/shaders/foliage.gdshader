shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform float wind = 0.18;

void vertex() {
	vec2 root = MODEL_MATRIX[3].xz;
	float sway = sin(TIME * 1.8 + root.x * 0.47 + root.y * 0.62);
	float height = max(0.0, VERTEX.y);
	VERTEX.x += height * wind * (sway * 0.59 + 0.43);
	VERTEX.z += height * wind * sway * 0.39;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * 0.065;
	ROUGHNESS = 1.0;
}
