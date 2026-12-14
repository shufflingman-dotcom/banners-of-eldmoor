shader_type canvas_item;
// Ripples a still painted banner: the cloth right of the pole waves, the pole stays put.
uniform float pole_u = 0.27;
uniform float phase = 0.0;

// COLOR arrives in fragment() already multiplied by the texture, so the plain tint is passed along.
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	float amt = clamp((UV.x - pole_u) / (1.0 - pole_u), 0.0, 1.0);
	float a = UV.x * 6.5 - TIME * 4.2 + phase;
	vec2 uv = UV + vec2((1.0 - cos(a * 0.5)) * 0.015, -sin(a) * 0.032) * amt;
	vec4 c = texture(TEXTURE, uv);
	c.rgb *= 1.0 + 0.13 * cos(a) * amt;
	c.a *= step(0.0, uv.y) * step(uv.y, 1.0) * step(uv.x, 1.0);
	COLOR = c * tint;
}
