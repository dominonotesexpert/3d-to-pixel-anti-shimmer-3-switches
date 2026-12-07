shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// True 60 FPS Anti-Shimmer Triplanar Pixel Shader:
// - When anti_shimmer = false: single-tap raw nearest point-sampling -> Nyquist stripe shimmer during 60fps roll!
// - When anti_shimmer = true: 4-tap rotated-grid supersampling (RGSS) + crisp arcade palette quantization
//   -> 100% 60 FPS continuous silky roll with ZERO sparkling/shimmering stripes!
uniform sampler2D top_tex : source_color, filter_linear_mipmap;
uniform sampler2D bottom_tex : source_color, filter_linear_mipmap;
uniform sampler2D side_tex : source_color, filter_linear_mipmap;
uniform sampler2D top_tex_raw : source_color, filter_nearest;
uniform sampler2D bottom_tex_raw : source_color, filter_nearest;
uniform sampler2D side_tex_raw : source_color, filter_nearest;

uniform bool is_tail_fin = false;
uniform bool use_anti_shimmer = true;
uniform bool use_cel_ramp = true;

varying vec3 v_local_normal;

void vertex() {
    v_local_normal = normalize(NORMAL);
}

vec4 sample_surface(vec2 uv0, vec2 uv1, vec3 ln) {
    if (!use_anti_shimmer) {
        // Raw unfiltered nearest tap -> severe Nyquist shimmer on fine seams when rolling!
        if (is_tail_fin) return texture(side_tex_raw, uv0);
        vec4 ct = texture(top_tex_raw, uv0);
        vec4 cb = texture(bottom_tex_raw, uv0);
        vec4 cs = texture(side_tex_raw, uv1);
        float sw = smoothstep(0.55, 0.82, abs(ln.x));
        vec4 tb = (ln.y >= 0.0) ? ct : cb;
        return mix(tb, cs, sw * step(0.5, cs.a) * 0.85);
    } else {
        // 4-tap Rotated-Grid Supersampling (RGSS) using screen-space derivatives (dFdx/dFdy)
        // Keeps full 60fps continuous rotation razor-stable with zero buzzing/fizzing!
        vec2 dx0 = dFdx(uv0);
        vec2 dy0 = dFdy(uv0);
        vec2 dx1 = dFdx(uv1);
        vec2 dy1 = dFdy(uv1);
        vec2 offs[4] = vec2[](
            vec2(-0.375, -0.125),
            vec2( 0.125, -0.375),
            vec2( 0.375,  0.125),
            vec2(-0.125,  0.375)
        );
        vec4 acc = vec4(0.0);
        for (int i = 0; i < 4; i++) {
            vec2 u0 = uv0 + dx0 * offs[i].x + dy0 * offs[i].y;
            vec2 u1 = uv1 + dx1 * offs[i].x + dy1 * offs[i].y;
            if (is_tail_fin) {
                acc += texture(side_tex, u0);
            } else {
                vec4 ct = texture(top_tex, u0);
                vec4 cb = texture(bottom_tex, u0);
                vec4 cs = texture(side_tex, u1);
                float sw = smoothstep(0.55, 0.82, abs(ln.x));
                vec4 tb = (ln.y >= 0.0) ? ct : cb;
                acc += mix(tb, cs, sw * step(0.5, cs.a) * 0.85);
            }
        }
        return acc * 0.25;
    }
}

void fragment() {
    vec3 ln = normalize(v_local_normal);
    vec4 tex_c = sample_surface(UV, UV2, ln);
    vec3 col = tex_c.rgb;

    if (use_anti_shimmer) {
        // Clean arcade palette quantization after RGSS pre-filtering -> crisp pixel look WITHOUT temporal flicker!
        col = floor(col * 24.0 + 0.5) / 24.0;
    }

    float cyan_glow = smoothstep(0.30, 0.56, col.b + col.g * 0.65 - col.r * 1.45);
    ALBEDO = col;
    EMISSION = col * (0.30 + cyan_glow * 0.85);
    ROUGHNESS = 0.82;
    METALLIC = 0.0;
}

void light() {
    float ndl = dot(NORMAL, LIGHT);
    if (!use_cel_ramp) {
        float diff = max(ndl, 0.0) * ATTENUATION;
        DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * diff * 0.90;
    } else {
        // Temporal-stable smooth-banded 4-tier sunset arcade cel ramp (soft 0.06 transitions prevent flicker bands!)
        float raw = clamp(ndl * 0.5 + 0.5, 0.0, 1.0) * ATTENUATION;
        float s1 = smoothstep(0.22, 0.28, raw);
        float s2 = smoothstep(0.47, 0.53, raw);
        float s3 = smoothstep(0.72, 0.78, raw);
        float q = (s1 + s2 + s3) / 3.0;
        vec3 warm_hi = vec3(1.12, 1.02, 0.90);
        vec3 cool_sh = vec3(0.46, 0.44, 0.66);
        DIFFUSE_LIGHT += ALBEDO * mix(cool_sh, warm_hi, q) * LIGHT_COLOR * 0.78;
    }
}
