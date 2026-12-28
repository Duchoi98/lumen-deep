shader_type canvas_item;

// Unified high-resolution (72 px/tile decoupled from 24-unit logical grid) foreground terrain shader.
// Renders both excavatable foreground basalt (Sim.ROCK) and dynamic organic dirt (Sim.DIRT) in a
// single pass using one shared continuous geological material interface.
// Preserves exact approved basalt/dirt textures, dynamic per-cell richness & moisture appearance,
// external solid-to-air silhouettes, walkable surfaces, bedrock boundaries, and 100% cell-center
// material identity with zero transparent gaps or double outlines.

uniform sampler2D stone_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_poor_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_rich_tex : filter_linear_mipmap, repeat_enable;
// mask_tex (RGBA8):
//   R = material ID (0.0 = air, 0.333 = dirt, 0.667 = basalt rock, 1.0 = bedrock / other solid)
//   G = is_solid (1.0 if solid, 0.0 if air)
//   B = dirt richness (0..1, valid when dirt)
//   A = dirt moisture (0..1, valid when dirt)
uniform sampler2D mask_tex : filter_nearest, repeat_disable;
uniform vec2 map_size = vec2(54.0, 34.0);
uniform float tex_tiles = 10.0; // 720px seamless textures = 10 logical tiles at 72 px/tile

// Conservative foreground geological interface parameters (in logical tile units)
// Typical displacement: ~0.09-0.14 tile; max displacement: ~0.24 tile; transition width: 0.018-0.042 tile
uniform float broad_warp_amp = 0.088;
uniform float medium_warp_amp = 0.046;
uniform float max_warp_len = 0.130;
uniform float facet_amp = 0.110;
uniform float fine_amp = 0.026;
uniform float max_extra_disp = 0.112;
uniform float edge_min_width = 0.018;
uniform float edge_max_width = 0.042;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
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

float crumb_fbm(vec2 p) {
	float v = 0.0;
	v += 0.50 * vnoise(p);
	v += 0.30 * vnoise(p * 2.27 + vec2(17.3, 9.1));
	v += 0.20 * vnoise(p * 4.85 + vec2(6.7, 23.4));
	return v;
}

// Cellular Voronoi returning vec2(f1, f2 - f1) for angular rock facets & restrained inclusions
vec2 voronoi_facets(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			vec2 g = vec2(float(dx), float(dy));
			vec2 o = 0.14 + 0.72 * hash22(n + g);
			vec2 r = g + o - f;
			float d = length(r);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return vec2(f1, f2 - f1);
}

// Sparse, disconnected, irregularly branching dry soil fractures (unchanged from dirt_terrain)
float dry_crack_field(vec2 p) {
	float zone_gate = smoothstep(0.52, 0.78, vnoise(p * 0.95 + vec2(4.1, 13.7)));
	float seg_gate1 = smoothstep(0.46, 0.74, vnoise(p * 2.35 + vec2(19.2, 5.4)));
	float seg_gate2 = smoothstep(0.50, 0.78, vnoise(p * 3.10 + vec2(7.8, 22.1)));

	vec2 w1 = vec2(vnoise(p * 2.4 + vec2(3.2, 8.7)), vnoise(p * 2.4 + vec2(14.1, 2.5))) - 0.5;
	vec2 q1 = vec2(p.x * 0.85 - p.y * 0.52, p.x * 0.52 + p.y * 0.85) * 2.25 + w1 * 0.95;
	float ridge1 = 1.0 - abs(vnoise(q1) * 2.0 - 1.0);
	float thick1 = mix(0.955, 0.915, seg_gate1);
	float c1 = smoothstep(thick1, 0.992, ridge1) * zone_gate * seg_gate1;

	vec2 w2 = vec2(vnoise(p * 3.6 + vec2(11.3, 6.2)), vnoise(p * 3.6 + vec2(2.9, 17.4))) - 0.5;
	vec2 q2 = vec2(p.x * 0.42 + p.y * 0.91, -p.x * 0.91 + p.y * 0.42) * 3.4 + w2 * 0.85;
	float ridge2 = 1.0 - abs(vnoise(q2) * 2.0 - 1.0);
	float thick2 = mix(0.968, 0.935, seg_gate2);
	float c2 = smoothstep(thick2, 0.994, ridge2) * zone_gate * seg_gate2 * 0.72;

	return clamp(max(c1, c2), 0.0, 1.0);
}

vec4 sample_mask(vec2 cell) {
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= map_size.x || cell.y >= map_size.y) {
		return vec4(1.0, 1.0, 0.5, 0.5);
	}
	vec2 uv = (cell + vec2(0.5)) / map_size;
	return texture(mask_tex, uv);
}

bool is_dirt_m(vec4 m) { return m.r > 0.16 && m.r < 0.50; }
bool is_rock_m(vec4 m) { return m.r > 0.50 && m.r < 0.84; }
bool is_bedrock_m(vec4 m) { return m.r > 0.84; }
bool is_rd_m(vec4 m) { return m.r > 0.16 && m.r < 0.84; }

// Smooth C1-continuous occupancy convolution for solid terrain (radius R in tiles)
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

float exact_grid_sdf(vec2 p) {
	vec2 c = floor(p);
	float cur_solid = sample_mask(c).g;
	float min_d = 1.5;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			vec2 nc = c + vec2(float(dx), float(dy));
			float ns = sample_mask(nc).g;
			if ((cur_solid > 0.5 && ns < 0.5) || (cur_solid < 0.5 && ns > 0.5)) {
				vec2 cl = clamp(p, nc, nc + vec2(1.0));
				min_d = min(min_d, length(p - cl));
			}
		}
	}
	return (cur_solid > 0.5) ? min_d : -min_d;
}

// Weighted 4-tap bilinear rock-vs-dirt field ignoring air and bedrock so rock/dirt interfaces
// never bend artificially toward open air or bedrock boundaries.
float sample_rd_linear(vec2 q) {
	vec2 g = q - vec2(0.5);
	vec2 i0 = floor(g);
	vec2 f = fract(g);

	vec4 m00 = sample_mask(i0);
	vec4 m10 = sample_mask(i0 + vec2(1.0, 0.0));
	vec4 m01 = sample_mask(i0 + vec2(0.0, 1.0));
	vec4 m11 = sample_mask(i0 + vec2(1.0, 1.0));

	float w00 = (1.0 - f.x) * (1.0 - f.y) * (is_rd_m(m00) ? 1.0 : 0.0);
	float w10 = f.x * (1.0 - f.y) * (is_rd_m(m10) ? 1.0 : 0.0);
	float w01 = (1.0 - f.x) * f.y * (is_rd_m(m01) ? 1.0 : 0.0);
	float w11 = f.x * f.y * (is_rd_m(m11) ? 1.0 : 0.0);
	float wsum = w00 + w10 + w01 + w11;

	if (wsum > 0.001) {
		float vsum = (is_rock_m(m00) ? w00 : 0.0)
			+ (is_rock_m(m10) ? w10 : 0.0)
			+ (is_rock_m(m01) ? w01 : 0.0)
			+ (is_rock_m(m11) ? w11 : 0.0);
		return vsum / wsum;
	}

	// Fallback: nearest rock/dirt cell in 3x3 around floor(q)
	vec2 c = floor(q);
	float best_d = 4.0;
	float best_rock = 1.0;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			vec2 nc = c + vec2(float(dx), float(dy));
			vec4 nm = sample_mask(nc);
			if (is_rd_m(nm)) {
				float dist = length(q - (nc + vec2(0.5)));
				if (dist < best_d) {
					best_d = dist;
					best_rock = is_rock_m(nm) ? 1.0 : 0.0;
				}
			}
		}
	}
	return best_rock;
}

// Smoothly interpolate (richness, moisture) strictly across valid DIRT cells only.
// When dirt visually extends slightly into an adjacent basalt cell, always falls back to
// the nearest valid dirt neighbor (never reads invalid basalt soil defaults).
vec2 sample_smooth_dirt_props(vec2 p) {
	vec2 q = p - vec2(0.5);
	vec2 c = floor(q);
	vec2 f = fract(q);
	vec2 u = f * f * (3.0 - 2.0 * f);

	vec4 m00 = sample_mask(c);
	vec4 m10 = sample_mask(c + vec2(1.0, 0.0));
	vec4 m01 = sample_mask(c + vec2(0.0, 1.0));
	vec4 m11 = sample_mask(c + vec2(1.0, 1.0));

	float d00 = is_dirt_m(m00) ? 1.0 : 0.0;
	float d10 = is_dirt_m(m10) ? 1.0 : 0.0;
	float d01 = is_dirt_m(m01) ? 1.0 : 0.0;
	float d11 = is_dirt_m(m11) ? 1.0 : 0.0;

	float w00 = (1.0 - u.x) * (1.0 - u.y) * d00;
	float w10 = u.x * (1.0 - u.y) * d10;
	float w01 = (1.0 - u.x) * u.y * d01;
	float w11 = u.x * u.y * d11;
	float wsum = w00 + w10 + w01 + w11;

	if (wsum > 0.001) {
		return (m00.ba * w00 + m10.ba * w10 + m01.ba * w01 + m11.ba * w11) / wsum;
	}

	// Nearest valid dirt cell in 3x3 neighborhood
	vec2 cell = floor(p);
	float best_d = 4.0;
	vec2 best_props = vec2(0.5, 0.5);
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			vec2 nc = cell + vec2(float(dx), float(dy));
			vec4 nm = sample_mask(nc);
			if (is_dirt_m(nm)) {
				float dist = length(p - (nc + vec2(0.5)));
				if (dist < best_d) {
					best_d = dist;
					best_props = nm.ba;
				}
			}
		}
	}
	return best_props;
}

vec3 shade_basalt(vec2 p, float d, float d_exact, float d_smooth, vec2 n_out, float chip_n) {
	vec2 tex_uv = p / tex_tiles;
	vec3 col = texture(stone_tex, tex_uv).rgb;

	float macro_drift = (vnoise(p * 0.11 + vec2(3.1, 7.4)) - 0.5) * 0.065;
	col *= (1.0 + macro_drift);

	if (d < 22.0) {
		float top_lit = clamp(-n_out.y * 0.88 - n_out.x * 0.42, 0.0, 1.0);
		float side_lit = clamp(-n_out.x * 0.75 - n_out.y * 0.25, 0.0, 1.0);
		float overhang = clamp(n_out.y * 0.90 + n_out.x * 0.35, 0.0, 1.0);

		float bevel_band = (1.0 - smoothstep(2.2, 10.5, d)) * smoothstep(0.8, 2.8, d);
		float chip_mod = clamp(0.82 + chip_n * 1.15, 0.40, 1.25);
		float hi = (top_lit * 0.85 + side_lit * 0.28) * bevel_band * chip_mod;
		col += vec3(0.095, 0.108, 0.128) * hi;

		float lip_band = (1.0 - smoothstep(1.8, 4.4, d)) * smoothstep(1.0, 2.2, d);
		float lip_hi = clamp(-n_out.y * 0.95 - n_out.x * 0.25, 0.0, 1.0) * lip_band * chip_mod;
		col += vec3(0.115, 0.130, 0.152) * lip_hi;

		float oh_band = 1.0 - smoothstep(1.5, 19.0, d);
		float oh_str = overhang * oh_band * 0.44;
		col *= vec3(1.0 - oh_str, 1.0 - oh_str, 1.0 - oh_str * 0.92);

		float concave = clamp((d_exact - d_smooth) * 0.12, 0.0, 1.0);
		float inner_ao = concave * (1.0 - smoothstep(2.0, 15.0, d)) * 0.32;
		col *= (1.0 - inner_ao);

		float rim = 1.0 - smoothstep(0.6, 2.5, d);
		float rim_strength = mix(0.66, 0.86, overhang);
		col = mix(col, vec3(0.055, 0.070, 0.102), rim * rim_strength);
	}

	float deep_w = smoothstep(24.0, 48.0, d) * 0.08;
	col *= (1.0 - deep_w);
	return clamp(col, 0.0, 1.0);
}

vec3 shade_dirt(vec2 p, float d, float d_exact, float d_smooth, vec2 n_out, float crumb_n) {
	vec2 props = sample_smooth_dirt_props(p);
	float richness = clamp(props.x, 0.0, 1.0);
	float moisture = clamp(props.y, 0.0, 1.0);

	vec2 tex_uv = p / tex_tiles;
	vec3 c_poor = texture(dirt_poor_tex, tex_uv).rgb;
	vec3 c_rich = texture(dirt_rich_tex, tex_uv).rgb;

	float macro_drift = (vnoise(p * 0.13 + vec2(5.7, 2.9)) - 0.5) * 0.055;

	vec3 poor_col = c_poor * vec3(1.03, 1.01, 0.96);
	vec3 rich_col = c_rich * vec3(1.26, 1.14, 1.04) + vec3(0.034, 0.015, 0.007);
	vec3 mid_col = mix(poor_col * vec3(0.84, 0.74, 0.66), rich_col * vec3(1.16, 1.10, 1.04), 0.54);

	vec3 col;
	if (richness < 0.5) {
		col = mix(poor_col, mid_col, richness * 2.0);
	} else {
		col = mix(mid_col, rich_col, (richness - 0.5) * 2.0);
	}
	col *= (1.0 + macro_drift);

	float rich_hi = smoothstep(0.25, 1.0, richness);
	if (rich_hi > 0.001) {
		float pocket_n = vnoise(p * 1.85 + vec2(6.3, 14.9));
		float pocket = smoothstep(0.68, 0.88, pocket_n) * rich_hi;
		col = mix(col, col * vec3(0.76, 0.66, 0.60), pocket * 0.34);

		float org_dark = smoothstep(0.78, 0.93, vnoise(p * 14.5 + vec2(11.4, 3.8))) * rich_hi;
		float org_fiber = smoothstep(0.84, 0.96, vnoise(p * 17.0 + vec2(27.1, 8.2))) * rich_hi;
		col = mix(col, col * vec3(0.68, 0.56, 0.48), org_dark * 0.28);
		col = mix(col, col + vec3(0.075, 0.056, 0.034), org_fiber * 0.26);
	}

	float dry_w = clamp((0.5 - moisture) * 2.0, 0.0, 1.0);
	float wet_w = clamp((moisture - 0.5) * 2.0, 0.0, 1.0);

	if (dry_w > 0.001) {
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 dusty = mix(col, vec3(lum) * vec3(1.07, 1.00, 0.92), 0.20 * dry_w);
		dusty = dusty * mix(1.0, 1.15, dry_w) + vec3(0.048, 0.039, 0.031) * dry_w;
		float gran1 = (vnoise(p * 16.5 + vec2(2.1, 9.4)) - 0.5) * 0.085 * dry_w;
		float gran2 = (vnoise(p * 31.0 + vec2(8.3, 4.7)) - 0.5) * 0.045 * dry_w;
		dusty += vec3(gran1 + gran2, (gran1 + gran2) * 0.92, (gran1 + gran2) * 0.84);
		float crack = dry_crack_field(p) * (dry_w * dry_w * 0.4 + dry_w * 0.6);
		dusty = mix(dusty, dusty * 0.46, crack * 0.72);
		col = dusty;
	}

	if (wet_w > 0.001) {
		float dark_mul = mix(1.0, 0.73, wet_w);
		vec3 wet_tint = mix(vec3(0.95, 0.96, 1.01), vec3(1.01, 0.95, 0.91), richness);
		vec3 base_wet = col * dark_mul * wet_tint;
		float avg_l = dot(base_wet, vec3(0.299, 0.587, 0.114));
		col = mix(vec3(avg_l), base_wet, 1.0 + 0.14 * wet_w);

		float damp_patch = smoothstep(0.56, 0.84, vnoise(p * 2.8 + vec2(15.2, 6.4)));
		vec2 du = vec2(1.5 / 720.0, 0.0);
		vec2 dv = vec2(0.0, 1.5 / 720.0);
		float h_c = mix(dot(texture(dirt_poor_tex, tex_uv).rgb, vec3(0.333)), dot(texture(dirt_rich_tex, tex_uv).rgb, vec3(0.333)), richness);
		float h_r = mix(dot(texture(dirt_poor_tex, tex_uv + du).rgb, vec3(0.333)), dot(texture(dirt_rich_tex, tex_uv + du).rgb, vec3(0.333)), richness);
		float h_d = mix(dot(texture(dirt_poor_tex, tex_uv + dv).rgb, vec3(0.333)), dot(texture(dirt_rich_tex, tex_uv + dv).rgb, vec3(0.333)), richness);
		vec2 slope = vec2(h_c - h_r, h_c - h_d) * 13.0;
		float sheen = clamp(dot(normalize(vec3(slope.x, slope.y, 1.0)), normalize(vec3(-0.55, -0.72, 0.42))), 0.0, 1.0);
		float spec = pow(sheen, 11.0) * smoothstep(0.20, 0.48, h_c) * damp_patch;
		col += vec3(0.34, 0.37, 0.41) * spec * wet_w * 0.42;
	}

	if (d < 22.0) {
		float top_lit = clamp(-n_out.y * 0.88 - n_out.x * 0.42, 0.0, 1.0);
		float side_lit = clamp(-n_out.x * 0.75 - n_out.y * 0.25, 0.0, 1.0);
		float overhang = clamp(n_out.y * 0.90 + n_out.x * 0.35, 0.0, 1.0);

		float bevel_band = (1.0 - smoothstep(2.0, 10.0, d)) * smoothstep(0.8, 2.8, d);
		float crumb_mod = clamp(0.82 + crumb_n * 1.15, 0.42, 1.25);
		float hi = (top_lit * 0.85 + side_lit * 0.28) * bevel_band * crumb_mod;
		vec3 hi_tint = mix(vec3(0.115, 0.094, 0.074), vec3(0.088, 0.092, 0.098), wet_w * 0.55);
		col += hi_tint * hi;

		float lip_band = (1.0 - smoothstep(1.6, 4.2, d)) * smoothstep(0.9, 2.2, d);
		float lip_hi = clamp(-n_out.y * 0.95 - n_out.x * 0.25, 0.0, 1.0) * lip_band * crumb_mod;
		vec3 lip_tint = mix(vec3(0.115, 0.092, 0.070), vec3(0.135, 0.142, 0.152), wet_w * 0.65);
		col += lip_tint * lip_hi;

		float oh_band = 1.0 - smoothstep(1.5, 19.0, d);
		float oh_str = overhang * oh_band * 0.48;
		col *= (1.0 - oh_str);

		float concave = clamp((d_exact - d_smooth) * 0.12, 0.0, 1.0);
		float inner_ao = concave * (1.0 - smoothstep(2.0, 15.0, d)) * 0.32;
		col *= (1.0 - inner_ao);

		float rim = 1.0 - smoothstep(0.6, 2.4, d);
		float rim_strength = mix(0.60, 0.82, overhang);
		col = mix(col, vec3(0.075, 0.044, 0.032), rim * rim_strength);
	}

	return clamp(col, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * map_size; // Continuous stationary world-space tile coordinates [0..W, 0..H]
	vec2 cell = floor(p);
	vec4 cur = sample_mask(cell);

	// Bedrock and non-rock/non-dirt solid cells are rendered exclusively by BiomeTerrainSprite
	if (is_bedrock_m(cur)) {
		discard;
	}

	// Scan 3x3 neighborhood to check eligibility (for air overhang pixels) and whether a rock-dirt interface is nearby
	bool has_rock = false;
	bool has_dirt = false;
	float nearest_solid_d = 4.0;
	bool nearest_is_rd = false;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			vec2 nc = cell + vec2(float(dx), float(dy));
			vec4 nm = sample_mask(nc);
			if (is_rock_m(nm)) {
				has_rock = true;
			} else if (is_dirt_m(nm)) {
				has_dirt = true;
			}
			if (cur.g < 0.5 && nm.g > 0.5) {
				vec2 cl = clamp(p, nc, nc + vec2(1.0));
				float dist = length(p - cl);
				if (dist < nearest_solid_d) {
					nearest_solid_d = dist;
					nearest_is_rd = is_rd_m(nm);
				}
			}
		}
	}

	// Discard air pixels that have no adjacent rock/dirt solid edge (or whose nearest solid is bedrock)
	if (cur.g < 0.5 && (!nearest_is_rd || nearest_solid_d > 0.25)) {
		discard;
	}
	if (!has_rock && !has_dirt) {
		discard;
	}

	// --- SHARED CONTINUOUS FOREGROUND BASALT-TO-DIRT INTERFACE ---
	float basalt_mask = 1.0;
	if (has_rock && !has_dirt) {
		basalt_mask = 1.0;
	} else if (has_dirt && !has_rock) {
		basalt_mask = 0.0;
	} else {
		// 1. Multi-scale stationary world-space domain distortion
		vec2 w_broad = vec2(
			vnoise(p * 0.33 + vec2(7.3, 19.1)) - 0.5,
			vnoise(p * 0.33 + vec2(31.7, 5.9)) - 0.5
		) * (2.0 * broad_warp_amp);

		vec2 w_med = vec2(
			vnoise(p * 0.82 + vec2(13.1, 41.3)) - 0.5,
			vnoise(p * 0.82 + vec2(53.9, 11.7)) - 0.5
		) * (2.0 * medium_warp_amp);

		vec2 total_warp = w_broad + w_med;
		float wlen = length(total_warp);
		if (wlen > max_warp_len) {
			total_warp *= (max_warp_len / wlen);
		}

		// Weighted rock-vs-dirt continuous field in tile units (+ = basalt, - = dirt)
		float f_base = sample_rd_linear(p + total_warp) - 0.5;

		// 2. Angular fractured basalt projections & softer compacted sediment depressions
		mat2 rot = mat2(vec2(0.848, -0.530), vec2(0.530, 0.848));
		vec2 p_rot = rot * p;
		vec2 vor_main = voronoi_facets(p_rot * 1.18 + vec2(4.2, 9.7));
		vec2 vor_sub = voronoi_facets(p_rot * 2.25 + vec2(17.6, 3.1));
		float facet_disp = ((0.36 - vor_main.y) * 0.76 + (0.34 - vor_sub.y) * 0.24) * facet_amp;

		// 3. Restrained fine rock-edge irregularity
		float fine_n = (vnoise(p * 3.5 + vec2(2.7, 15.3)) - 0.5) * 0.65
			+ (vnoise(p * 7.0 + vec2(21.4, 8.1)) - 0.5) * 0.35;
		float fine_disp = fine_n * (2.0 * fine_amp);

		float extra_disp = clamp(facet_disp + fine_disp, -max_extra_disp, max_extra_disp);
		float field = f_base + extra_disp;

		// 4. Restrained embedded basalt fragments near sediment interfaces
		if (field < -0.012 && field > -0.175) {
			float inc_gate = vnoise(p * 0.48 + vec2(43.1, 17.6));
			if (inc_gate > 0.66) {
				vec2 vor_inc = voronoi_facets(p_rot * 2.15 + vec2(18.3, 6.4));
				float chip = smoothstep(0.22, 0.11, vor_inc.x) * smoothstep(0.66, 0.80, inc_gate);
				float edge_band = smoothstep(-0.175, -0.06, field);
				field += chip * edge_band * 0.19;
			}
		}

		// 5. Strict cell-center material identity safeguard (preserves every logical cell center,
		//    isolated 1x1 deposits, thin sediment layers, narrow basalt formations, and diagonal contacts)
		if (is_rd_m(cur)) {
			vec2 cell_center = cell + vec2(0.5);
			float d_center = length(p - cell_center);
			float center_guard = smoothstep(0.25, 0.08, d_center);
			float guard_val = mix(-1.0, 0.10, center_guard);
			if (is_rock_m(cur)) {
				field = max(field, guard_val);
			} else {
				field = min(field, -guard_val);
			}
		}

		// 6. Crisp geological contact (sharper on angular basalt facets, slightly softer on sediment)
		float sharp_n = vnoise(p * 0.58 + vec2(9.7, 24.3));
		float trans_w = mix(edge_min_width, edge_max_width, sharp_n);
		float hw = trans_w * 0.5;
		basalt_mask = smoothstep(-hw, hw, field);
	}

	// --- PRESERVED EXTERNAL SOLID-TO-AIR SILHOUETTE SDF ---
	float R = mix(0.16, 0.145, basalt_mask);
	float occ = smooth_solid_occ(p, R);
	float d_smooth = (occ - 0.5) * (2.0 * R * 72.0);
	float d_exact = exact_grid_sdf(p) * 72.0;
	float blend_w = smoothstep(7.0, 14.0, abs(d_exact));
	float d_base = mix(d_smooth, d_exact, blend_w);

	float eps = 0.032;
	float gx = smooth_solid_occ(p + vec2(eps, 0.0), R) - smooth_solid_occ(p - vec2(eps, 0.0), R);
	float gy = smooth_solid_occ(p + vec2(0.0, eps), R) - smooth_solid_occ(p - vec2(0.0, eps), R);
	vec2 n_in = vec2(gx, gy);
	float nlen = length(n_in);
	vec2 n_out = (nlen > 0.0005) ? (-n_in / nlen) : vec2(0.0, -1.0);

	float top_face = clamp(-n_out.y, 0.0, 1.0);
	float bot_face = clamp(n_out.y, 0.0, 1.0);

	float chip_n = 0.0;
	float crumb_n = 0.0;
	float d_pert = 0.0;
	if (basalt_mask >= 0.999) {
		chip_n = chip_fbm(p * 3.1) - 0.5;
		float chip_amp = mix(3.4, 1.9, top_face) + bot_face * 1.4;
		d_pert = chip_n * 2.0 * chip_amp;
	} else if (basalt_mask <= 0.001) {
		crumb_n = crumb_fbm(p * 4.4) - 0.5;
		float crumb_amp = mix(3.8, 2.5, top_face) + bot_face * 1.5;
		d_pert = crumb_n * 2.0 * crumb_amp;
	} else {
		chip_n = chip_fbm(p * 3.1) - 0.5;
		crumb_n = crumb_fbm(p * 4.4) - 0.5;
		float chip_amp = mix(3.4, 1.9, top_face) + bot_face * 1.4;
		float crumb_amp = mix(3.8, 2.5, top_face) + bot_face * 1.5;
		d_pert = mix(crumb_n * 2.0 * crumb_amp, chip_n * 2.0 * chip_amp, basalt_mask);
	}
	float d = d_base + d_pert;

	// Back-wall contact shadows are rendered in a single unified pass by RecessedShadowSprite
	if (d < -1.2) {
		discard;
	}

	// --- SHADE ACTIVE MATERIAL(S) ---
	vec3 col;
	if (basalt_mask >= 0.999) {
		col = shade_basalt(p, d, d_exact, d_smooth, n_out, chip_n);
	} else if (basalt_mask <= 0.001) {
		col = shade_dirt(p, d, d_exact, d_smooth, n_out, crumb_n);
	} else {
		vec3 basalt_col = shade_basalt(p, d, d_exact, d_smooth, n_out, chip_n);
		vec3 dirt_col = shade_dirt(p, d, d_exact, d_smooth, n_out, crumb_n);
		col = mix(dirt_col, basalt_col, basalt_mask);
	}

	float alpha = smoothstep(-0.8, 0.9, d);
	COLOR = vec4(col, alpha);
}
