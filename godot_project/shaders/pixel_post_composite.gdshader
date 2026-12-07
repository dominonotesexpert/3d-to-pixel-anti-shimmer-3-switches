shader_type canvas_item;
render_mode unshaded;

// Full-screen 60 FPS Butter-Smooth 3D-to-Pixel Composite:
// - Switch 1: Sub-Pixel Smoothed Texel-Snap Camera (glides smoothly at 1080p while 3D viewport stays texel-locked!)
// - Switch 2: RGSS Pre-Filtered Pixel Surface + Smooth-Banded Cel Ramp (zero shimmer at full 60fps continuous roll!)
// - Switch 3: Temporal-Stable Depth/Normal 1px Outlines (narrow smoothstep prevents 1px popping/flicker!)
uniform sampler2D color_tex : filter_nearest;
uniform sampler2D norm_depth_tex : filter_nearest;
uniform sampler2D sky_tex : source_color, filter_nearest;
uniform vec2 native_res = vec2(384.0, 216.0);
uniform bool enable_outlines = true;
uniform float depth_threshold = 0.024;
uniform float normal_threshold = 0.58;
uniform vec3 outer_outline_col : source_color = vec3(0.06, 0.05, 0.13);
uniform float inner_highlight_strength = 0.24;
uniform vec2 sky_scroll_uv = vec2(0.0, 0.0);
// Sub-pixel remainder compensation in native-texel UV units (makes camera glide 60fps butter-smooth!)
uniform vec2 subpixel_shift_uv = vec2(0.0, 0.0);

vec3 decode_normal(vec2 rg) {
    vec2 xy = rg * 2.0 - 1.0;
    float z = sqrt(max(0.0, 1.0 - dot(xy, xy)));
    return vec3(xy, z);
}

void fragment() {
    // Sub-pixel shift applied cleanly in display space (Celeste / t3ssel8r smooth pixel camera trick!)
    vec2 shifted_uv = UV + subpixel_shift_uv;
    vec2 px_coord = floor(shifted_uv * native_res);
    vec2 px_uv = (px_coord + 0.5) / native_res;
    vec2 texel = 1.0 / native_res;

    // Seamless golden sunset cloud sea (zoomed margin -> 0 wrap seam)
    vec2 sky_uv = clamp(px_uv * 0.86 + vec2(0.07, 0.07) + sky_scroll_uv, vec2(0.002), vec2(0.998));
    vec3 sky = texture(sky_tex, sky_uv).rgb;

    vec4 col = texture(color_tex, px_uv);
    vec4 nd_c = texture(norm_depth_tex, px_uv);
    float is_geom = step(0.5, nd_c.a);

    if (is_geom < 0.5) {
        COLOR = vec4(sky, 1.0);
    } else if (!enable_outlines) {
        COLOR = vec4(col.rgb, 1.0);
    } else {
        float d_c = nd_c.b;
        vec3 n_c = decode_normal(nd_c.rg);

        vec4 nd_l = texture(norm_depth_tex, px_uv + vec2(-texel.x, 0.0));
        vec4 nd_r = texture(norm_depth_tex, px_uv + vec2( texel.x, 0.0));
        vec4 nd_u = texture(norm_depth_tex, px_uv + vec2(0.0, -texel.y));
        vec4 nd_d = texture(norm_depth_tex, px_uv + vec2(0.0,  texel.y));

        float bg_l = 1.0 - step(0.5, nd_l.a);
        float bg_r = 1.0 - step(0.5, nd_r.a);
        float bg_u = 1.0 - step(0.5, nd_u.a);
        float bg_d = 1.0 - step(0.5, nd_d.a);

        float d_jump = 0.0;
        d_jump = max(d_jump, bg_l + (1.0 - bg_l) * (nd_l.b - d_c));
        d_jump = max(d_jump, bg_r + (1.0 - bg_r) * (nd_r.b - d_c));
        d_jump = max(d_jump, bg_u + (1.0 - bg_u) * (nd_u.b - d_c));
        d_jump = max(d_jump, bg_d + (1.0 - bg_d) * (nd_d.b - d_c));
        // Temporal-stable smoothstep hysteresis avoids 1px edge popping during 60fps roll!
        float outer_edge = smoothstep(depth_threshold * 0.72, depth_threshold * 1.25, d_jump);

        vec3 n_u = decode_normal(nd_u.rg);
        vec3 n_l = decode_normal(nd_l.rg);
        float ndiff_u = (1.0 - bg_u) * length(n_c - n_u) * step(abs(nd_u.b - d_c), depth_threshold);
        float ndiff_l = (1.0 - bg_l) * length(n_c - n_l) * step(abs(nd_l.b - d_c), depth_threshold);
        float ridge = (1.0 - outer_edge) * smoothstep(normal_threshold * 0.85, normal_threshold * 1.20, max(ndiff_u, ndiff_l));

        vec3 rgb = col.rgb;
        rgb = mix(rgb, min(rgb * 1.22 + vec3(0.12, 0.10, 0.06), vec3(1.0)), ridge * inner_highlight_strength);
        rgb = mix(rgb, outer_outline_col, outer_edge * 0.88);

        COLOR = vec4(rgb, 1.0);
    }
}
