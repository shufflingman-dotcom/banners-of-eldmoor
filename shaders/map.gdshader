shader_type canvas_item;
// Province map: owner tint with a soft inner glow along realm borders,
// fine dark lines between provinces, animated water, pulsing selection.

uniform sampler2D id_map : filter_nearest;
uniform sampler2D owner_pal : filter_nearest; // 256x1: rgb = owner colour, a = 1 if owned
uniform sampler2D marks : filter_nearest;     // 256x1: r = move target, g = selected
uniform vec2 map_px = vec2(2048.0, 1280.0);
uniform float tint = 0.22;
uniform float time_s = 0.0;
uniform float zoom = 1.0;

int pid_at(vec2 uv) {
	return int(round(texture(id_map, uv).r * 255.0));
}

vec4 pal_of(int id) {
	return texelFetch(owner_pal, ivec2(id, 0), 0);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	int id = pid_at(UV);
	vec2 px = 1.0 / map_px;
	vec2 P = UV * map_px;
	if (id == 0) {
		// Water: slow drifting glints, strongest in deep water.
		float deep = clamp(1.0 - base.b * 1.3, 0.0, 1.0);
		float n1 = vnoise(P * 0.045 + vec2(time_s * 0.35, time_s * 0.12));
		float n2 = vnoise(P * 0.09 - vec2(time_s * 0.22, -time_s * 0.3));
		float glint = smoothstep(0.78, 0.98, n1 * 0.6 + n2 * 0.5);
		vec3 col = base.rgb * (0.96 + 0.08 * n2) + vec3(0.55, 0.7, 0.8) * glint * 0.18 * (0.4 + deep);
		COLOR = vec4(col, 1.0);
	} else {
		vec4 pal = pal_of(id);
		vec4 mk = texelFetch(marks, ivec2(id, 0), 0);
		vec3 col = base.rgb;
		bool owned = pal.a > 0.5;
		if (owned) {
			col = mix(col, col * 0.55 + pal.rgb * 0.6, tint);
		}
		bool edge = false;
		float realm = 0.0;
		vec2 dirs[8] = vec2[8](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0), vec2(0.7, 0.7), vec2(-0.7, 0.7), vec2(0.7, -0.7), vec2(-0.7, -0.7));
		for (int i = 0; i < 8; i++) {
			int n = pid_at(UV + dirs[i] * px * 1.5 * clamp(1.5 / zoom, 0.12, 1.0));
			if (n != id && n != 0) { edge = true; }
		}
		if (owned) {
			// Soft glow inside a realm's outer border.
			float gs = clamp(2.0 / zoom, 0.25, 1.0);
			float radii[3] = float[3](3.0 * gs, 6.0 * gs, 10.0 * gs);
			for (int r = 0; r < 3; r++) {
				for (int i = 0; i < 8; i++) {
					int n = pid_at(UV + dirs[i] * px * radii[r]);
					if (n != id && distance(pal_of(n), pal) > 0.01) {
						realm = max(realm, 1.0 - float(r) / 3.0);
					}
				}
			}
		}
		float close = clamp((zoom - 2.0) / 3.0, 0.0, 1.0);
		if (close > 0.0) {
			float g1 = vnoise(P * 3.1);
			float g2 = vnoise(P * 9.0 + 3.7);
			float g3 = vnoise(P * 0.8);
			col *= 1.0 + close * ((g1 - 0.5) * 0.12 + (g2 - 0.5) * 0.10 + (g3 - 0.5) * 0.08);
		}
		if (edge) { col *= mix(0.7, 0.82, close); }
		if (owned && realm > 0.0) {
			col = mix(col, pal.rgb, 0.45 * realm);
			if (realm > 0.9) { col = mix(col, pal.rgb * 0.85, 0.55); }
		}
		float pulse = 0.5 + 0.5 * sin(time_s * 4.0);
		if (mk.r > 0.5) {
			col = mix(col, vec3(1.0, 0.92, 0.55), 0.18 + 0.17 * pulse);
			if (edge) { col = vec3(1.0, 0.95, 0.6); }
		}
		if (mk.g > 0.5) {
			col = mix(col, vec3(1.0, 0.97, 0.85), 0.12 + 0.08 * pulse);
			if (edge) { col = mix(vec3(1.0, 0.85, 0.25), vec3(1.0), pulse * 0.5); }
		}
		COLOR = vec4(col, 1.0);
	}
}
