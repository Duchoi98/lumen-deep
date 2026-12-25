shader_type canvas_item;

// ISOLATED 2D Pigmentation Range Exploration Shader (Godot 4.7)
// Fixes midtone/value compression from the earlier additive-value recolor pass so
// Very Pale -> Light -> Medium -> Deep -> Very Dark read distinctly down to 48px,
// while preserving hand-painted shading contrast, highlights, dark outlines, and cheek blush.

uniform sampler2D pigmentation_mask : filter_linear, repeat_disable;

uniform vec3 skin_color  : source_color = vec3(0.435, 0.847, 0.784); // #6FD8C8 (Lagoon Ref)
uniform vec3 belly_color : source_color = vec3(0.937, 0.922, 0.824); // #EFEBD2 (Lagoon Ref)
uniform vec3 gill_color  : source_color = vec3(0.894, 0.537, 0.588); // #E48996 (Lagoon Ref)
uniform vec3 bulb_color  : source_color = vec3(0.922, 0.835, 0.580); // #EBD594 (Lagoon Ref)

uniform sampler2D pattern_mask : filter_linear, repeat_disable;
uniform float pattern_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec3 pattern_color : source_color = vec3(0.180, 0.520, 0.560);

const vec3 SRC_SKIN  = vec3(0.435, 0.847, 0.784);
const vec3 SRC_BELLY = vec3(0.937, 0.922, 0.824);
const vec3 SRC_GILL  = vec3(0.894, 0.537, 0.588);
const vec3 SRC_BULB  = vec3(0.922, 0.835, 0.580);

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

vec3 recolor_region_2d(vec3 base_rgb, vec3 src_ref, vec3 dst_ref, float blush_protect) {
	// Exact identity shortcut at original Lagoon reference
	if (distance(src_ref, dst_ref) < 0.001) {
		return base_rgb;
	}
	vec3 base_hsv = rgb2hsv(base_rgb);
	vec3 src_hsv  = rgb2hsv(src_ref);
	vec3 dst_hsv  = rgb2hsv(dst_ref);

	float luma = dot(base_rgb, vec3(0.299, 0.587, 0.114));

	// Tighter outline mask so dark ink lines remain crisp while body mid-shadows recolor fully
	float outline_keep = smoothstep(0.10, 0.28, luma);

	// Preserve natural rosy cheek blush on primary skin
	float blush = blush_protect * smoothstep(0.015, 0.095, base_rgb.r - base_rgb.b) * smoothstep(0.58, 0.84, luma);
	float strength = (1.0 - 0.74 * blush);

	// Full hue transfer on skin/midtones, 35% hue harmony on dark outlines
	float dh = shortest_hue_delta(src_hsv.x, dst_hsv.x);
	float new_h = fract(base_hsv.x + dh * mix(0.35, 1.0, outline_keep) * strength);

	// Saturation transfer (allows pearl/ice desaturation down to 0.14 and rich deep tones up to 1.75)
	float s_ratio = clamp(dst_hsv.y / max(src_hsv.y, 0.08), 0.14, 1.75);
	float spec_sat = 1.0 - 0.30 * smoothstep(0.86, 0.99, luma);
	float target_s = clamp(base_hsv.y * mix(1.0, s_ratio, outline_keep * spec_sat * strength), 0.0, 0.92);

	// Uncompressed perceived brightness mapping preserving monotonic 3D shading contrast
	float target_v = base_hsv.z;
	if (dst_hsv.z < src_hsv.z) {
		// Proportional multiplicative darkening (preserves shadow-to-highlight ratio)
		float v_ratio = clamp(dst_hsv.z / max(src_hsv.z, 0.05), 0.30, 1.0);
		float dark_v = base_hsv.z * mix(1.0, v_ratio, outline_keep * strength);
		// Retain crisp glossy rim highlights so Very Dark individuals stay readable against dark walls
		float spec_mask = smoothstep(0.80, 0.97, base_hsv.z);
		float lifted_spec = base_hsv.z * mix(v_ratio, 0.84, 0.42);
		target_v = mix(dark_v, max(dark_v, lifted_spec), spec_mask);
	} else {
		// Smooth monotonic midtone lift (gamma curve) so Very Pale reads truly pale without clipping shading
		float lift = clamp((dst_hsv.z - src_hsv.z) / max(1.0 - src_hsv.z, 0.05), 0.0, 1.0);
		float gamma_exp = mix(1.0, 0.44, lift);
		float lifted_v = pow(max(base_hsv.z, 0.0001), gamma_exp);
		target_v = mix(base_hsv.z, lifted_v, outline_keep * strength);
	}

	return hsv2rgb(vec3(new_h, target_s, clamp(target_v, 0.0, 1.0)));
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
			vec3 c_skin = recolor_region_2d(tex.rgb, SRC_SKIN, skin_color, 1.0);

			if (pattern_intensity > 0.001 && w.r > 0.001) {
				float p_val = texture(pattern_mask, UV).r;
				float p_blend = clamp(p_val * pattern_intensity, 0.0, 1.0);
				if (p_blend > 0.001) {
					vec3 c_pattern = recolor_region_2d(tex.rgb, SRC_SKIN, pattern_color, 1.0);
					c_skin = mix(c_skin, c_pattern, p_blend);
				}
			}

			vec3 c_belly = recolor_region_2d(tex.rgb, SRC_BELLY, belly_color, 0.0);
			vec3 c_gill  = recolor_region_2d(tex.rgb, SRC_GILL,  gill_color,  0.0);
			vec3 c_bulb  = recolor_region_2d(tex.rgb, SRC_BULB,  bulb_color,  0.0);
			final_rgb = c_skin * w.r + c_belly * w.g + c_gill * w.b + c_bulb * w.a;
		}
		COLOR = vec4(final_rgb, tex.a) * COLOR;
	}
}
