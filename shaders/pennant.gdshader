shader_type canvas_item;
// A small pennant streaming from a pole, waved entirely on the GPU.
// Drawn as one rectangle 2.2 flags tall; UV.x carries a whole-number phase plus 0..1 along the cloth.

void fragment() {
	float k = floor(UV.x);
	float u = UV.x - k;
	float a = u * 7.0 - TIME * 5.0 + k * 1.7;
	float half_h = 0.5 * (1.0 - u * 0.92) / 2.2;
	float mid = 0.5 + sin(a) * 0.18 * u / 2.2;
	float d = abs(UV.y - mid) - half_h;
	float aa = fwidth(UV.y) * 0.75;
	float alpha = 1.0 - smoothstep(-aa, aa, d);
	alpha *= 1.0 - smoothstep(0.985, 1.0, u);
	float shade = 1.0 + 0.22 * cos(a);
	COLOR = vec4(COLOR.rgb * shade, COLOR.a * alpha);
}
