shader_type canvas_item;

// Subtle dark-pigmentation mouth readability shader for Glimmer V3 (Godot 4.7).
// Strictly inactive (exact unmodified texture) on Very Pale, Light, and Medium skin.
// On Deep and Very Dark pigmentation, subtly deepens the mouth ink line and adds a
// gentle skin-tinted lower-lip light catch (no bright artificial outlines).

uniform vec3 skin_color = vec3(0.435294, 0.847059, 0.784314);
uniform float dark_skin_boost = 0.0; // 0.0 on Pale/Light/Medium, ramps smoothly up to 1.0 on Very Dark

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (dark_skin_boost <= 0.001) {
		COLOR = tex * v_modulate;
	} else {
		// Subtle lower-lip soft highlight right beneath the mouth stroke (natural painted rim light)
		vec2 up_uv = clamp(UV - vec2(0.0, TEXTURE_PIXEL_SIZE.y * 2.2), vec2(0.0), vec2(1.0));
		float stroke_above = texture(TEXTURE, up_uv).a;
		float lip_catch = stroke_above * (1.0 - tex.a) * dark_skin_boost * 0.34;

		vec3 lip_tint = clamp(skin_color * 1.48 + vec3(0.05, 0.07, 0.07), vec3(0.0), vec3(0.72));

		// Inside the mouth sprite itself: deepen dark ink line slightly, gently lift warm open-mouth interior
		vec3 rgb = tex.rgb;
		float warm_interior = smoothstep(0.04, 0.18, rgb.r - rgb.b);
		vec3 deep_ink = rgb * mix(1.0, 0.58, dark_skin_boost);
		vec3 warm_lifted = clamp(rgb * mix(1.0, 1.18, dark_skin_boost), vec3(0.0), vec3(1.0));
		vec3 mouth_rgb = mix(deep_ink, warm_lifted, warm_interior);

		// Composite mouth stroke over subtle lower-lip skin highlight
		float out_a = clamp(tex.a + lip_catch * (1.0 - tex.a), 0.0, 1.0);
		vec3 out_rgb = (out_a > 0.001)
			? (mouth_rgb * tex.a + lip_tint * lip_catch * (1.0 - tex.a)) / out_a
			: vec3(0.0);
		COLOR = vec4(out_rgb, out_a) * v_modulate;
	}
}
