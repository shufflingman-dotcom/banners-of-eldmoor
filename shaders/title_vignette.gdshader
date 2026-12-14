shader_type canvas_item;
// Title backdrop: slow cloud shadows crossing the painted world, under the warm-to-dark
// radial shade from the title menu design. A few cheap noise taps, fine on phones.

uniform vec2 drift = vec2(0.0);
uniform float aspect = 1.78;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = vec2(UV.x * aspect, UV.y) + drift;
	vec2 w = p * 1.6 + vec2(TIME * 0.012, TIME * 0.005);
	float c = noise(w) * 0.55 + noise(w * 2.1 + 3.7) * 0.3 + noise(w * 4.3 - 1.9) * 0.15;
	float cloud = smoothstep(0.5, 0.72, c) * 0.34;
	// radial-gradient(ellipse, #322a1670 14%, #151b159c 64%, #121b18dc 100%)
	float r = length((UV - vec2(0.5)) * 2.0) / 1.4142;
	vec4 a = vec4(0.196, 0.165, 0.086, 0.44);
	vec4 b = vec4(0.082, 0.106, 0.082, 0.61);
	vec4 e = vec4(0.071, 0.106, 0.094, 0.86);
	vec4 g = r < 0.64 ? mix(a, b, smoothstep(0.14, 0.64, r)) : mix(b, e, smoothstep(0.64, 1.0, r));
	float al = g.a + cloud * (1.0 - g.a);
	vec3 col = mix(g.rgb, vec3(0.03, 0.05, 0.06), cloud * (1.0 - g.a) / max(al, 0.001));
	COLOR = vec4(col, al);
}
