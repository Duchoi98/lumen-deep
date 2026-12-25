shader_type canvas_item;

// High-resolution (72 px/tile decoupled from 24-unit logical grid) stylized basalt stone shader.
// Samples a seamless 720x720 (10x10 tile) world-space rock texture so interior stone stays
// 100% stationary during excavation, while dynamically generating chipped exposed edges,
// crisp dark ink silhouettes, directional highlights, overhang shadows, and back-wall contact shadows.

uniform sampler2D stone_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D mask_tex : filter_nearest, repeat_disable;
uniform vec2 map_size = vec2(54.0, 34.0);
uniform float tex_tiles = 10.0; // 720px seamless texture = 10 logical tiles at 72 px/tile

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float chip_fbm(vec2 p) {
	float v = 0.0;
	v += 0.55 * vnoise(p);
	v += 0.30 * vnoise(p * 2.13 + vec2(13.7, 7.1));
	v += 0.15 * vnoise(p * 4.37 + vec2(5.3, 19.2));
	return v;
}

vec2 sample_mask(vec2 cell) {
	// Outside map bounds is solid bedrock/stone so edges don't draw air outlines
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= map_size.x || cell.y >= map_size.y) {
		return vec2(0.0, 1.0);
	}
	vec2 uv = (cell + vec2(0.5)) / map_size;
	return texture(mask_tex, uv).rg;
}

// Smooth C1-continuous occupancy convolution of radius R (in tiles).
// Automatically rounds outer corners and fillets inner corners with zero discontinuities,
// including isolated 1x1 blocks, narrow 1-tile pillars, and thin 1-tile platforms.
float smooth_solid_occ(vec2 p, float R) {
	vec2 c = floor(p);
	vec2 f = fract(p);

	float wx0 = 1.0;
	float wx1 = 0.0;
	float ox = 0.0;
	if (f.x < R) {
		wx1 = 0.5 * smoothstep(R, 0.0, f.x);
		wx0 = 1.0 - wx1;
		ox = -1.0;
	} else if (f.x > 1.0 - R) {
		wx1 = 0.5 * smoothstep(1.0 - R, 1.0, f.x);
		wx0 = 1.0 - wx1;
		ox = 1.0;
	}

	float wy0 = 1.0;
	float wy1 = 0.0;
	float oy = 0.0;
	if (f.y < R) {
		wy1 = 0.5 * smoothstep(R, 0.0, f.y);
		wy0 = 1.0 - wy1;
		oy = -1.0;
	} else if (f.y > 1.0 - R) {
		wy1 = 0.5 * smoothstep(1.0 - R, 1.0, f.y);
		wy0 = 1.0 - wy1;
		oy = 1.0;
	}

	float s00 = sample_mask(c).g;
	float s10 = sample_mask(c + vec2(ox, 0.0)).g;
	float s01 = sample_mask(c + vec2(0.0, oy)).g;
	float s11 = sample_mask(c + vec2(ox, oy)).g;

	return (s00 * wx0 + s10 * wx1) * wy0 + (s01 * wx0 + s11 * wx1) * wy1;
}

// Exact Euclidean SDF to solid grid in tile units (positive inside solid, negative in air).
float exact_grid_sdf(vec2 p) {
	vec2 c = floor(p);
	float cur_solid = sample_mask(c).g;
	float min_d = 1.5;

	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			vec2 nc = c + vec2(float(dx), float(dy));
			float ns = sample_mask(nc).g;
			if ((cur_solid > 0.5 && ns < 0.5) || (cur_solid < 0.5 && ns > 0.5)) {
				vec2 bmin = nc;
				vec2 bmax = nc + vec2(1.0);
				vec2 cl = clamp(p, bmin, bmax);
				min_d = min(min_d, length(p - cl));
			}
		}
	}
	return (cur_solid > 0.5) ? min_d : -min_d;
}

// Check whether this pixel belongs to ROCK or is an air pixel adjacent to ROCK
float rock_influence(vec2 p) {
	vec2 c = floor(p);
	vec2 cur = sample_mask(c);
	// Strictly inside non-rock solid terrain (DIRT / BEDROCK): never paint over it
	if (cur.g > 0.5 && cur.r < 0.5) {
		return 0.0;
	}
	if (cur.r > 0.5) {
		return 1.0;
	}
	// In air: check nearest solid neighbor within 3x3; only draw rock edge/shadow if ROCK is adjacent
	float best_d = 2.0;
	float best_is_rock = 0.0;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			vec2 nc = c + vec2(float(dx), float(dy));
			vec2 nm = sample_mask(nc);
			if (nm.g > 0.5) {
				vec2 cl = clamp(p, nc, nc + vec2(1.0));
				float d = length(p - cl);
				if (d < best_d) {
					best_d = d;
					best_is_rock = nm.r;
				}
			}
		}
	}
	return best_is_rock;
}

void fragment() {
	vec2 p = UV * map_size; // Continuous tile coordinates [0..54, 0..34]
	float rock_inf = rock_influence(p);
	if (rock_inf < 0.5) {
		discard;
	}

	// Smooth cornered SDF in 72-px/tile units
	float R = 0.145; // ~10.4 px corner rounding radius
	float occ = smooth_solid_occ(p, R);
	float d_smooth = (occ - 0.5) * (2.0 * R * 72.0);
	float d_exact = exact_grid_sdf(p) * 72.0;

	// Use smooth cornered SDF near edges (|d| < 11px), transitioning smoothly to exact SDF deeper inside/outside
	float blend_w = smoothstep(7.0, 14.0, abs(d_exact));
	float d_base = mix(d_smooth, d_exact, blend_w);

	// Smooth outward normal from occupancy gradient (pointing into air)
	float eps = 0.032;
	float gx = smooth_solid_occ(p + vec2(eps, 0.0), R) - smooth_solid_occ(p - vec2(eps, 0.0), R);
	float gy = smooth_solid_occ(p + vec2(0.0, eps), R) - smooth_solid_occ(p - vec2(0.0, eps), R);
	vec2 n_in = vec2(gx, gy);
	float nlen = length(n_in);
	vec2 n_out = (nlen > 0.0005) ? (-n_in / nlen) : vec2(0.0, -1.0);

	// Organic rock-chip edge perturbation (gentler on top walkable ledges, craggier on overhangs)
	float chip_n = chip_fbm(p * 3.1) - 0.5;
	float top_face = clamp(-n_out.y, 0.0, 1.0);
	float bot_face = clamp(n_out.y, 0.0, 1.0);
	float chip_amp = mix(3.4, 1.9, top_face) + bot_face * 1.4;
	float d = d_base + chip_n * 2.0 * chip_amp;

	// --- SOFT CONTACT SHADOW CAST ONTO BACK WALL (air side of rock) ---
	if (d < -1.2) {
		// Directional drop/contact shadow offset slightly down-right
		vec2 p_sh = p - vec2(0.09, 0.13);
		float d_sh = exact_grid_sdf(p_sh) * 72.0;
		float near_ao = 1.0 - smoothstep(0.0, 18.0, -d);
		float drop_ao = smoothstep(-10.0, 4.0, d_sh) * (1.0 - smoothstep(0.0, 22.0, -d));
		float sh_alpha = clamp(near_ao * 0.42 + drop_ao * 0.24, 0.0, 0.58);
		if (sh_alpha < 0.01) {
			discard;
		}
		COLOR = vec4(0.035, 0.045, 0.072, sh_alpha);
	} else {
		// --- STATIONARY WORLD-SPACE HIGH-RES BASALT TEXTURE ---
		vec2 tex_uv = p / tex_tiles;
		vec3 col = texture(stone_tex, tex_uv).rgb;

		// Very subtle non-repeating macro tonal drift across the 54x34 map (breaks any long-range tiling)
		float macro_drift = (vnoise(p * 0.11 + vec2(3.1, 7.4)) - 0.5) * 0.065;
		col *= (1.0 + macro_drift);

		// --- EXPOSED EDGE DIRECTIONAL BEVELS, OVERHANGS & CRISP INK OUTLINE ---
		if (d < 22.0) {
			float top_lit = clamp(-n_out.y * 0.88 - n_out.x * 0.42, 0.0, 1.0);
			float side_lit = clamp(-n_out.x * 0.75 - n_out.y * 0.25, 0.0, 1.0);
			float overhang = clamp(n_out.y * 0.90 + n_out.x * 0.35, 0.0, 1.0);

			// Soft stylized upper/left rock bevel plane (3-11 px inside exposed edge)
			float bevel_band = (1.0 - smoothstep(2.2, 10.5, d)) * smoothstep(0.8, 2.8, d);
			float chip_mod = clamp(0.82 + chip_n * 1.15, 0.40, 1.25);
			float hi = (top_lit * 0.85 + side_lit * 0.28) * bevel_band * chip_mod;
			col += vec3(0.095, 0.108, 0.128) * hi;

			// Crisp selective top-lip catchlight (1.8-4.2 px) matching approved stylized highlight
			float lip_band = (1.0 - smoothstep(1.8, 4.4, d)) * smoothstep(1.0, 2.2, d);
			float lip_hi = clamp(-n_out.y * 0.95 - n_out.x * 0.25, 0.0, 1.0) * lip_band * chip_mod;
			col += vec3(0.115, 0.130, 0.152) * lip_hi;

			// Deep overhang / ceiling underside shadow gradient (up to 19 px)
			float oh_band = 1.0 - smoothstep(1.5, 19.0, d);
			float oh_str = overhang * oh_band * 0.44;
			col *= vec3(1.0 - oh_str, 1.0 - oh_str, 1.0 - oh_str * 0.92);

			// Subtle inner-corner ambient occlusion where walls meet ceilings/floors
			float concave = clamp((d_exact - d_smooth) * 0.12, 0.0, 1.0);
			float inner_ao = concave * (1.0 - smoothstep(2.0, 15.0, d)) * 0.32;
			col *= (1.0 - inner_ao);

			// Crisp dark ink outline matching the Glimmer's clean hand-drawn linework
			float rim = 1.0 - smoothstep(0.6, 2.5, d);
			float rim_strength = mix(0.66, 0.86, overhang);
			col = mix(col, vec3(0.055, 0.070, 0.102), rim * rim_strength);
		}

		// Subtle deep-rock weight darkening far from exposed air
		float deep_w = smoothstep(24.0, 48.0, d) * 0.08;
		col *= (1.0 - deep_w);

		// Clean anti-aliased silhouette edge against back wall
		float alpha = smoothstep(-0.8, 0.9, d);
		COLOR = vec4(clamp(col, 0.0, 1.0), alpha);
	}
}
