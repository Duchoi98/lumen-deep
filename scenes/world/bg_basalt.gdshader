shader_type canvas_item;

// High-resolution (90 source px/tile at 1440x1440 over 16x16 logical tiles) background basalt shader.
// Concept C — Weathered Moist Interior:
// Samples a seamless, hand-painted world-space basalt wall texture continuously across
// adjacent background basalt cells so rock formations stay 100% stationary during camera
// movement, zoom, and foreground excavation. Obeys authoritative colony.gd background_geology.

uniform sampler2D bg_basalt_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D bg_mask_tex : filter_nearest, repeat_disable;
uniform vec2 map_size = vec2(54.0, 34.0);
uniform float tex_tiles = 16.0; // 1440px seamless texture = 16 logical tiles (90 px/tile)
uniform float brightness_scale = 0.96; // Recessed darkness matching existing background hierarchy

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

float sample_is_basalt(vec2 cell) {
	// Outside map bounds defaults to basalt interior
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= map_size.x || cell.y >= map_size.y) {
		return 1.0;
	}
	vec2 uv = (cell + vec2(0.5)) / map_size;
	return texture(bg_mask_tex, uv).r;
}

void fragment() {
	vec2 p = UV * map_size; // Continuous world-space tile coordinates [0..W, 0..H]
	vec2 cell = floor(p);

	float is_basalt = sample_is_basalt(cell);
	if (is_basalt < 0.5) {
		discard;
	}

	// Continuous stationary world-space sampling (never moves on pan/zoom/excavate)
	vec2 tex_uv = p / tex_tiles;
	vec3 col = texture(bg_basalt_tex, tex_uv).rgb;

	// Very subtle, non-repeating macro tonal drift & cool/warm humidity variation
	// across the entire world map to break up any long-range repetition.
	float macro_a = vnoise(p * 0.085 + vec2(11.3, 4.7)) - 0.5;
	float macro_b = vnoise(p * 0.19 + vec2(27.1, 19.3)) - 0.5;
	float tone_drift = 1.0 + macro_a * 0.13 + macro_b * 0.06;
	col *= tone_drift * brightness_scale;

	// Subtle cool blue-slate vs slightly muted mineral-gray humidity shift
	float hue_shift = vnoise(p * 0.065 + vec2(3.9, 31.2)) - 0.5;
	col += vec3(-0.004, 0.003, 0.006) * hue_shift;

	// Clamp to stay safely recessed behind foreground terrain and prominent Glimmers
	col = clamp(col, vec3(0.025, 0.032, 0.044), vec3(0.28, 0.32, 0.38));

	COLOR = vec4(col, 1.0);
}
