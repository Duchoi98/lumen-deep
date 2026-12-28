shader_type canvas_item;

// Continuous recessed contact shadow / ambient occlusion shader for Lumen Deep.
// Renders soft nonlinear depth occlusion on exposed background geology behind
// solid foreground terrain edges, with zero tile seams, zero stepped bands,
// subtle chipped-edge silhouette alignment, and bounded concave corner accumulation.

uniform sampler2D fg_solid_tex : filter_nearest, repeat_disable;
uniform vec2 map_size = vec2(54.0, 34.0);

// Calibrated artistic reach (in logical tile units)
uniform float reach_ceil = 0.46;
uniform float reach_wall = 0.32;
uniform float reach_floor = 0.22;

// Calibrated darkening per contact orientation (soft-knee capped via tanh)
uniform float strength_ceil = 0.42;
uniform float strength_wall = 0.34;
uniform float strength_floor = 0.25;
uniform float max_corner_darkening = 0.46;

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

float edge_fbm(vec2 p) {
	float v = 0.0;
	v += 0.55 * vnoise(p);
	v += 0.30 * vnoise(p * 2.13 + vec2(13.7, 7.1));
	v += 0.15 * vnoise(p * 4.37 + vec2(5.3, 19.2));
	return v;
}

float sample_solid(vec2 cell) {
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= map_size.x || cell.y >= map_size.y) {
		return 1.0;
	}
	vec2 uv = (cell + vec2(0.5)) / map_size;
	return step(0.5, texture(fg_solid_tex, uv).r);
}

float falloff_curve(float nd) {
	float t = clamp(1.0 - nd, 0.0, 1.0);
	// Smooth nonlinear C1 falloff: strongest near contact, gently fading with zero hard steps
	return pow(t, 1.65) * (1.30 - 0.30 * t);
}

float eval_diag_corner(vec2 v, float jitter) {
	float ry = (v.y >= 0.0) ? reach_ceil : reach_floor;
	float rx = reach_wall;
	float nd = length(vec2(v.x / rx, v.y / ry)) + jitter;
	float f = falloff_curve(nd);
	float w_sum = abs(v.x) + abs(v.y) + 0.0001;
	float w_y = abs(v.y) / w_sum;
	float s_y = (v.y >= 0.0) ? strength_ceil : strength_floor;
	float str = mix(strength_wall, s_y, w_y);
	return f * str;
}

void fragment() {
	vec2 p = UV * map_size;
	vec2 c = floor(p);

	// Covered by solid foreground terrain: no background contact shadow needed
	if (sample_solid(c) > 0.5) {
		discard;
	}

	float s_up = sample_solid(c + vec2(0.0, -1.0));
	float s_dn = sample_solid(c + vec2(0.0, 1.0));
	float s_lt = sample_solid(c + vec2(-1.0, 0.0));
	float s_rt = sample_solid(c + vec2(1.0, 0.0));

	float s_ul = sample_solid(c + vec2(-1.0, -1.0));
	float s_ur = sample_solid(c + vec2(1.0, -1.0));
	float s_dl = sample_solid(c + vec2(-1.0, 1.0));
	float s_dr = sample_solid(c + vec2(1.0, 1.0));

	if (s_up + s_dn + s_lt + s_rt + s_ul + s_ur + s_dl + s_dr < 0.5) {
		discard;
	}

	vec2 f = fract(p);

	// Subtle stationary world-space organic edge perturbation matching foreground rock/dirt chipping
	float jitter = (edge_fbm(p * 3.15) - 0.5) * 0.085;

	// 1. Cardinal contact channels (continuous across shared seams of adjacent solid tiles)
	float ao_up = (s_up > 0.5) ? falloff_curve(f.y / reach_ceil + jitter) * strength_ceil : 0.0;
	float ao_dn = (s_dn > 0.5) ? falloff_curve((1.0 - f.y) / reach_floor + jitter) * strength_floor : 0.0;
	float ao_lt = (s_lt > 0.5) ? falloff_curve(f.x / reach_wall + jitter) * strength_wall : 0.0;
	float ao_rt = (s_rt > 0.5) ? falloff_curve((1.0 - f.x) / reach_wall + jitter) * strength_wall : 0.0;

	// 2. Outer convex corner channels (active only when adjacent cardinals are open; seamless handoff)
	float ao_diag = 0.0;
	if (s_ul > 0.5 && s_up < 0.5 && s_lt < 0.5) {
		ao_diag = max(ao_diag, eval_diag_corner(vec2(f.x, f.y), jitter));
	}
	if (s_ur > 0.5 && s_up < 0.5 && s_rt < 0.5) {
		ao_diag = max(ao_diag, eval_diag_corner(vec2(-(1.0 - f.x), f.y), jitter));
	}
	if (s_dl > 0.5 && s_dn < 0.5 && s_lt < 0.5) {
		ao_diag = max(ao_diag, eval_diag_corner(vec2(f.x, -(1.0 - f.y)), jitter));
	}
	if (s_dr > 0.5 && s_dn < 0.5 && s_rt < 0.5) {
		ao_diag = max(ao_diag, eval_diag_corner(vec2(-(1.0 - f.x), -(1.0 - f.y)), jitter));
	}

	// 3. Smooth probabilistic union so concave corners accumulate naturally without harsh doubling
	float trans = (1.0 - ao_up) * (1.0 - ao_dn) * (1.0 - ao_lt) * (1.0 - ao_rt) * (1.0 - ao_diag);
	float raw_ao = 1.0 - trans;

	// Soft-knee cap preserves geological texture readability even in tight concave corners
	float ao = max_corner_darkening * tanh(raw_ao / max(0.001, max_corner_darkening));
	if (ao < 0.004) {
		discard;
	}

	// Neutral deep charcoal-slate occlusion works consistently over both basalt and warm dirt
	COLOR = vec4(0.02, 0.024, 0.032, ao);
}
