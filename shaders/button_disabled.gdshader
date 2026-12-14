shader_type canvas_item;
// Disabled button: greyed, dimmed and part faded, as in the title menu design.

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(mix(c.rgb, vec3(l), 0.74) * 0.78, c.a * 0.7);
}
