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
// Close-up ground: seamless painted tiles chosen by each province's terrain (terrain_pal r = index / 8).
uniform sampler2D terrain_pal : filter_nearest;
uniform sampler2D g_grass : repeat_enable, filter_linear_mipmap;
uniform sampler2D g_meadow : repeat_enable, filter_linear_mipmap;
uniform sampler2D g_forest : repeat_enable, filter_linear_mipmap;
uniform sampler2D g_hills : repeat_enable, filter_linear_mipmap;
uniform sampler2D g_rock : repeat_enable, filter_linear_mipmap;
uniform sampler2D g_marsh : repeat_enable, filter_linear_mipmap;
uniform sampler2D g_sand : repeat_enable, filter_linear_mipmap;
uniform float ground_tile = 14.0; // map units covered by one tile
uniform bool has_ground = false;

int pid_at(vec2 uv) {
	return int(round(texture(id_map, uv).r * 255.0));
}

vec4 pal_of(int id) {
	return texelFetch(owner_pal, ivec2(id, 0), 0);
}

// Sea mask with bilinear smoothing, so coasts are smooth curves rather than pixel steps.
float water_at(vec2 uv) {
	vec2 tc = uv * map_px - 0.5;
	ivec2 i0 = ivec2(floor(tc));
	vec2 f = fract(tc);
	float w00 = texelFetch(id_map, i0, 0).r < 0.002 ? 1.0 : 0.0;
	float w10 = texelFetch(id_map, i0 + ivec2(1, 0), 0).r < 0.002 ? 1.0 : 0.0;
	float w01 = texelFetch(id_map, i0 + ivec2(0, 1), 0).r < 0.002 ? 1.0 : 0.0;
	float w11 = texelFetch(id_map, i0 + ivec2(1, 1), 0).r < 0.002 ? 1.0 : 0.0;
	return mix(mix(w00, w10, f.x), mix(w01, w11, f.x), f.y);
}

// Share of the 4 nearest texels (bilinear weights, land only) that belong to province `id`.
// Its 0.5 contour is a smooth curve, so borders drawn from it have no pixel steps.
float same_frac(vec2 uv, int id) {
	vec2 tc = uv * map_px - 0.5;
	ivec2 i0 = ivec2(floor(tc));
	vec2 f = fract(tc);
	float wts[4] = float[4]((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
	ivec2 offs[4] = ivec2[4](ivec2(0, 0), ivec2(1, 0), ivec2(0, 1), ivec2(1, 1));
	float same = 0.0;
	float total = 0.0;
	for (int k = 0; k < 4; k++) {
		int t = int(round(texelFetch(id_map, i0 + offs[k], 0).r * 255.0));
		if (t != 0) {
			total += wts[k];
			if (t == id) { same += wts[k]; }
		}
	}
	return total > 0.0 ? same / total : 1.0;
}

// Same idea for whole realms: share of nearby land owned by the lord with palette entry `pal`.
float owner_frac(vec2 uv, vec4 pal) {
	vec2 tc = uv * map_px - 0.5;
	ivec2 i0 = ivec2(floor(tc));
	vec2 f = fract(tc);
	float wts[4] = float[4]((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
	ivec2 offs[4] = ivec2[4](ivec2(0, 0), ivec2(1, 0), ivec2(0, 1), ivec2(1, 1));
	float same = 0.0;
	float total = 0.0;
	for (int k = 0; k < 4; k++) {
		int t = int(round(texelFetch(id_map, i0 + offs[k], 0).r * 255.0));
		if (t != 0) {
			total += wts[k];
			if (distance(texelFetch(owner_pal, ivec2(t, 0), 0), pal) < 0.01) { same += wts[k]; }
		}
	}
	return total > 0.0 ? same / total : 1.0;
}

// The province holding most of the bilinear weight here: like the nearest texel, but its
// boundaries follow smooth curves instead of pixel steps.
int majority_id(vec2 uv) {
	vec2 tc = uv * map_px - 0.5;
	ivec2 i0 = ivec2(floor(tc));
	vec2 f = fract(tc);
	float wts[4] = float[4]((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
	ivec2 offs[4] = ivec2[4](ivec2(0, 0), ivec2(1, 0), ivec2(0, 1), ivec2(1, 1));
	int ids[4];
	for (int k = 0; k < 4; k++) { ids[k] = int(round(texelFetch(id_map, i0 + offs[k], 0).r * 255.0)); }
	int best = 0;
	float best_w = -1.0;
	for (int k = 0; k < 4; k++) {
		if (ids[k] == 0) { continue; }
		float w = 0.0;
		for (int j = 0; j < 4; j++) { if (ids[j] == ids[k]) { w += wts[j]; } }
		if (w > best_w) { best_w = w; best = ids[k]; }
	}
	return best;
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
	float wm = water_at(UV);
	if (wm < 0.5 && id == 0) {
		// Land side of a smoothed coast: borrow the nearest land province.
		for (int k = 0; k < 4; k++) {
			vec2 o4[4] = vec2[4](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0));
			int n = pid_at(UV + o4[k] * px);
			if (n != 0) { id = n; }
		}
	}
	if (zoom >= 2.5 && wm < 0.5) {
		int mid = majority_id(UV);
		if (mid != 0) { id = mid; }
	}
	if (wm >= 0.5 || id == 0) {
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
		float edge_a = 0.0;
		float realm = 0.0;
		vec2 dirs[8] = vec2[8](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0), vec2(0.7, 0.7), vec2(-0.7, 0.7), vec2(0.7, -0.7), vec2(-0.7, -0.7));
		// Zoomed in, borders come from smooth contours; zoomed out the cheap test looks the same.
		bool smooth_borders = zoom >= 2.5;
		if (smooth_borders) {
			float f = same_frac(UV, id);
			edge_a = 1.0 - smoothstep(0.0, fwidth(f) * 1.5 + 0.02, abs(f - 0.5));
		} else {
			for (int i = 0; i < 8; i++) {
				int n = pid_at(UV + dirs[i] * px * 1.5 * clamp(1.5 / zoom, 0.12, 1.0));
				if (n != id && n != 0) { edge_a = 1.0; }
			}
		}
		if (owned) {
			// Soft glow inside a realm's outer border.
			float gs = clamp(2.0 / zoom, 0.25, 1.0);
			float radii[3] = float[3](3.0 * gs, 6.0 * gs, 10.0 * gs);
			if (smooth_borders) {
				realm = max(realm, clamp((1.0 - owner_frac(UV, pal)) * 2.0, 0.0, 1.0));
				for (int r = 0; r < 3; r++) {
					for (int i = 0; i < 4; i++) {
						float other = 1.0 - owner_frac(UV + dirs[i] * px * radii[r], pal);
						realm = max(realm, clamp(other * 2.0, 0.0, 1.0) * (1.0 - float(r) / 3.0));
					}
				}
			} else {
				for (int r = 0; r < 3; r++) {
					for (int i = 0; i < 8; i++) {
						int n = pid_at(UV + dirs[i] * px * radii[r]);
						if (n != id && n != 0 && distance(pal_of(n), pal) > 0.01) {
							realm = max(realm, 1.0 - float(r) / 3.0);
						}
					}
				}
			}
		}
		float close = clamp((zoom - 2.0) / 3.0, 0.0, 1.0);
		float ground_a = has_ground ? clamp((zoom - 1.1) / 1.4, 0.0, 1.0) : 0.0;
		if (ground_a > 0.0) {
			int tix = int(round(texelFetch(terrain_pal, ivec2(id, 0), 0).r * 8.0));
			vec2 g = P / ground_tile;
			vec3 gc;
			float keep = 0.12; // how much of the baked colour survives
			if (tix == 2) { gc = texture(g_forest, g).rgb; }
			else if (tix == 3) { gc = texture(g_hills, g).rgb; }
			else if (tix == 4) { gc = texture(g_rock, g).rgb; keep = 0.35; }
			else if (tix == 5) { gc = texture(g_marsh, g).rgb; }
			else {
				float m = smoothstep(0.55, 0.75, vnoise(P * 0.05));
				gc = mix(texture(g_grass, g).rgb, texture(g_meadow, g * 1.1).rgb, m);
			}
			// Beaches along the sea.
			float shore = 0.0;
			for (int i = 0; i < 8; i++) {
				shore = max(shore, water_at(UV + dirs[i] * px * 2.0));
				shore = max(shore, water_at(UV + dirs[i] * px * 4.0) * 0.6);
			}
			shore = smoothstep(0.1, 0.6, shore);
			gc = mix(gc, texture(g_sand, g * 1.3).rgb, shore);
			// Keep the baked hill shading and snow: scale by local brightness against its surroundings.
			vec3 around = (texture(TEXTURE, UV + vec2(6.0, 0.0) * px).rgb + texture(TEXTURE, UV - vec2(6.0, 0.0) * px).rgb
				+ texture(TEXTURE, UV + vec2(0.0, 6.0) * px).rgb + texture(TEXTURE, UV - vec2(0.0, 6.0) * px).rgb) * 0.25;
			float relief = clamp(dot(base.rgb, vec3(0.33)) / max(dot(around, vec3(0.33)), 0.05), 0.7, 1.35);
			vec3 painted = mix(gc * relief, base.rgb, keep);
			col = mix(col, painted, ground_a);
			// Warm late-afternoon grade, as in the reference painting.
			col *= mix(vec3(1.0), vec3(1.06, 1.0, 0.88), ground_a);
		} else if (close > 0.0) {
			float g1 = vnoise(P * 3.1);
			float g2 = vnoise(P * 9.0 + 3.7);
			float g3 = vnoise(P * 0.8);
			col *= 1.0 + close * ((g1 - 0.5) * 0.12 + (g2 - 0.5) * 0.10 + (g3 - 0.5) * 0.08);
		}
		col *= mix(1.0, mix(0.7, 0.82, close), edge_a);
		if (owned && realm > 0.0) {
			col = mix(col, pal.rgb, 0.45 * realm);
			col = mix(col, pal.rgb * 0.85, 0.55 * smoothstep(0.8, 0.95, realm));
		}
		float pulse = 0.5 + 0.5 * sin(time_s * 4.0);
		if (mk.r > 0.5) {
			col = mix(col, vec3(1.0, 0.92, 0.55), 0.18 + 0.17 * pulse);
			col = mix(col, vec3(1.0, 0.95, 0.6), edge_a);
		}
		if (mk.g > 0.5) {
			col = mix(col, vec3(1.0, 0.97, 0.85), 0.12 + 0.08 * pulse);
			col = mix(col, mix(vec3(1.0, 0.85, 0.25), vec3(1.0), pulse * 0.5), edge_a);
		}
		COLOR = vec4(col, 1.0);
	}
}
