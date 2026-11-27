shader_type spatial;
render_mode unshaded, cull_front;

uniform float thickness = 0.03;

void vertex() {
	VERTEX += NORMAL * thickness;
}

void fragment() {
	ALBEDO = vec3(0.0);
}
