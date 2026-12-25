shader_type canvas_item;

// Glimmer V3 Final 2D Natural Pigmentation + Modular Skin Marking Shader (Godot 4.7)
// - Uncompressed perceived brightness across Very Pale (near-white aquatic) -> Light -> Medium -> Deep -> Very Dark
// - Exact 1:1 identity at Original Lagoon reference (Medium Neutral) with zero color-space darkening
// - Preserves hand-painted shading, specular highlights, dark outlines, and rosy cheek blush
// - All uniforms are kept in texture sRGB space (matching TEXTURE.rgb directly in 2D canvas_item)

uniform sampler2D pigmentation_mask : filter_linear, repeat_disable;

uniform vec3 skin_color  = vec3(0.435294, 0.847059, 0.784314); // #6FD8C8 (Original Lagoon Ref)
uniform vec3 belly_color = vec3(0.937255, 0.921569, 0.823529); // #EFEBD2 (Original Lagoon Ref)
uniform vec3 gill_color  = vec3(0.894118, 0.537255, 0.588235); // #E48996 (Original Lagoon Ref)
uniform vec3 bulb_color  = vec3(0.921569, 0.835294, 0.580392); // #EBD594 (Original Lagoon Ref)

uniform sampler2D pattern_mask : filter_linear, repeat_disable;
uniform float pattern_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec3 pattern_color = vec3(0.180392, 0.521569, 0.560784);

const vec3 SRC_SKIN  = vec3(0.435294, 0.847059, 0.784314);
const vec3 SRC_BELLY = vec3(0.937255, 0.921569, 0.823529);
const vec3 SRC_GILL  = vec3(0.894118, 0.537255, 0.588235);
const vec3 SRC_BULB  = vec3(0.921569, 0.835294, 0.580392);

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

vec3 recolor_region(vec3 base_rgb, vec3 src_ref, vec3 dst_ref, float blush_protect) {
	// Exact identity shortcut: zero drift when target equals Original Lagoon reference
	if (distance(src_ref, dst_ref) < 0.002) {
		return base_rgb;
	}
	vec3 base_hsv = rgb2hsv(base_rgb);
	vec3 src_hsv  = rgb2hsv(src_ref);
	vec3 dst_hsv  = rgb2hsv(dst_ref);

	float luma = dot(base_rgb, vec3(0.299, 0.587, 0.114));

	// Keep dark ink outlines crisp while allowing full body & mid-shadow recoloring
	float outline_keep = smoothstep(0.10, 0.28, luma);
	float sat_keep = smoothstep(0.08, 0.22, luma);

	// Preserve natural rosy cheek blush on primary skin
	float blush = blush_protect * smoothstep(0.015, 0.095, base_rgb.r - base_rgb.b) * smoothstep(0.58, 0.84, luma);
	float strength = (1.0 - 0.74 * blush);

	// Hue shift (35% harmony on ink outlines, 100% on body)
	float dh = shortest_hue_delta(src_hsv.x, dst_hsv.x);
	float new_h = fract(base_hsv.x + dh * mix(0.35, 1.0, outline_keep) * strength);

	// Saturation transfer: gradually reduces cleanly down to near-white aquatic (0.06) at Very Pale
	float s_ratio = clamp(dst_hsv.y / max(src_hsv.y, 0.06), 0.06, 1.75);
	float sat_mask = (dst_hsv.y < src_hsv.y) ? sat_keep : outline_keep;
	float spec_sat = (dst_hsv.y < src_hsv.y) ? 1.0 : (1.0 - 0.30 * smoothstep(0.86, 0.99, luma));
	float target_s = clamp(base_hsv.y * mix(1.0, s_ratio, sat_mask * spec_sat * strength), 0.0, 0.92);

	// Uncompressed perceived brightness preserving monotonic 3D shading contrast
	float target_v = base_hsv.z;
	if (dst_hsv.z < src_hsv.z) {
		// Proportional multiplicative darkening for Deep / Very Dark
		float v_ratio = clamp(dst_hsv.z / max(src_hsv.z, 0.05), 0.30, 1.0);
		float dark_v = base_hsv.z * mix(1.0, v_ratio, outline_keep * strength);
		// Retain crisp specular highlights for silhouette readability against dark cavern walls
		float spec_mask = smoothstep(0.80, 0.97, base_hsv.z);
		float lifted_spec = base_hsv.z * mix(v_ratio, 0.85, 0.44);
		target_v = mix(dark_v, max(dark_v, lifted_spec), spec_mask);
	} else {
		// Monotonic midtone lift + gentle high-key elevation for Light / Very Pale (near-white aquatic)
		float lift = clamp((dst_hsv.z - src_hsv.z) / max(1.0 - src_hsv.z, 0.05), 0.0, 1.0);
		float gamma_exp = mix(1.0, 0.34, lift);
		float lifted_v = pow(max(base_hsv.z, 0.0001), gamma_exp);
		// Subtle floor elevation at Very Pale so shaded undersides stay pearlescent, not muddy
		float pale_boost = clamp((lift - 0.55) / 0.45, 0.0, 1.0);
		lifted_v = mix(lifted_v, min(1.0, lifted_v + 0.10), pale_boost * outline_keep);
		target_v = mix(base_hsv.z, lifted_v, outline_keep * strength);
	}

	return hsv2rgb(vec3(new_h, target_s, clamp(target_v, 0.0, 1.0)));
}

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a <= 0.004) {
		COLOR = vec4(0.0);
	} else {
		vec4 m = texture(pigmentation_mask, UV);
		float w_sum = m.r + m.g + m.b + m.a;
		vec3 final_rgb = tex.rgb;
		if (w_sum > 0.001) {
			vec4 w = m / w_sum;
			vec3 c_skin = recolor_region(tex.rgb, SRC_SKIN, skin_color, 1.0);

			if (pattern_intensity > 0.001 && w.r > 0.001) {
				float p_val = texture(pattern_mask, UV).r;
				float p_blend = clamp(p_val * pattern_intensity, 0.0, 1.0);
				if (p_blend > 0.001) {
					vec3 c_pattern = recolor_region(tex.rgb, SRC_SKIN, pattern_color, 1.0);
					c_skin = mix(c_skin, c_pattern, p_blend);
				}
			}

			vec3 c_belly = recolor_region(tex.rgb, SRC_BELLY, belly_color, 0.0);
			vec3 c_gill  = recolor_region(tex.rgb, SRC_GILL,  gill_color,  0.0);
			vec3 c_bulb  = recolor_region(tex.rgb, SRC_BULB,  bulb_color,  0.0);
			final_rgb = c_skin * w.r + c_belly * w.g + c_gill * w.b + c_bulb * w.a;
		}
		COLOR = vec4(final_rgb, tex.a) * v_modulate;
	}
}
