shader_type canvas_item;

// High-resolution (72 px/tile decoupled from 24-unit logical grid) dynamic organic dirt shader.
// Uses two seamless world-anchored 720x720 (10x10 tile) hand-painted textures driven independently
// and continuously by per-cell Richness (0..1) and Moisture (0..1), smoothly blended across
// neighboring dirt cells with crumbly exposed silhouettes and zero tile seams.

uniform sampler2D dirt_poor_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_rich_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D mask_tex : filter_nearest, repeat_disable; // R=is_dirt, G=is_solid, B=richness, A=moisture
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

// Higher-frequency crumbly organic soil edge noise
float crumb_fbm(vec2 p) {
	float v = 0.0;
	v += 0.50 * vnoise(p);
	v += 0.30 * vnoise(p * 2.27 + vec2(17.3, 9.1));
	v += 0.20 * vnoise(p * 4.85 + vec2(6.7, 23.4));
	return v;
}

// Sparse, disconnected, irregularly branching dry soil fractures (no closed contour loops).
// Varies thickness and length and tapers naturally into dusty granules; fades out as moisture rises.
float dry_crack_field(vec2 p) {
	// Sparsity & segment-breakup gates remove ~65-70% of potential crack length so loops never close
	float zone_gate = smoothstep(0.52, 0.78, vnoise(p * 0.95 + vec2(4.1, 13.7)));
	float seg_gate1 = smoothstep(0.46, 0.74, vnoise(p * 2.35 + vec2(19.2, 5.4)));
	float seg_gate2 = smoothstep(0.50, 0.78, vnoise(p * 3.10 + vec2(7.8, 22.1)));

	// Primary irregular fracture arm (warped, variable thickness along length)
	vec2 w1 = vec2(vnoise(p * 2.4 + vec2(3.2, 8.7)), vnoise(p * 2.4 + vec2(14.1, 2.5))) - 0.5;
	vec2 q1 = vec2(p.x * 0.85 - p.y * 0.52, p.x * 0.52 + p.y * 0.85) * 2.25 + w1 * 0.95;
	float ridge1 = 1.0 - abs(vnoise(q1) * 2.0 - 1.0);
	float thick1 = mix(0.955, 0.915, seg_gate1); // thicker near center of segment, tapers to hairline
	float c1 = smoothstep(thick1, 0.992, ridge1) * zone_gate * seg_gate1;

	// Secondary shorter branching fracture at an oblique angle
	vec2 w2 = vec2(vnoise(p * 3.6 + vec2(11.3, 6.2)), vnoise(p * 3.6 + vec2(2.9, 17.4))) - 0.5;
	vec2 q2 = vec2(p.x * 0.42 + p.y * 0.91, -p.x * 0.91 + p.y * 0.42) * 3.4 + w2 * 0.85;
	float ridge2 = 1.0 - abs(vnoise(q2) * 2.0 - 1.0);
	float thick2 = mix(0.968, 0.935, seg_gate2);
	float c2 = smoothstep(thick2, 0.994, ridge2) * zone_gate * seg_gate2 * 0.72;

	return clamp(max(c1, c2), 0.0, 1.0);
}

vec4 sample_mask(vec2 cell) {
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= map_size.x || cell.y >= map_size.y) {
		return vec4(0.0, 1.0, 0.5, 0.5);
	}
	vec2 uv = (cell + vec2(0.5)) / map_size;
	return texture(mask_tex, uv);
}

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

// Smooth dirt-only occupancy for organic soil-to-stone seam separation
float smooth_dirt_occ(vec2 p, float R) {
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

	float s00 = sample_mask(c).r;
	float s10 = sample_mask(c + vec2(ox, 0.0)).r;
	float s01 = sample_mask(c + vec2(0.0, oy)).r;
	float s11 = sample_mask(c + vec2(ox, oy)).r;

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

// Smoothly interpolate (richness, moisture) across neighboring DIRT cells only
vec2 sample_smooth_dirt_props(vec2 p) {
	vec2 q = p - vec2(0.5);
	vec2 c = floor(q);
	vec2 f = fract(q);
	vec2 u = f * f * (3.0 - 2.0 * f);

	vec4 m00 = sample_mask(c);
	vec4 m10 = sample_mask(c + vec2(1.0, 0.0));
	vec4 m01 = sample_mask(c + vec2(0.0, 1.0));
	vec4 m11 = sample_mask(c + vec2(1.0, 1.0));

	float w00 = (1.0 - u.x) * (1.0 - u.y) * m00.r;
	float w10 = u.x * (1.0 - u.y) * m10.r;
	float w01 = (1.0 - u.x) * u.y * m01.r;
	float w11 = u.x * u.y * m11.r;
	float wsum = w00 + w10 + w01 + w11;

	if (wsum > 0.001) {
		return (m00.ba * w00 + m10.ba * w10 + m01.ba * w01 + m11.ba * w11) / wsum;
	}
	return sample_mask(floor(p)).ba;
}

float dirt_influence(vec2 p) {
	vec2 c = floor(p);
	vec4 cur = sample_mask(c);
	if (cur.g > 0.5 && cur.r < 0.5) {
		return 0.0;
	}
	if (cur.r > 0.5) {
		return 1.0;
	}
	float best_d = 2.0;
	float best_is_dirt = 0.0;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			vec2 nc = c + vec2(float(dx), float(dy));
			vec4 nm = sample_mask(nc);
			if (nm.g > 0.5) {
				vec2 cl = clamp(p, nc, nc + vec2(1.0));
				float d = length(p - cl);
				if (d < best_d) {
					best_d = d;
					best_is_dirt = nm.r;
				}
			}
		}
	}
	return best_is_dirt;
}

void fragment() {
	vec2 p = UV * map_size;
	float d_inf = dirt_influence(p);
	if (d_inf < 0.5) {
		discard;
	}

	// Smooth cornered SDF in 72-px/tile units
	float R = 0.16;
	float occ = smooth_solid_occ(p, R);
	float d_smooth = (occ - 0.5) * (2.0 * R * 72.0);
	float d_exact = exact_grid_sdf(p) * 72.0;
	float blend_w = smoothstep(7.0, 14.0, abs(d_exact));
	float d_base = mix(d_smooth, d_exact, blend_w);

	// Smooth outward normal pointing into air
	float eps = 0.032;
	float gx = smooth_solid_occ(p + vec2(eps, 0.0), R) - smooth_solid_occ(p - vec2(eps, 0.0), R);
	float gy = smooth_solid_occ(p + vec2(0.0, eps), R) - smooth_solid_occ(p - vec2(0.0, eps), R);
	vec2 n_in = vec2(gx, gy);
	float nlen = length(n_in);
	vec2 n_out = (nlen > 0.0005) ? (-n_in / nlen) : vec2(0.0, -1.0);

	// Slightly irregular, crumbly exposed soil silhouette
	float crumb_n = crumb_fbm(p * 4.4) - 0.5;
	float top_face = clamp(-n_out.y, 0.0, 1.0);
	float bot_face = clamp(n_out.y, 0.0, 1.0);
	float crumb_amp = mix(3.8, 2.5, top_face) + bot_face * 1.5;
	float d = d_base + crumb_n * 2.0 * crumb_amp;

	// --- SOFT CONTACT SHADOW CAST ONTO BACK WALL ---
	if (d < -1.2) {
		vec2 p_sh = p - vec2(0.09, 0.13);
		float d_sh = exact_grid_sdf(p_sh) * 72.0;
		float near_ao = 1.0 - smoothstep(0.0, 17.0, -d);
		float drop_ao = smoothstep(-10.0, 4.0, d_sh) * (1.0 - smoothstep(0.0, 21.0, -d));
		float sh_alpha = clamp(near_ao * 0.40 + drop_ao * 0.22, 0.0, 0.55);
		if (sh_alpha < 0.01) {
			discard;
		}
		COLOR = vec4(0.045, 0.032, 0.028, sh_alpha);
	} else {
		// Smoothly blended per-cell Richness (0..1) and Moisture (0..1)
		vec2 props = sample_smooth_dirt_props(p);
		float richness = clamp(props.x, 0.0, 1.0);
		float moisture = clamp(props.y, 0.0, 1.0);

		// Stationary world-space seamless textures
		vec2 tex_uv = p / tex_tiles;
		vec3 c_poor = texture(dirt_poor_tex, tex_uv).rgb;
		vec3 c_rich = texture(dirt_rich_tex, tex_uv).rgb;

		// Subtle world-space non-repeating tonal drift
		float macro_drift = (vnoise(p * 0.13 + vec2(5.7, 2.9)) - 0.5) * 0.055;

		// 1. RICHNESS TRANSFORMATION (benchmarked to E & H)
		// 0%   -> Fine compacted pale mineral brown, sparse organic matter
		// 50%  -> Natural medium earthy brown, scattered organic particles (benchmark E)
		// 100% -> Deep earthy humus brown, fine organic fragments, humus pockets & thin roots (benchmark H)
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

		// Rich soil organic detail: occasional subtle humus pockets + fine decomposed fibrous fragments
		float rich_hi = smoothstep(0.25, 1.0, richness);
		if (rich_hi > 0.001) {
			// Occasional subtle dark humus pockets
			float pocket_n = vnoise(p * 1.85 + vec2(6.3, 14.9));
			float pocket = smoothstep(0.68, 0.88, pocket_n) * rich_hi;
			col = mix(col, col * vec3(0.76, 0.66, 0.60), pocket * 0.34);

			// Subtle fine organic fragments & decomposed fibrous flecks (restrained, no harsh noise)
			float org_dark = smoothstep(0.78, 0.93, vnoise(p * 14.5 + vec2(11.4, 3.8))) * rich_hi;
			float org_fiber = smoothstep(0.84, 0.96, vnoise(p * 17.0 + vec2(27.1, 8.2))) * rich_hi;
			col = mix(col, col * vec3(0.68, 0.56, 0.48), org_dark * 0.28);
			col = mix(col, col + vec3(0.075, 0.056, 0.034), org_fiber * 0.26);
		}

		// 2. MOISTURE TRANSFORMATION (independent of richness)
		float dry_w = clamp((0.5 - moisture) * 2.0, 0.0, 1.0);
		float wet_w = clamp((moisture - 0.5) * 2.0, 0.0, 1.0);

		// DRY (0% -> 50%): fine dusty granules + sparse disconnected branching cracks (no closed loops)
		if (dry_w > 0.001) {
			float lum = dot(col, vec3(0.299, 0.587, 0.114));
			vec3 dusty = mix(col, vec3(lum) * vec3(1.07, 1.00, 0.92), 0.20 * dry_w);
			dusty = dusty * mix(1.0, 1.15, dry_w) + vec3(0.048, 0.039, 0.031) * dry_w;
			// Preserve fine dusty granular detail
			float gran1 = (vnoise(p * 16.5 + vec2(2.1, 9.4)) - 0.5) * 0.085 * dry_w;
			float gran2 = (vnoise(p * 31.0 + vec2(8.3, 4.7)) - 0.5) * 0.045 * dry_w;
			dusty += vec3(gran1 + gran2, (gran1 + gran2) * 0.92, (gran1 + gran2) * 0.84);
			// Sparse disconnected irregular cracks (gradually disappear as moisture increases)
			float crack = dry_crack_field(p) * (dry_w * dry_w * 0.4 + dry_w * 0.6);
			dusty = mix(dusty, dusty * 0.46, crack * 0.72);
			col = dusty;
		}

		// WET (50% -> 100%): damp cohesive darkening without crushing detail + subtle localized moisture reflections
		if (wet_w > 0.001) {
			// Preserve visible surface details & organic particles (moderate cohesive darkening)
			float dark_mul = mix(1.0, 0.73, wet_w);
			vec3 wet_tint = mix(vec3(0.95, 0.96, 1.01), vec3(1.01, 0.95, 0.91), richness);
			vec3 base_wet = col * dark_mul * wet_tint;
			// Preserve micro-detail contrast so particles & roots remain readable in wet soil
			float avg_l = dot(base_wet, vec3(0.299, 0.587, 0.114));
			col = mix(vec3(avg_l), base_wet, 1.0 + 0.14 * wet_w);

			// Subtle localized moisture reflections (avoid glossy plastic or liquid look)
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

		// --- EXPOSED CRUMBLY DIRT EDGE SHADING, OVERHANGS & STONE SEAM ---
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

		// Subtle organic contact darkening where dirt meets neighboring stone
		float dirt_occ = smooth_dirt_occ(p, 0.11);
		if (d > 4.0 && dirt_occ < 0.96) {
			float seam_ao = (1.0 - smoothstep(0.50, 0.96, dirt_occ)) * 0.24;
			col *= (1.0 - seam_ao);
		}

		float alpha = smoothstep(-0.8, 0.9, d);
		COLOR = vec4(clamp(col, 0.0, 1.0), alpha);
	}
}
