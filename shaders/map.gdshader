shader_type canvas_item;
// Tints provinces by owner, draws borders, highlights selection and move targets.

uniform sampler2D id_map : filter_nearest;
uniform sampler2D owner_pal : filter_nearest; // 256x1: rgb = owner colour, a = 1 if owned
uniform sampler2D marks : filter_nearest;     // 256x1: r = move target, g = selected
uniform vec2 map_px = vec2(2048.0, 1280.0);
uniform float tint = 0.38;
uniform float time_s = 0.0;

int pid_at(vec2 uv) {
	return int(round(texture(id_map, uv).r * 255.0));
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	int id = pid_at(UV);
	if (id == 0) {
		COLOR = base;
	} else {
		vec4 pal = texelFetch(owner_pal, ivec2(id, 0), 0);
		vec4 mk = texelFetch(marks, ivec2(id, 0), 0);
		vec3 col = base.rgb;
		if (pal.a > 0.5) {
			col = mix(col, pal.rgb, tint);
		}
		vec2 px = 1.0 / map_px;
		bool edge = false;
		bool owner_edge = false;
		vec2 offs[4] = vec2[4](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
		for (int i = 0; i < 4; i++) {
			vec2 o = offs[i];
			int n = pid_at(UV + o * 1.5);
			if (n != id && n != 0) {
				edge = true;
				vec4 npal = texelFetch(owner_pal, ivec2(n, 0), 0);
				if (distance(npal, pal) > 0.01) { owner_edge = true; }
			}
		}
		if (edge) { col *= 0.62; }
		if (owner_edge && pal.a > 0.5) { col = mix(col, pal.rgb * 0.7, 0.75); }
		float pulse = 0.5 + 0.5 * sin(time_s * 4.0);
		if (mk.r > 0.5) { col = mix(col, vec3(1.0, 0.95, 0.6), 0.25 + 0.15 * pulse); }
		if (mk.g > 0.5) { col = mix(col, vec3(1.0), 0.25); if (edge) { col = vec3(1.0, 0.9, 0.3); } }
		COLOR = vec4(col, 1.0);
	}
}
