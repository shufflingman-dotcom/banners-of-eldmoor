shader_type canvas_item;
// Stone bridges where roads cross the painted rivers (RoadLayer). Each bridge is a soft
// shadow on the water and a deck: UV.x runs along the bridge, UV.y across it. Vertex colour:
// r = length / 32 map units, b = 1 for the deck (0 for its shadow), a = how clear of the mist.

uniform sampler2D noise_map : repeat_enable, filter_linear;
uniform sampler2D stone : repeat_enable, filter_linear_mipmap;
uniform float zoom = 1.0;
uniform float time_s = 0.0;

varying vec2 world;

void vertex() {
	world = VERTEX;
}

void fragment() {
	float len = COLOR.r * 32.0;
	float clear = COLOR.a;
	float across = abs(UV.y * 2.0 - 1.0);
	float along = abs(UV.x * 2.0 - 1.0);
	// Ends taper into the road.
	float ends = 1.0 - smoothstep(0.80, 1.0, along);
	if (COLOR.b < 0.5) {
		float s = (1.0 - smoothstep(0.55, 1.0, across)) * ends;
		COLOR = vec4(0.02, 0.05, 0.07, 0.45 * s * clear);
	} else {
		vec3 st = texture(stone, world / 7.0).rgb;
		vec3 base = mix(vec3(0.72, 0.66, 0.56), st, 0.45);
		// Cobbled deck with faint joints across it.
		float joint = smoothstep(0.82, 1.0, abs(sin(UV.x * len * 1.7)));
		vec3 deck = base * (0.86 - 0.10 * joint * smoothstep(2.5, 5.0, zoom));
		// Low parapet walls: a sunlit top and a dark outer face (light from the upper left).
		float wall = smoothstep(0.58, 0.66, across);
		float lit = UV.y < 0.5 ? 1.12 : 0.92;
		vec3 col = mix(deck, base * lit, wall);
		col *= 1.0 - 0.45 * smoothstep(0.90, 1.0, across);
		col *= 0.92 + 0.16 * texture(noise_map, world / 20.0).g;
		float shade = smoothstep(0.46, 0.70, texture(noise_map, world / 1500.0 + vec2(time_s * 0.0042, time_s * 0.0017)).b);
		col *= mix(vec3(1.025, 1.015, 0.99), vec3(0.80, 0.83, 0.90), shade);
		vec2 q = SCREEN_UV - 0.5;
		col *= 1.0 - 0.28 * dot(q, q);
		float a = (1.0 - smoothstep(0.96, 1.0, across)) * ends;
		COLOR = vec4(col, a * clear);
	}
}
