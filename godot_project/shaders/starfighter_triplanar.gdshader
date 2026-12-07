shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Razor-Sharp 60 FPS 3D-to-Pixel Triplanar Shader:
// - use_sharp_pixel = false: demonstrates the blurry linear/mipmap trap that ruins pixel art!
// - use_sharp_pixel = true:  PURE filter_nearest at matched 1:1 texel density (ZERO blur!)
//   Single seamless cyan canopy (no side-projection double cockpit) + crisp tail-fin alpha trim.
uniform sampler2D top_tex_sharp : source_color, filter_nearest;
uniform sampler2D bottom_tex_sharp : source_color, filter_nearest;
uniform sampler2D side_tex_sharp : source_color, filter_nearest;

uniform sampler2D top_tex_blur : source_color, filter_linear_mipmap;
uniform sampler2D bottom_tex_blur : source_color, filter_linear_mipmap;
uniform sampler2D side_tex_blur : source_color, filter_linear_mipmap;

uniform bool is_tail_fin = false;
uniform bool use_sharp_pixel = true;
uniform bool use_cel_ramp = true;

varying vec3 v_local_normal;

void vertex() {
    v_local_normal = normalize(NORMAL);
}

vec4 sample_surface(vec2 uv0, vec2 uv1, vec3 ln) {
    // Only project side texture onto steep vertical lower-fuselage walls behind the cockpit (never duplicate canopy!)
    float allow_side = step(0.45, uv0.y) * step(0.84, abs(ln.x)) * step(abs(ln.y), 0.28);
    if (use_sharp_pixel) {
        if (is_tail_fin) return texture(side_tex_sharp, uv0);
        vec4 ct = texture(top_tex_sharp, uv0);
        vec4 cb = texture(bottom_tex_sharp, uv0);
        vec4 cs = texture(side_tex_sharp, uv1);
        vec4 tb = (ln.y >= 0.0) ? ct : cb;
        return mix(tb, cs, allow_side * step(0.5, cs.a));
    } else {
        if (is_tail_fin) return texture(side_tex_blur, uv0);
        vec4 ct = texture(top_tex_blur, uv0);
        vec4 cb = texture(bottom_tex_blur, uv0);
        vec4 cs = texture(side_tex_blur, uv1);
        vec4 tb = (ln.y >= 0.0) ? ct : cb;
        return mix(tb, cs, allow_side * step(0.5, cs.a));
    }
}

void fragment() {
    vec3 ln = normalize(v_local_normal);
    vec4 tex_c = sample_surface(UV, UV2, ln);
    if (is_tail_fin && tex_c.a < 0.5) {
        discard;
    }
    vec3 col = tex_c.rgb;

    float cyan_glow = smoothstep(0.28, 0.54, col.b + col.g * 0.65 - col.r * 1.45);
    ALBEDO = col;
    EMISSION = col * (0.60 + cyan_glow * 0.50);
    ROUGHNESS = 0.90;
    METALLIC = 0.0;
}

void light() {
    float ndl = dot(NORMAL, LIGHT);
    if (!use_cel_ramp) {
        float diff = max(ndl, 0.0) * ATTENUATION;
        DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * diff * 0.52;
    } else {
        float raw = clamp(ndl * 0.5 + 0.5, 0.0, 1.0) * ATTENUATION;
        float band = step(0.32, raw) * 0.5 + step(0.66, raw) * 0.5;
        vec3 cool_sh = vec3(0.60, 0.66, 0.86);
        vec3 warm_hi = vec3(1.16, 1.12, 1.04);
        DIFFUSE_LIGHT += ALBEDO * mix(cool_sh, warm_hi, band) * LIGHT_COLOR * 0.42;
    }
}
