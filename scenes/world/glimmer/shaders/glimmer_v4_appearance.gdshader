shader_type canvas_item;

// Glimmer V4 Natural Pigmentation Shader (Godot 4.7, GL Compatibility)
// Restores the established V3 two-axis biological pigmentation pipeline:
// - Exact 1:1 identity shortcut for Medium Neutral Lagoon (zero drift)
// - Pixel-accurate specialized tissue protection mask:
//     R = Warm cheek blush (protected from skin hue rotation; luminance harmonized)
//     G = Golden luminous forehead & body/tail markings (protected as golden tissue)
//     B = Dark painted ink contours & occlusion creases
//     A = Luminous tissue isolation (reserved for future emission pass)
// - Preserves warm cream abdomen, warm inner ears, golden sheaths, and natural 3D highlights
// - Zero environmental lighting, zero artificial outlines, zero emission

uniform sampler2D pigmentation_mask : filter_linear, repeat_disable;
uniform sampler2D tissue_protection_mask : filter_linear, repeat_disable;
uniform sampler2D default_forehead_mask : filter_linear, repeat_disable;
uniform sampler2D default_body_tail_mask : filter_linear, repeat_disable;
uniform sampler2D forehead_marking_mask : filter_linear, repeat_disable;
uniform sampler2D body_tail_marking_mask : filter_linear, repeat_disable;
uniform sampler2D pattern_mask : filter_linear, repeat_disable;

uniform float is_identity = 1.0;

uniform vec3 skin_color = vec3(0.5373, 0.8275, 0.7176);   // #89D3B7 (V4 Lagoon Ref)
uniform vec3 belly_color = vec3(0.9843, 0.8902, 0.6275);  // #FBE3A0 (V4 Lagoon Ref)
uniform vec3 ear_color = vec3(0.8235, 0.7451, 0.5451);    // #D2BE8B (V4 Lagoon Ref)
uniform vec3 sheath_color = vec3(0.9216, 0.7255, 0.4314); // #EBB96E (V4 Lagoon Ref)

// Natural non-emissive skin pigmentation pattern (independent of golden luminous markings)
uniform float pattern_intensity = 0.0;
uniform vec3 pattern_color = vec3(0.5373, 0.8275, 0.7176);

uniform float replace_default_markings = 0.0;
uniform vec3 forehead_marking_color = vec3(0.98, 0.90, 0.62);
uniform float forehead_marking_strength = 0.0;
uniform vec3 body_tail_marking_color = vec3(0.98, 0.88, 0.58);
uniform float body_tail_marking_strength = 0.0;

const vec3 SRC_SKIN = vec3(0.5373, 0.8275, 0.7176);
const vec3 SRC_BELLY = vec3(0.9843, 0.8902, 0.6275);
const vec3 SRC_EAR = vec3(0.8235, 0.7451, 0.5451);
const vec3 SRC_SHEATH = vec3(0.9216, 0.7255, 0.4314);

varying vec4 v_modulate;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

float shortest_hue_delta(float h_src, float h_dst) {
	float d = h_dst - h_src;
	if (d > 0.5) d -= 1.0;
	if (d < -0.5) d += 1.0;
	return d;
}

vec3 recolor_region(vec3 base_rgb, vec3 src_ref, vec3 dst_ref, float cheek_weight, float contour_weight) {
	// Exact 1:1 identity shortcut: zero drift when target equals V4 Lagoon reference
	if (distance(src_ref, dst_ref) < 0.002) {
		return base_rgb;
	}

	vec3 base_hsv = rgb2hsv(base_rgb);
	vec3 src_hsv = rgb2hsv(src_ref);
	vec3 dst_hsv = rgb2hsv(dst_ref);

	float luma = dot(base_rgb, vec3(0.299, 0.587, 0.114));

	// Preserve dark painted ink outlines & deepest occlusion creases cleanly (V3 pipeline)
	float outline_keep = min(smoothstep(0.10, 0.28, luma), 1.0 - contour_weight * 0.72);
	float sat_keep = smoothstep(0.08, 0.22, luma);

	// Protect warm cheek blush from skin hue/saturation rotation while keeping luminance coherent
	float hue_sat_strength = 1.0 - cheek_weight;
	float val_strength = 1.0 - 0.35 * cheek_weight;

	// 1. Hue shift (30% harmony on ink outlines, 100% on skin, locked on cheeks)
	//    Keep aquatic skin shadows strictly inside Cool Blue <-> Warm Jade (<= 212 deg, zero purple drift)
	float dh = shortest_hue_delta(src_hsv.x, dst_hsv.x);
	float new_h = fract(base_hsv.x + dh * mix(0.30, 1.0, outline_keep) * hue_sat_strength + 1.0);
	if (cheek_weight < 0.05 && base_hsv.x >= 0.30 && base_hsv.x <= 0.65) {
		new_h = clamp(new_h, 0.34, 0.585);
	}

	// 2. Saturation transfer (smoothly desaturates down to near-white aquatic at Very Pale;
	//    bounded upper ratio so V4's painterly skin never over-saturates)
	float s_ratio = clamp(dst_hsv.y / max(src_hsv.y, 0.06), 0.08, 1.42);
	float sat_mask = (dst_hsv.y < src_hsv.y) ? sat_keep : outline_keep;
	float spec_sat = (dst_hsv.y < src_hsv.y) ? 1.0 : (1.0 - 0.34 * smoothstep(0.84, 0.99, luma));
	float target_s = clamp(base_hsv.y * mix(1.0, s_ratio, sat_mask * spec_sat * hue_sat_strength), 0.0, 0.80);

	// 3. Uncompressed perceived brightness preserving 3D painted shading & facial highlights
	float target_v = base_hsv.z;
	if (dst_hsv.z < src_hsv.z) {
		// Proportional multiplicative darkening with calibrated readability floor for Dark / Very Dark
		float v_ratio = clamp(dst_hsv.z / max(src_hsv.z, 0.05), 0.38, 1.0);
		float dark_v = base_hsv.z * mix(1.0, v_ratio, outline_keep * val_strength);
		// Retain crisp natural highlights on forehead, snout, and upper limbs against dark cavern walls
		float spec_mask = smoothstep(0.75, 0.96, base_hsv.z);
		float lifted_spec = base_hsv.z * mix(v_ratio, 0.86, 0.46);
		target_v = mix(dark_v, max(dark_v, lifted_spec), spec_mask);
	} else {
		// Monotonic midtone lift + gentle high-key elevation for Pale / Very Pale
		float lift = clamp((dst_hsv.z - src_hsv.z) / max(1.0 - src_hsv.z, 0.05), 0.0, 1.0);
		float gamma_exp = mix(1.0, 0.38, lift);
		float lifted_v = pow(max(base_hsv.z, 0.0001), gamma_exp);
		float pale_boost = clamp((lift - 0.55) / 0.45, 0.0, 1.0);
		lifted_v = mix(lifted_v, min(1.0, lifted_v + 0.09), pale_boost * outline_keep);
		target_v = mix(base_hsv.z, lifted_v, outline_keep * val_strength);
	}

	vec3 out_rgb = hsv2rgb(vec3(new_h, target_s, clamp(target_v, 0.0, 1.0)));

	// Keep warm rosy cheek blush purely peach-rose on Cool Blue skin (preventing any yellow rim)
	if (cheek_weight > 0.01 && dh > 0.03) {
		vec3 rosy_cheek = vec3(0.90, 0.65, 0.66) * clamp(target_v / 0.80, 0.52, 1.08);
		float cool_mix = clamp(dh * 4.2, 0.0, 0.48) * cheek_weight;
		out_rgb = mix(out_rgb, rosy_cheek, cool_mix);
	}

	return out_rgb;
}

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a <= 0.004) {
		COLOR = vec4(0.0);
	} else if (is_identity > 0.5 && pattern_intensity <= 0.001) {
		COLOR = tex * v_modulate;
	} else {
		vec4 m = texture(pigmentation_mask, UV);
		vec4 t = texture(tissue_protection_mask, UV);

		float w_skin = m.r;
		float w_belly = m.g;
		float w_ear = m.b;
		float w_sheath = m.a;
		float w_sum = w_skin + w_belly + w_ear + w_sheath;

		float cheek_w = t.r;
		float gold_mark_w = t.g;
		float contour_w = t.b;

		vec3 base_rgb = tex.rgb;
		if (w_sum > 0.001) {
			vec3 c_skin = recolor_region(tex.rgb, SRC_SKIN, skin_color, cheek_w, contour_w);

			// Natural non-emissive skin pigmentation pattern (strictly within skin tissue;
			// preserves cheek blush, golden markings, belly, inner ears, and sheaths)
			if (pattern_intensity > 0.001) {
				float p_val = texture(pattern_mask, UV).r;
				float p_tissue_guard = (1.0 - smoothstep(0.03, 0.18, w_belly))
					* (1.0 - smoothstep(0.03, 0.18, w_ear))
					* (1.0 - smoothstep(0.03, 0.18, w_sheath));
				float p_blend = clamp(p_val * pattern_intensity * (1.0 - cheek_w) * (1.0 - gold_mark_w) * p_tissue_guard, 0.0, 1.0);
				if (p_blend > 0.001) {
					vec3 c_pattern = recolor_region(tex.rgb, SRC_SKIN, pattern_color, cheek_w, contour_w);
					c_skin = mix(c_skin, c_pattern, p_blend);
				}
			}

			// Protect painted golden luminous markings from skin hue rotation
			if (gold_mark_w > 0.005 && replace_default_markings < 0.5) {
				vec3 c_gold = recolor_region(tex.rgb, SRC_SHEATH, sheath_color, 0.0, contour_w);
				c_skin = mix(c_skin, c_gold, clamp(gold_mark_w, 0.0, 1.0));
			}

			vec3 c_belly = recolor_region(tex.rgb, SRC_BELLY, belly_color, 0.0, contour_w);
			vec3 c_ear = recolor_region(tex.rgb, SRC_EAR, ear_color, 0.0, contour_w);
			vec3 c_sheath = recolor_region(tex.rgb, SRC_SHEATH, sheath_color, 0.0, contour_w);

			vec3 blended = (c_skin * w_skin + c_belly * w_belly + c_ear * w_ear + c_sheath * w_sheath) / w_sum;
			base_rgb = mix(tex.rgb, blended, clamp(w_sum, 0.0, 1.0));
		}

		// Optional variant marking replacement (disabled by default in 5x3 pigmentation reference mode)
		if (replace_default_markings > 0.5) {
			float def_fh = texture(default_forehead_mask, UV).r;
			float def_bt = texture(default_body_tail_mask, UV).r;
			float def_any = clamp(max(def_fh, def_bt) * w_skin, 0.0, 1.0);
			if (def_any > 0.01) {
				float luma_local = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
				vec3 clean_skin = skin_color * clamp(luma_local / 0.76, 0.62, 1.12);
				base_rgb = mix(base_rgb, clean_skin, def_any * 0.88);
			}
		}

		if (forehead_marking_strength > 0.005) {
			float fh_m = texture(forehead_marking_mask, UV).r * w_skin;
			if (fh_m > 0.01) {
				float shade = clamp(dot(tex.rgb, vec3(0.299, 0.587, 0.114)) / 0.78, 0.70, 1.12);
				vec3 fh_col = clamp(forehead_marking_color * shade, 0.0, 1.0);
				base_rgb = mix(base_rgb, fh_col, clamp(fh_m * forehead_marking_strength, 0.0, 0.92));
			}
		}

		if (body_tail_marking_strength > 0.005) {
			float bt_m = texture(body_tail_marking_mask, UV).r * w_skin;
			if (bt_m > 0.01) {
				float shade = clamp(dot(tex.rgb, vec3(0.299, 0.587, 0.114)) / 0.72, 0.62, 1.14);
				vec3 bt_col = clamp(body_tail_marking_color * shade, 0.0, 1.0);
				base_rgb = mix(base_rgb, bt_col, clamp(bt_m * body_tail_marking_strength, 0.0, 0.92));
			}
		}

		COLOR = vec4(base_rgb, tex.a) * v_modulate;
	}
}
