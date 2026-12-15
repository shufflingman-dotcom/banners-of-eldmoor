// Province map: owner tint with a soft inner glow along realm borders, fine dark lines
// between provinces, animated water, pulsing selection, painted close-up ground.
//
// Borders and coasts come from distance fields baked by tools/mapgen/bake_field.py, so this
// costs a handful of texture reads per pixel (it used to be over a hundred when zoomed in)
// and every line is a smooth curve at any zoom.

uniform sampler2D id_map : filter_nearest;
uniform sampler2D near_map : filter_nearest;   // r, g = nearest / second nearest other region
uniform sampler2D field_map : filter_linear;   // r = signed distance to the nearest border, g = distance to the second, b = signed coast distance
uniform sampler2D noise_map : repeat_enable, filter_linear;
uniform sampler2D owner_pal : filter_nearest; // 256x1: rgb = owner colour, a = 1 if owned
uniform sampler2D marks : filter_nearest;     // 256x1: r = move target, g = selected
uniform vec2 map_px = vec2(2048.0, 1280.0);
uniform float tint = 0.22;
uniform float time_s = 0.0;
uniform float zoom = 1.0;
// Part of the map this sprite shows (x, y, w, h in map UV). The close-up pieces of the painting
// (HiResLayer) each show one part; the whole-map sprite keeps the default.
uniform vec4 uv_rect = vec4(0.0, 0.0, 1.0, 1.0);
#ifdef MAP_GROUND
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
uniform float relief_lod = 3.6;
#endif

const float DIST_RANGE = 12.0;
const float SIGNED_RANGE = 8.0;
const float COAST_RANGE = 8.0;
const float FAR = 99.0;

vec4 pal_of(int id) {
	return texelFetch(owner_pal, ivec2(id, 0), 0);
}

#ifdef MAP_GROUND
int terrain_of(int id) {
	return int(round(texelFetch(terrain_pal, ivec2(id, 0), 0).r * 8.0));
}

// Ground tile for a terrain index. Derivatives are passed in because this runs inside branches.
vec4 ground_tile_col(int tix, vec2 g, vec2 gx, vec2 gy, float meadow) {
	// rgb = colour, a = how much of the baked map colour survives
	if (tix == 2) { return vec4(textureGrad(g_forest, g, gx, gy).rgb, 0.12); }
	if (tix == 3) { return vec4(textureGrad(g_hills, g, gx, gy).rgb, 0.12); }
	if (tix == 4) { return vec4(textureGrad(g_rock, g, gx, gy).rgb, 0.35); }
	if (tix == 5) { return vec4(textureGrad(g_marsh, g, gx, gy).rgb, 0.12); }
	vec3 grass = textureGrad(g_grass, g, gx, gy).rgb;
	if (meadow > 0.0) {
		grass = mix(grass, textureGrad(g_meadow, g * 1.1, gx * 1.1, gy * 1.1).rgb, meadow);
	}
	return vec4(grass, 0.12);
}
#endif

void fragment() {
	vec2 MUV = uv_rect.xy + UV * uv_rect.zw;
	vec2 P = MUV * map_px;
	vec4 base = texture(TEXTURE, UV);
	vec3 field = texture(field_map, MUV).rgb;
	vec2 near = texture(near_map, MUV).rg;
	int id = int(round(texture(id_map, MUV).r * 255.0));
	int na = int(round(near.r * 255.0));
	int nb = int(round(near.g * 255.0));
	// The border value is positive on the lower-numbered region's side. Deciding the region from
	// its sign (not from the blocky id map) makes every border follow the smooth baked line.
	float signed_a = (field.r - 0.5) * 2.0 * SIGNED_RANGE;
	if (na != id) {
		int lo = min(id, na);
		int hi = max(id, na);
		id = signed_a >= 0.0 ? lo : hi;
		na = signed_a >= 0.0 ? hi : lo;
	}
	float da = abs(signed_a);
	float db = field.g * DIST_RANGE;
	float cd = (field.b - 0.5) * 2.0 * COAST_RANGE; // > 0 on land
	float mpp = length(vec2(dFdx(P.x), dFdy(P.x)));  // map px per screen px
	float land = smoothstep(-0.75 * mpp, 0.75 * mpp, cd);
	if (id == 0 && land > 0.0) {
		// Land side of the smoothed coast: borrow the nearest land province.
		id = na;
		na = 0;
		nb = id;
		da = max(cd, 0.0);
		db = FAR;
	}
	// Slow cloud shadows drifting over land and sea.
	float cloud = texture(noise_map, P / 1500.0 + vec2(time_s * 0.004, time_s * 0.0016)).b;
	float light = 1.0 - 0.13 * smoothstep(0.46, 0.68, cloud);

	vec3 water = vec3(0.0);
	if (land < 1.0) {
		// Water: slow drifting glints, strongest in deep water, and surf along the shore.
		float deep = clamp(1.0 - base.b * 1.3, 0.0, 1.0);
		float n1 = texture(noise_map, (P * 0.045 + vec2(time_s * 0.35, time_s * 0.12)) / 32.0).r;
		float n2 = texture(noise_map, (P * 0.09 - vec2(time_s * 0.22, -time_s * 0.3)) / 32.0).g;
		float glint = smoothstep(0.72, 0.95, n1 * 0.6 + n2 * 0.5);
		water = base.rgb * (0.96 + 0.08 * n2) + vec3(0.55, 0.7, 0.8) * glint * 0.18 * (0.4 + deep);
		float wd = -cd;
		float swell = sin(wd * 1.7 - time_s * 1.3 + n2 * 5.0);
		float surf = smoothstep(0.55, 1.0, swell) * (1.0 - smoothstep(0.8, 5.5, wd)) * 0.22;
		surf += (1.0 - smoothstep(0.0, 0.9, wd)) * (0.22 + 0.10 * swell);
		water += vec3(0.85, 0.93, 0.95) * surf * clamp(zoom * 0.8, 0.25, 1.0);
	}

	vec3 col = base.rgb;
	if (land > 0.0 && id != 0) {
		vec4 pal = pal_of(id);
		vec4 pal_a = pal_of(na);
		vec4 pal_b = pal_of(nb);
		bool owned = pal.a > 0.5;
		float close = clamp((zoom - 2.0) / 3.0, 0.0, 1.0);
#ifdef MAP_GROUND
		float ground_a = has_ground ? clamp((zoom - 1.1) / 1.4, 0.0, 1.0) : 0.0;
		if (ground_a > 0.0) {
			vec2 g = P / ground_tile;
			vec2 gx = dFdx(g);
			vec2 gy = dFdy(g);
			float patch = texture(noise_map, P * 0.05 / 32.0).r;
			float meadow = smoothstep(0.55, 0.75, patch);
			int tix = terrain_of(id);
			vec4 gc = ground_tile_col(tix, g, gx, gy, meadow);
			// Blend into the neighbouring province's ground instead of a hard step at the border.
			if (na != 0 && da < 2.0) {
				int tn = terrain_of(na);
				if (tn != tix) {
					gc = mix(gc, ground_tile_col(tn, g, gx, gy, meadow), 0.5 * (1.0 - smoothstep(0.0, 2.0, da)));
				}
			}
			// Beaches along the sea, with an uneven edge.
			float shore = 1.0 - smoothstep(1.0, 3.2 + patch * 2.5, cd);
			if (shore > 0.0) {
				gc.rgb = mix(gc.rgb, textureGrad(g_sand, g * 1.3, gx * 1.3, gy * 1.3).rgb, shore);
			}
			// Keep the baked hill shading and snow: scale by local brightness against its surroundings.
			vec3 around = textureLod(TEXTURE, UV, relief_lod).rgb;
			float relief = clamp(dot(base.rgb, vec3(0.33)) / max(dot(around, vec3(0.33)), 0.05), 0.7, 1.35);
			vec3 painted = mix(gc.rgb * relief, base.rgb, gc.a);
			col = mix(col, painted, ground_a);
			// Warm late-afternoon grade, as in the reference painting.
			col *= mix(vec3(1.0), vec3(1.06, 1.0, 0.88), ground_a);
		} else
#endif
		if (close > 0.0) {
			vec3 grain = texture(noise_map, P * 3.1 / 32.0).rgb;
			col *= 1.0 + close * ((grain.r - 0.5) * 0.14 + (grain.g - 0.5) * 0.10);
		}
		if (owned) {
			col = mix(col, col * 0.55 + pal.rgb * 0.6, tint);
			// Soft glow inside a realm's outer border.
			bool fa = na != id && na != 0 && distance(pal_a, pal) > 0.01;
			bool fb = nb != id && nb != 0 && distance(pal_b, pal) > 0.01;
			float rd = min(fa ? da : FAR, fb ? db : FAR);
			float gs = clamp(2.0 / zoom, 0.25, 1.0);
			float glow = 1.0 - smoothstep(0.0, 8.0 * gs, rd);
			float band = 1.0 - smoothstep(3.0 * gs - mpp, 3.0 * gs + mpp, rd);
			col = mix(col, pal.rgb, 0.45 * glow * glow);
			col = mix(col, pal.rgb * 0.85, 0.55 * band);
		}
		// Fine dark line between provinces, a steady couple of pixels wide on screen.
		float ld = min(na != 0 ? da : FAR, nb != 0 ? db : FAR);
		float hw = clamp(1.1 * mpp, 0.1, 1.3);
		float edge = 1.0 - smoothstep(hw - 0.7 * mpp, hw + 0.7 * mpp, ld);
		col *= mix(1.0, mix(0.7, 0.82, close), edge);
		// Move targets and the selected province: a soft fill and a bright pulsing outline.
		vec4 mk = texelFetch(marks, ivec2(id, 0), 0);
		vec4 mkn = texelFetch(marks, ivec2(na, 0), 0);
		float pulse = 0.5 + 0.5 * sin(time_s * 4.0);
		float ow = clamp(1.8 * mpp, 0.16, 2.2);
		float outline = 1.0 - smoothstep(ow - 0.7 * mpp, ow + 0.7 * mpp, da);
		if (mk.r > 0.5) {
			col = mix(col, vec3(1.0, 0.92, 0.55), 0.18 + 0.17 * pulse);
		}
		if (mk.g > 0.5) {
			col = mix(col, vec3(1.0, 0.97, 0.85), 0.12 + 0.08 * pulse);
		}
		if (max(mk.r, mkn.r) > 0.5) {
			col = mix(col, vec3(1.0, 0.95, 0.6), outline);
		}
		if (max(mk.g, mkn.g) > 0.5) {
			col = mix(col, mix(vec3(1.0, 0.85, 0.25), vec3(1.0), pulse * 0.5), outline);
		}
	}
	col = mix(water, col, land) * light;
	// Gentle vignette so the eye settles on the middle of the map.
	vec2 q = SCREEN_UV - 0.5;
	col *= 1.0 - 0.28 * dot(q, q);
	COLOR = vec4(col, 1.0);
}
