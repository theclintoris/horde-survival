shader_type canvas_item;

void fragment() {
	vec4 pixel = COLOR;
	float lightness = dot(pixel.rgb, vec3(0.2126, 0.7152, 0.0722));
	COLOR = vec4(vec3(lightness) * 0.64, pixel.a);
}
