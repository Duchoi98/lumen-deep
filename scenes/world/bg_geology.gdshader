shader_type canvas_item;

// Unified high-resolution background geology shader (Concept C — Weathered Moist Interior).
// Renders both approved Background Basalt V1 and Background Dirt V1 in a single pass using
// one shared continuous material interface derived from authoritative colony.gd background_geology.
// Preserves exact texture sampling (1440x1440 over 16x16 tiles = 90 source px/tile), color
// calibration, macro tonal drift, and 100% cell-center material identity.

uniform sampler2D bg_basalt_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D bg_dirt_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D bg_mask_tex : filter_nearest, repeat_disable;
uniform vec2 map_size = vec2(54.0, 34.0);
uniform float tex_tiles = 16.0;
uniform float brightness_scale = 0.96;

// Tunable geological transition parameters (in logical tile units)
uniform float broad_warp_amp = 0.17;   // Multi-tile warp breaking rectangular/staircase alignment
uniform float medium_warp_amp = 0.075; // Sub-formation contour irregularity
uniform float facet_amp = 0.11;        // Angular basalt protrusion / pocket relief
uniform float fine_amp = 0.042;        // Restrained fine edge irregularity
uniform float edge_min_width = 0.032;  // Sharper angular basalt contact width (tiles)
uniform float edge_max_width = 0.078;  // Softer compacted sediment contact width (tiles)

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

// Cellular Voronoi returning vec2(f1, f2 - f1) for angular rock facets & sparse inclusions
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

float sample_is_basalt(vec2 cell) {
	// Outside map bounds defaults to basalt interior
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= map_size.x || cell.y >= map_size.y) {
		return 1.0;
	}
	vec2 uv = (cell + vec2(0.5)) / map_size;
	return texture(bg_mask_tex, uv).r;
}

// Exact 4-tap bilinear continuous field in [0..1] (1.0 at basalt centers, 0.0 at dirt centers)
float sample_mask_linear(vec2 p) {
	vec2 g = p - vec2(0.5);
	vec2 i0 = floor(g);
	vec2 f = fract(g);
	float s00 = sample_is_basalt(i0);
	float s10 = sample_is_basalt(i0 + vec2(1.0, 0.0));
	float s01 = sample_is_basalt(i0 + vec2(0.0, 1.0));
	float s11 = sample_is_basalt(i0 + vec2(1.0, 1.0));
	return mix(mix(s00, s10, f.x), mix(s01, s11, f.x), f.y);
}

vec3 sample_basalt_color(vec2 p) {
	vec2 tex_uv = p / tex_tiles;
	vec3 col = texture(bg_basalt_tex, tex_uv).rgb;

	float macro_a = vnoise(p * 0.085 + vec2(11.3, 4.7)) - 0.5;
	float macro_b = vnoise(p * 0.19 + vec2(27.1, 19.3)) - 0.5;
	float tone_drift = 1.0 + macro_a * 0.13 + macro_b * 0.06;
	col *= tone_drift * brightness_scale;

	float hue_shift = vnoise(p * 0.065 + vec2(3.9, 31.2)) - 0.5;
	col += vec3(-0.004, 0.003, 0.006) * hue_shift;

	return clamp(col, vec3(0.025, 0.032, 0.044), vec3(0.28, 0.32, 0.38));
}

vec3 sample_dirt_color(vec2 p) {
	vec2 tex_uv = p / tex_tiles;
	vec3 col = texture(bg_dirt_tex, tex_uv).rgb;

	float macro_a = vnoise(p * 0.08 + vec2(17.9, 9.3)) - 0.5;
	float macro_b = vnoise(p * 0.17 + vec2(5.2, 23.7)) - 0.5;
	float tone_drift = 1.0 + macro_a * 0.13 + macro_b * 0.06;
	col *= tone_drift * brightness_scale;

	float hue_shift = vnoise(p * 0.06 + vec2(13.4, 29.1)) - 0.5;
	col += vec3(0.006, -0.002, -0.004) * hue_shift;

	return clamp(col, vec3(0.032, 0.022, 0.017), vec3(0.26, 0.19, 0.15));
}

void fragment() {
	vec2 p = UV * map_size; // Continuous stationary world-space tile coordinates [0..W, 0..H]
	vec2 cell = floor(p);
	float cell_mat = sample_is_basalt(cell);

	// Fast-path check: if all 3x3 neighbor cells share the same material, skip interface math
	// (preserves pure basalt & dirt interior pixels with zero extra work).
	bool near_interface = false;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			if (abs(sample_is_basalt(cell + vec2(float(dx), float(dy))) - cell_mat) > 0.5) {
				near_interface = true;
			}
		}
	}

	if (!near_interface) {
		vec3 col = (cell_mat > 0.5) ? sample_basalt_color(p) : sample_dirt_color(p);
		COLOR = vec4(col, 1.0);
	} else {
		// 1. Multi-scale stationary world-space domain distortion (breaks straight & staircase grids)
		vec2 w_broad = vec2(
			vnoise(p * 0.27 + vec2(7.3, 19.1)) - 0.5,
			vnoise(p * 0.27 + vec2(31.7, 5.9)) - 0.5
		) * (2.0 * broad_warp_amp);

		vec2 w_med = vec2(
			vnoise(p * 0.72 + vec2(13.1, 41.3)) - 0.5,
			vnoise(p * 0.72 + vec2(53.9, 11.7)) - 0.5
		) * (2.0 * medium_warp_amp);

		vec2 total_warp = w_broad + w_med;
		float wlen = length(total_warp);
		if (wlen > 0.24) {
			total_warp *= (0.24 / wlen);
		}

		// Continuous signed material field in tile units (+ = basalt, - = dirt)
		float f_base = sample_mask_linear(p + total_warp) - 0.5;

		// 2. Angular basalt protrusions & softer sediment recesses (rotated Voronoi facets)
		mat2 rot = mat2(vec2(0.848, -0.530), vec2(0.530, 0.848));
		vec2 p_rot = rot * p;
		vec2 vor_main = voronoi_facets(p_rot * 0.88 + vec2(4.2, 9.7));
		// Angular facet bias: positive ridges protrude as sharp basalt shelves, hollows fill with dirt
		float facet_disp = (0.34 - vor_main.y) * facet_amp;

		// 3. Restrained fine rock-edge irregularity
		float fine_n = (vnoise(p * 2.9 + vec2(2.7, 15.3)) - 0.5) * 0.65
			+ (vnoise(p * 5.8 + vec2(21.4, 8.1)) - 0.5) * 0.35;
		float fine_disp = fine_n * (2.0 * fine_amp);

		float extra_disp = clamp(facet_disp + fine_disp, -0.14, 0.14);
		float field = f_base + extra_disp;

		// 4. Occasional small angular basalt inclusions near sediment edges
		if (field < -0.015 && field > -0.22) {
			float inc_gate = vnoise(p * 0.44 + vec2(43.1, 17.6));
			if (inc_gate > 0.60) {
				vec2 vor_inc = voronoi_facets(p_rot * 1.65 + vec2(18.3, 6.4));
				float chip = smoothstep(0.24, 0.12, vor_inc.x) * smoothstep(0.60, 0.74, inc_gate);
				// Keep inclusions strictly in the outer sediment edge band, never overriding dirt cores
				float edge_band = smoothstep(-0.22, -0.09, field);
				field += chip * edge_band * 0.22;
			}
		}

		// 5. Strict cell-center material identity safeguard:
		// Ensures the center of every logical cell (including 1x1 isolated deposits & thin lenses)
		// always visually represents sim.get_background_material(cell).
		vec2 cell_center = cell + vec2(0.5);
		float d_center = length(p - cell_center);
		float center_guard = smoothstep(0.23, 0.06, d_center);
		float guard_val = mix(-1.0, 0.09, center_guard);
		if (cell_mat > 0.5) {
			field = max(field, guard_val);
		} else {
			field = min(field, -guard_val);
		}

		// 6. Mix of sharper angular basalt contacts and slightly softer sediment contacts
		float sharp_n = vnoise(p * 0.52 + vec2(9.7, 24.3));
		float trans_w = mix(edge_min_width, edge_max_width, sharp_n);
		float hw = trans_w * 0.5;
		float basalt_mask = smoothstep(-hw, hw, field);

		vec3 basalt_col = sample_basalt_color(p);
		vec3 dirt_col = sample_dirt_color(p);
		vec3 col = mix(dirt_col, basalt_col, basalt_mask);
		COLOR = vec4(col, 1.0);
	}
}
