shader_type canvas_item;

// Glimmer V3 Modular Eye Expression Shader (Godot 4.7)
// Preserves 100% of each individual's hand-painted eye artwork (Round, Oval, Gentle, Almond),
// 3/4 perspective, deep-blue iris reflections, and glossy highlights.
// - Neutral/Happy/Sleeping: exact unmodified texture
// - Curious: subtle wonder sparkle boost (large attentive pupils preserved)
// - Frightened: radial pupil contraction + soft 3D-shaded anatomical sclera reveal inside original eye outline
// - Determined/Sad/Sleepy: pigmentation-matched eyelids synced to individual skin_color

uniform vec3 lid_skin_color = vec3(0.435294, 0.847059, 0.784314);
uniform float side_sign = 1.0;          // +1.0 for near/left eye, -1.0 for far/right eye
uniform float upper_lid = 0.0;          // 0.0 = open, 1.0 = closed (future blink-ready)
uniform float lower_lid = 0.0;          // 0.0 = open, 0.5 = raised lower lid
uniform float lid_tilt = 0.0;           // + = inward focus (Determined), - = outward droop (Sad/Sleepy)
uniform float highlight_boost = 0.0;    // Subtle glossy glint boost
uniform float startled_ring = 0.0;      // >0 ONLY on Frightened: contracts iris & reveals anatomical sclera

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a <= 0.004) {
		COLOR = vec4(0.0);
	} else {
		// Exact identity shortcut at Neutral (and closed-sprite expressions)
		if (upper_lid <= 0.001 && lower_lid <= 0.001 && highlight_boost <= 0.001 && startled_ring <= 0.001) {
			COLOR = tex * v_modulate;
		} else {
			vec3 rgb = tex.rgb;
			float luma = dot(rgb, vec3(0.299, 0.587, 0.114));

			// FRIGHTENED ONLY: Smooth radial contraction of the real hand-painted iris/pupil
			// while preserving the exact outer eye silhouette & dark anatomical rim
			if (startled_ring > 0.001) {
				vec2 eye_center = vec2(0.50, 0.52);
				// Account for 3/4 horizontal narrowing on far/right eye so pupil stays proportional
				vec2 aspect_scale = (side_sign > 0.0) ? vec2(1.0, 1.0) : vec2(1.52, 1.0);
				vec2 delta = (UV - eye_center);
				float r_norm = length(delta * aspect_scale);

				// Sample the real hand-painted eye radially zoomed outward (= contracted pupil in center)
				float zoom = mix(1.0, 1.46, startled_ring);
				vec2 uv_contracted = clamp(eye_center + delta * zoom, vec2(0.005), vec2(0.995));
				vec4 iris_tex = texture(TEXTURE, uv_contracted);

				// Soft 3D-shaded anatomical sclera (gently shaded under top rim, bright & clean lower-mid)
				float ey_s = clamp((UV.y - 0.16) / 0.68, 0.0, 1.0);
				vec3 sclera_col = mix(vec3(0.79, 0.88, 0.90), vec3(0.95, 0.98, 0.99), smoothstep(0.05, 0.55, ey_s));

				// Keep the original dark outer outline crisp by detecting edge proximity via neighbor alpha
				vec2 px = TEXTURE_PIXEL_SIZE * 4.5;
				float a_min = min(
					min(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a),
					min(texture(TEXTURE, UV + vec2(0.0, px.y)).a, texture(TEXTURE, UV - vec2(0.0, px.y)).a)
				);
				float outer_rim = 1.0 - smoothstep(0.45, 0.92, a_min);

				// Inside contracted iris region -> real hand-painted iris; outside -> soft anatomical sclera
				float iris_mask = smoothstep(0.15, 0.65, iris_tex.a) * (1.0 - smoothstep(0.24, 0.30, r_norm));
				vec3 startled_rgb = mix(sclera_col, iris_tex.rgb, iris_mask);
				// Restore crisp original dark anatomical outline around the eye perimeter
				startled_rgb = mix(startled_rgb, tex.rgb, outer_rim);
				rgb = mix(rgb, startled_rgb, clamp(startled_ring, 0.0, 1.0));
				luma = dot(rgb, vec3(0.299, 0.587, 0.114));
			}

			// Subtle glossy specular boost (Curious wonder glint / Sad watery shimmer)
			if (highlight_boost > 0.001) {
				float spec = smoothstep(0.66, 0.96, luma);
				rgb = clamp(rgb + vec3(0.16, 0.20, 0.22) * spec * highlight_boost, 0.0, 1.0);
			}

			// Normalized eye-space coordinates inside the 120x120 sprite
			float ey = clamp((UV.y - 0.15) / 0.70, 0.0, 1.0);
			float ex_inward = (UV.x - 0.5) * 2.0 * side_sign;

			// Upper eyelid (Determined / Sad / Sleepy / future blink) — unchanged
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

			// Lower eyelid lift (Determined / Sleepy) — unchanged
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
		}
	}
}
