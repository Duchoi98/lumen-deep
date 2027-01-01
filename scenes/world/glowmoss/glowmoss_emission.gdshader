shader_type canvas_item;

// Glowmoss V3.4 Stage C.1.1 — Controlled Filtering & Biological Emission Shader
// Supports exact side-by-side testing of F0, F1, F2, and F3 on identical geometry & placement:
//   filter_mode 0 (F0): Exact Stage C.1 baseline (no mipmaps, legacy quadratic em_s.a * max_rgb)
//   filter_mode 1 (F1): Standard linear mipmaps (straight alpha, legacy quadratic em_s.a * max_rgb)
//   filter_mode 2 (F2): Alpha-aware premultiplied-alpha mipmaps (un-premultiplied RGB, linear single-channel emission)
//   filter_mode 3 (F3): Optimized biological rendering (F2 natural + mip-bias-compensated linear emission clamped to organism tissue)

uniform sampler2D emission_mask : filter_linear_mipmap;
uniform vec3 emission_color : source_color = vec3(0.24, 0.90, 0.86);
uniform float emission_strength : hint_range(0.0, 2.5) = 0.85;
uniform float ambient_response : hint_range(0.1, 1.2) = 1.0;
uniform float depth_desat : hint_range(0.0, 0.5) = 0.0;
uniform bool emission_enabled = true;
uniform bool emission_only = false;
uniform int filter_mode = 3;
uniform bool premultiplied_natural = false;
uniform float emission_mip_bias : hint_range(-2.0, 1.0) = -0.85;

void fragment() {
    vec4 nat = texture(TEXTURE, UV);
    vec3 base_rgb = nat.rgb;
    if (premultiplied_natural && nat.a > 0.004) {
        base_rgb = clamp(nat.rgb / nat.a, 0.0, 1.0);
    }

    float em = 0.0;
    if (filter_mode <= 1) {
        // F0 & F1: legacy Stage C.1 sampling (em_s.a * max_rgb)
        vec4 em_s = texture(emission_mask, UV);
        em = em_s.a * max(em_s.r, max(em_s.g, em_s.b));
    } else if (filter_mode == 2) {
        // F2: linear single-channel emission (eliminates unintended quadratic m^2 double-alpha attenuation)
        vec4 em_s = texture(emission_mask, UV);
        em = max(em_s.r, max(em_s.g, em_s.b)) * smoothstep(0.02, 0.14, nat.a);
    } else {
        // F3: optimized biological emission — controlled negative mip bias preserves fine cellular nodes
        // strictly inside the organism's natural alpha silhouette (zero halo expansion outside anatomy)
        vec4 em_s = texture(emission_mask, UV, emission_mip_bias);
        float em_lin = max(em_s.r, max(em_s.g, em_s.b));
        float em_base = max(texture(emission_mask, UV).r, texture(emission_mask, UV).a);
        // Energy-conserving blend between base mip and bias-preserved cellular detail
        em = mix(em_base, em_lin, 0.72) * smoothstep(0.02, 0.12, nat.a);
    }

    float eff_strength = emission_enabled ? emission_strength : 0.0;

    if (emission_only) {
        vec3 e_col = emission_color * em * eff_strength;
        COLOR = vec4(clamp(e_col, 0.0, 0.96), clamp(em * 1.15, 0.0, 1.0));
    } else {
        if (depth_desat > 0.001) {
            float l = dot(base_rgb, vec3(0.299, 0.587, 0.114));
            base_rgb = mix(base_rgb, vec3(l * 0.86, l * 0.92, l * 1.04), depth_desat);
        }
        base_rgb *= ambient_response;
        if (emission_enabled && em > 0.04) {
            float luma = dot(base_rgb, vec3(0.299, 0.587, 0.114));
            base_rgb = mix(base_rgb, emission_color * max(luma * 1.15, 0.28), clamp(em * 0.78, 0.0, 0.75));
        }
        vec3 add_em = emission_color * em * eff_strength;
        vec3 combined = base_rgb + add_em;
        vec3 out_rgb = combined / (vec3(1.0) + max(combined - vec3(0.82), vec3(0.0)) * 0.45);
        float out_a = nat.a;
        if (filter_mode <= 1) {
            out_a = max(nat.a, clamp(em * eff_strength * 0.75, 0.0, 1.0));
        } else {
            // F2/F3: never expand alpha silhouette artificially beyond organism tissue
            out_a = max(nat.a, clamp(em * eff_strength * 0.45, 0.0, 1.0) * smoothstep(0.01, 0.10, nat.a));
        }
        COLOR = vec4(clamp(out_rgb, 0.0, 0.98), out_a);
    }
}
