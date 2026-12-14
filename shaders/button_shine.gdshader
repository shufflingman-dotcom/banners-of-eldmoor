shader_type canvas_item;
render_mode blend_add;
// A slanted gleam that crosses a button, plus a warm glow when it is highlighted.
// Masked by the button texture so nothing spills past its carved edge.

uniform sampler2D mask : filter_linear;
uniform float progress = -1.0;   // -0.3 .. 1.3 across the button
uniform float glow = 0.0;        // 0 .. 1 highlight
uniform vec3 tint : source_color = vec3(1.0, 0.86, 0.6);

void fragment() {
	float inside = smoothstep(0.5, 0.95, texture(mask, UV).a);
	vec2 e = min(UV, 1.0 - UV);
	float band = exp(-pow((UV.x - progress + (UV.y - 0.5) * 0.14) * 10.0, 2.0));
	float rim = 1.0 - smoothstep(0.0, 0.5, e.y);
	float v = band * 0.34 + glow * (0.05 + rim * 0.2);
	COLOR = vec4(tint * v * inside, 1.0);
}
