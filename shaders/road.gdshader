shader_type canvas_item;
// Painted dirt roads between towns (RoadLayer). Each road is a strip of triangles along its
// centre line; the vertex colour carries which way is sideways (rg), and how clear of the
// mist the road is (a). The strip widens when zoomed out so roads never vanish to a hairline.

uniform sampler2D noise_map : repeat_enable, filter_linear;
uniform sampler2D dirt : repeat_enable, filter_linear_mipmap;
uniform float zoom = 1.0;
uniform float time_s = 0.0;
uniform float width = 2.2; // map units, close up
uniform float snow = 0.0;          // winter, as on the map underneath
uniform vec3 season_tint = vec3(1.0);

varying vec2 world;
varying float clear;

void vertex() {
	vec2 n = COLOR.rg * 2.0 - 1.0;
	float hw = max(width * 0.5, 0.85 / zoom);
	VERTEX += n * hw;
	world = VERTEX;
	clear = COLOR.a;
}

void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float n1 = texture(noise_map, world / 70.0).r;   // edge wander (cells ~2 units)
	float n2 = texture(noise_map, world / 18.0).g;   // fine grain
	// Ragged verges where the grass creeps onto the track.
	float edge = 1.0 - smoothstep(0.5 + 0.32 * (n1 - 0.5), 0.98, across + (n2 - 0.5) * 0.22);
	vec3 d = texture(dirt, world / 11.0).rgb;
	vec3 col = mix(vec3(0.50, 0.40, 0.28), d * vec3(0.85, 0.8, 0.75), 0.5);
	// Two worn wheel ruts and a paler crown, once close enough to see them.
	float close = smoothstep(2.0, 4.0, zoom);
	float rut = 1.0 - smoothstep(0.0, 0.14, abs(across - 0.42));
	col *= 1.0 - 0.2 * rut * close;
	col *= 1.0 + 0.10 * (1.0 - smoothstep(0.0, 0.25, across)) * close;
	col *= 0.9 + 0.2 * n2;
	// Same light as the ground underneath: the drifting cloud shadows and the warm sun.
	float shade = smoothstep(0.46, 0.70, texture(noise_map, world / 1500.0 + vec2(time_s * 0.0042, time_s * 0.0017)).b);
	col *= mix(vec3(1.025, 1.015, 0.99), vec3(0.80, 0.83, 0.90), shade);
	col = mix(col, vec3(0.86, 0.88, 0.93) * (0.85 + 0.15 * n2), snow * (0.35 + 0.3 * n1));
	col *= season_tint;
	vec2 q = SCREEN_UV - 0.5;
	col *= 1.0 - 0.28 * dot(q, q);
	float far = clamp((zoom - 0.4) / 1.2, 0.0, 1.0);
	COLOR = vec4(col, edge * mix(0.6, 0.92, far) * clear);
}
