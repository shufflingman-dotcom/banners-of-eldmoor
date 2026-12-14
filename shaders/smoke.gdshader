shader_type canvas_item;
// Chimney smoke: four soft puffs rising and thinning, all on one small rectangle.
// The rectangle covers x -3..9 and y -13..3 around the chimney top; UV.x carries a whole-number phase.

void fragment() {
	float k = floor(UV.x);
	vec2 p = vec2((UV.x - k) * 12.0 - 3.0, UV.y * 16.0 - 13.0);
	float alpha = 0.0;
	for (int i = 0; i < 4; i++) {
		float u = fract(TIME * 0.25 + float(i) * 0.25 + k * 0.137);
		vec2 c = vec2(u * 4.0 + sin(u * 6.0 + k) * 0.8, -u * 9.0);
		float r = 0.7 + u * 2.0;
		float puff = 1.0 - smoothstep(r * 0.35, r, distance(p, c));
		alpha = max(alpha, puff * (1.0 - u) * 0.5 * smoothstep(0.0, 0.08, u));
	}
	COLOR = vec4(0.87, 0.85, 0.80, alpha * COLOR.a);
}
