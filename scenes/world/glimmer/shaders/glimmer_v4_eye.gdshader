shader_type canvas_item;

// Glimmer V4 Modular Eye Expression Shader — V2 Anatomical Refinement (Godot 4.7)
// - V2 curved eyelids follow natural eye dome curvature with smooth tapered lash creases
//   and alpha-receding upper/lower masks so the REAL hand-painted, pigmentation-recolored
//   face skin from body_master.png shows through seamlessly (zero seams, zero residual outlines,
//   zero rectangular clipping across Very Pale -> Very Dark pigmentation).
// - V2 Frightened retains recognizable large glossy Glimmer eyes with restrained anatomical sclera.
// - Optional legacy_v1_mode (0.0 = V2 default, 1.0 = V1 before-comparison) strictly for A/B review.

uniform vec3 lid_skin_color = vec3(0.5373, 0.8275, 0.7176);
uniform vec3 iris_tint = vec3(0.16, 0.42, 0.52);
uniform float iris_tint_strength = 0.0;
uniform float side_sign = 1.0;          // +1.0 for near/left eye, -1.0 for far/right eye
uniform float upper_lid = 0.0;          // 0.0 = open, 1.0 = closed
uniform float lower_lid = 0.0;          // 0.0 = open, 0.5 = raised lower lid
uniform float lid_tilt = 0.0;           // + = gentle inward focus (Determined), - = subtle inner-lift/droop (Sad/Sleepy)
uniform float lid_arch = 0.16;          // Natural dome curvature of upper eyelid rim
uniform float eye_uv_pad = 0.10;        // Vertical UV padding (0.08 for V4 master eyes, 0.21 for V3 modular eyes)
uniform float highlight_boost = 0.0;    // Subtle glossy glint boost
uniform float startled_ring = 0.0;      // >0 ONLY on Frightened: gentle iris contraction + restrained sclera
uniform float legacy_v1_mode = 0.0;     // 0.0 = V2 refined, 1.0 = V1 legacy (for Before/After verification)

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a <= 0.004) {
		COLOR = vec4(0.0);
	} else {
		if (upper_lid <= 0.001 && lower_lid <= 0.001 && highlight_boost <= 0.001 && startled_ring <= 0.001 && iris_tint_strength <= 0.001) {
			COLOR = tex * v_modulate;
		} else if (legacy_v1_mode > 0.5) {
			// --- LEGACY V1 PATH (strictly for Before/After comparison capture) ---
			vec3 rgb = tex.rgb;
			float luma = dot(rgb, vec3(0.299, 0.587, 0.114));

			if (startled_ring > 0.001) {
				vec2 eye_center = vec2(0.50, 0.52);
				vec2 aspect_scale = (side_sign > 0.0) ? vec2(1.0, 1.0) : vec2(1.52, 1.0);
				vec2 delta = (UV - eye_center);
				float r_norm = length(delta * aspect_scale);
				float zoom = mix(1.0, 1.46, startled_ring);
				vec2 uv_contracted = clamp(eye_center + delta * zoom, vec2(0.005), vec2(0.995));
				vec4 iris_tex = texture(TEXTURE, uv_contracted);
				float ey_s = clamp((UV.y - 0.16) / 0.68, 0.0, 1.0);
				vec3 sclera_col = mix(vec3(0.79, 0.88, 0.90), vec3(0.95, 0.98, 0.99), smoothstep(0.05, 0.55, ey_s));
				vec2 px = TEXTURE_PIXEL_SIZE * 4.5;
				float a_min = min(
					min(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a),
					min(texture(TEXTURE, UV + vec2(0.0, px.y)).a, texture(TEXTURE, UV - vec2(0.0, px.y)).a)
				);
				float outer_rim = 1.0 - smoothstep(0.45, 0.92, a_min);
				float iris_mask = smoothstep(0.15, 0.65, iris_tex.a) * (1.0 - smoothstep(0.24, 0.30, r_norm));
				vec3 startled_rgb = mix(sclera_col, iris_tex.rgb, iris_mask);
				startled_rgb = mix(startled_rgb, tex.rgb, outer_rim);
				rgb = mix(rgb, startled_rgb, clamp(startled_ring, 0.0, 1.0));
				luma = dot(rgb, vec3(0.299, 0.587, 0.114));
			}

			if (highlight_boost > 0.001) {
				float spec = smoothstep(0.66, 0.96, luma);
				rgb = clamp(rgb + vec3(0.16, 0.20, 0.22) * spec * highlight_boost, 0.0, 1.0);
			}

			float ey = clamp((UV.y - 0.15) / 0.70, 0.0, 1.0);
			float ex_inward = (UV.x - 0.5) * 2.0 * side_sign;

			if (upper_lid > 0.001) {
				float curve_arch = -0.055 * (1.0 - ex_inward * ex_inward);
				float lid_y = upper_lid * 0.88 + lid_tilt * ex_inward * 0.22 + curve_arch;
				float dist_to_rim = ey - lid_y;
				float cover = 1.0 - smoothstep(-0.025, 0.025, dist_to_rim);
				float rim_band = exp(-pow(dist_to_rim / 0.042, 2.0)) * smoothstep(0.02, 0.12, upper_lid);
				float cast_sh = (1.0 - smoothstep(0.0, 0.14, dist_to_rim)) * smoothstep(-0.01, 0.03, dist_to_rim);
				float lid_grad = clamp((lid_y - ey) / max(lid_y, 0.08), 0.0, 1.0);
				vec3 lid_col = lid_skin_color * mix(0.84, 1.04, pow(lid_grad, 0.65));
				vec3 rim_col = vec3(0.055, 0.125, 0.140);
				rgb = mix(rgb, rgb * 0.72, cast_sh * 0.55);
				rgb = mix(rgb, lid_col, cover);
				rgb = mix(rgb, rim_col, rim_band * 0.92);
			}

			if (lower_lid > 0.001) {
				float low_y = 1.0 - lower_lid * 0.72 + 0.04 * (ex_inward * ex_inward);
				float dist_low = low_y - ey;
				float low_cover = 1.0 - smoothstep(-0.025, 0.025, dist_low);
				float low_rim = exp(-pow(dist_low / 0.036, 2.0)) * 0.68;
				vec3 low_col = lid_skin_color * 0.88;
				vec3 rim_col = vec3(0.075, 0.165, 0.185);
				rgb = mix(rgb, low_col, low_cover);
				rgb = mix(rgb, rim_col, low_rim);
			}

			COLOR = vec4(rgb, tex.a) * v_modulate;
		} else {
			// --- V2 ANATOMICAL REFINEMENT PATH ---
			vec3 rgb = tex.rgb;
			float out_a = tex.a;
			float luma = dot(rgb, vec3(0.299, 0.587, 0.114));

			// Subtle natural iris tint (strictly inactive when iris_tint_strength == 0.0)
			if (iris_tint_strength > 0.001) {
				float mid_iris = smoothstep(0.06, 0.20, luma) * (1.0 - smoothstep(0.45, 0.72, luma));
				float lower_crescent = smoothstep(0.42, 0.74, UV.y) * smoothstep(0.04, 0.16, luma) * (1.0 - smoothstep(0.55, 0.78, luma));
				float tint_w = clamp(max(mid_iris * 0.85, lower_crescent * 0.95) * iris_tint_strength, 0.0, 0.88);
				rgb = mix(rgb, iris_tint * clamp(luma * 2.1 + 0.18, 0.22, 1.15), tint_w);
				luma = dot(rgb, vec3(0.299, 0.587, 0.114));
			}

			// FRIGHTENED V2: Preserves recognizable large glossy Glimmer eye with a restrained,
			// soft aquatic-white sclera rim (never excessive cartoon white rings)
			if (startled_ring > 0.001) {
				vec2 eye_center = vec2(0.50, 0.51);
				vec2 aspect_scale = (side_sign > 0.0) ? vec2(1.0, 1.0) : vec2(1.42, 1.0);
				vec2 delta = (UV - eye_center);
				float r_norm = length(delta * aspect_scale);

				// Gentle iris contraction (1.20x instead of extreme 1.46x) keeps glossy eye large & recognizable
				float zoom = mix(1.0, 1.21, startled_ring);
				vec2 uv_contracted = clamp(eye_center + delta * zoom, vec2(0.005), vec2(0.995));
				vec4 iris_tex = texture(TEXTURE, uv_contracted);

				// Soft aquatic sclera shaded gently at top under brow for natural spherical volume
				float ey_s = clamp((UV.y - 0.12) / 0.76, 0.0, 1.0);
				vec3 sclera_col = mix(vec3(0.76, 0.86, 0.88), vec3(0.93, 0.97, 0.98), smoothstep(0.08, 0.58, ey_s));

				// Preserve crisp dark outer eye contour
				vec2 px = TEXTURE_PIXEL_SIZE * 4.0;
				float a_min = min(
					min(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a),
					min(texture(TEXTURE, UV + vec2(0.0, px.y)).a, texture(TEXTURE, UV - vec2(0.0, px.y)).a)
				);
				float outer_rim = 1.0 - smoothstep(0.42, 0.90, a_min);

				// Larger glossy iris radius (0.34..0.39) leaves only a restrained anatomical sclera ring
				float iris_mask = smoothstep(0.18, 0.68, iris_tex.a) * (1.0 - smoothstep(0.33, 0.39, r_norm));
				vec3 startled_rgb = mix(sclera_col, iris_tex.rgb, iris_mask);
				startled_rgb = mix(startled_rgb, tex.rgb, outer_rim);
				rgb = mix(rgb, startled_rgb, clamp(startled_ring, 0.0, 1.0));
				luma = dot(rgb, vec3(0.299, 0.587, 0.114));
			}

			if (highlight_boost > 0.001) {
				float spec = smoothstep(0.64, 0.96, luma);
				rgb = clamp(rgb + vec3(0.15, 0.19, 0.21) * spec * highlight_boost, 0.0, 1.0);
			}

			// Normalized eye coordinates preserving 3/4 perspective across V4 master & V3 modular eye padding
			float ey = clamp((UV.y - eye_uv_pad) / max(1.0 - 2.0 * eye_uv_pad, 0.2), 0.0, 1.0);
			float ex = clamp((UV.x - 0.5) * 2.0, -1.0, 1.0);
			float ex_inward = ex * side_sign;
			// Smooth corner taper so curved lash rims feather gracefully into eye corners
			float corner_taper = sqrt(max(1.0 - ex * ex * 0.82, 0.0));

			// Harmonious dark painted lash/crease ink color derived gently from skin luminance
			float skin_luma = dot(lid_skin_color, vec3(0.299, 0.587, 0.114));
			vec3 lash_ink = mix(vec3(0.035, 0.075, 0.095), lid_skin_color * 0.22, 0.35);
			vec3 soft_crease = mix(vec3(0.04, 0.09, 0.11), lid_skin_color * 0.42, 0.55);

			// UPPER EYELID V2: Curved anatomical arch + alpha-receding mask (zero skin-color seams!)
			if (upper_lid > 0.001) {
				// Parabolic dome curvature following natural eyeball contour + gentle asymmetric tilt
				float dome_arch = -lid_arch * (1.0 - ex * ex);
				// Subtle organic S-curve for inner-elevation (Sad) or calm focus (Determined)
				float tilt_curve = lid_tilt * ex_inward * (0.19 - 0.04 * ex * ex);
				float lid_y = upper_lid * 0.84 + tilt_curve + dome_arch;
				float dist_to_rim = ey - lid_y;

				// Soft cast shadow onto the glossy eye right beneath the upper lash rim
				float cast_sh = (1.0 - smoothstep(0.0, 0.15, dist_to_rim)) * smoothstep(-0.015, 0.035, dist_to_rim);
				rgb = mix(rgb, rgb * 0.68, cast_sh * 0.58 * corner_taper);

				// Graceful tapered dark lash line right along the curved eyelid boundary
				float rim_w = mix(0.022, 0.034, corner_taper);
				float rim_band = exp(-pow(dist_to_rim / rim_w, 2.0)) * smoothstep(0.02, 0.12, upper_lid) * mix(0.55, 1.0, corner_taper);

				// Delicate translucent upper-eyelid fold shadow just above the lash rim (blends over real skin!)
				float fold_band = exp(-pow((dist_to_rim + 0.068) / 0.036, 2.0)) * smoothstep(0.06, 0.24, upper_lid) * corner_taper * mix(0.32, 0.18, clamp((0.45 - skin_luma) * 2.0, 0.0, 1.0));

				// Eye visibility below the curved rim; alpha recedes cleanly to 0 above the rim so real
				// hand-painted, pigmentation-recolored face skin from body_master.png shows through!
				float eye_keep = smoothstep(-0.022, 0.022, dist_to_rim);

				// Composite eye + lash line + subtle translucent fold shadow
				vec3 vis_rgb = mix(rgb, lash_ink, clamp(rim_band * 0.94, 0.0, 1.0));
				float vis_a = max(eye_keep, rim_band * 0.94);

				// Add subtle fold shadow above the lash line without opaque skin mismatch
				float above_mask = (1.0 - eye_keep) * fold_band;
				float combined_a = clamp(vis_a + above_mask * (1.0 - vis_a), 0.0, 1.0);
				if (combined_a > 0.001) {
					rgb = (vis_rgb * vis_a + soft_crease * above_mask * (1.0 - vis_a)) / combined_a;
				}
				out_a *= combined_a;
			}

			// LOWER EYELID V2: Soft curved upward crescent + alpha-receding mask
			if (lower_lid > 0.001) {
				float low_arch = 0.11 * (1.0 - ex * ex);
				float low_y = 1.0 - lower_lid * 0.64 + low_arch;
				float dist_low = low_y - ey;

				float eye_keep_low = smoothstep(-0.024, 0.024, dist_low);
				float low_rim = exp(-pow(dist_low / 0.028, 2.0)) * 0.62 * corner_taper;

				vec3 low_rgb = mix(rgb, soft_crease, low_rim);
				float low_a = max(eye_keep_low, low_rim * 0.78);
				rgb = low_rgb;
				out_a *= low_a;
			}

			COLOR = vec4(rgb, out_a) * v_modulate;
		}
	}
}
