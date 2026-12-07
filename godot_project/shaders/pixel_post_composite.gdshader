shader_type canvas_item;
render_mode unshaded;

// Razor-Sharp 60 FPS 3D-to-Pixel Composite (Exact 640x360 -> 3x 1920x1080 Square Pixels!):
// - Clean high-contrast deep orbital twilight / arcade starfield backdrop (ZERO noisy clutter!)
// - Switch 1: 1:1 Texel-Matched Grid (640x360) + Sub-Pixel Camera Remainder Shift
// - Switch 2: Pure NEAREST (Zero MSAA/Mipmap Blur) + Crisp 3-Band Arcade Lighting
// - Switch 3: Binary 1px Hull-Only Silhouette Contour (Emissive Thruster Glow Strictly Excluded!)
uniform sampler2D color_tex : filter_nearest;
uniform sampler2D norm_depth_tex : filter_nearest;
uniform sampler2D fx_tex : filter_nearest;

uniform vec2 native_res = vec2(640.0, 360.0);
uniform float time_sec = 0.0;
uniform bool enable_outlines = true;
uniform bool coarse_before_mode = false;
uniform vec2 subpixel_shift_uv = vec2(0.0, 0.0);
uniform vec3 outer_outline_col : source_color = vec3(0.04, 0.05, 0.12);

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

vec3 render_arcade_backdrop(vec2 px_coord, vec2 res, float t) {
    // Sleek dark high-contrast 90s arcade space/stratosphere gradient (lets white/red/cyan starfighter POP!)
    vec2 uv = (px_coord + 0.5) / res;
    // Stepped clean 16-bit night sky gradient (deep slate-navy -> cool cosmic indigo)
    float gy = floor(uv.y * 28.0) / 28.0;
    vec3 top_c = vec3(0.045, 0.062, 0.115);
    vec3 mid_c = vec3(0.075, 0.100, 0.175);
    vec3 bot_c = vec3(0.115, 0.130, 0.220);
    vec3 bg = mix(top_c, mid_c, smoothstep(0.0, 0.65, gy));
    bg = mix(bg, bot_c, smoothstep(0.65, 1.0, gy));

    // Subtle crisp atmospheric horizon band far at the bottom (never competes with ship!)
    float horiz = exp(-pow((uv.y - 0.90) * 9.5, 2.0));
    bg += vec3(0.12, 0.14, 0.24) * floor(horiz * 6.0) / 6.0;

    // 3 parallax layers of crisp 1px arcade stars scrolling cleanly along the flight vector!
    // Flight vector points up-right (~(-1.0, +0.42) relative star motion down-left)
    for (int layer = 0; layer < 3; layer++) {
        float speed = (layer == 0) ? 22.0 : ((layer == 1) ? 54.0 : 110.0);
        float cell_sz = (layer == 0) ? 18.0 : ((layer == 1) ? 26.0 : 40.0);
        vec2 scroll = vec2(floor(t * speed), -floor(t * speed * 0.42));
        vec2 p = px_coord + scroll;
        vec2 cid = floor(p / cell_sz);
        vec2 loc = mod(p, cell_sz);
        float rnd = hash21(cid + float(layer) * 71.3);
        if (rnd > 0.86) {
            vec2 star_pos = floor(vec2(hash21(cid + 11.7), hash21(cid + 37.9)) * (cell_sz - 4.0)) + 2.0;
            vec2 d = loc - star_pos;
            float is_star = 0.0;
            if (layer < 2) {
                is_star = step(abs(d.x), 0.5) * step(abs(d.y), 0.5);
            } else {
                // Fast foreground crisp 3px star streak aligned with jet flight
                is_star = step(abs(d.x), 1.5) * step(abs(d.y), 0.5);
            }
            if (is_star > 0.5) {
                float bright = (layer == 0) ? 0.35 : ((layer == 1) ? 0.58 : 0.82);
                vec3 sc = (rnd > 0.95) ? vec3(0.65, 0.88, 1.0) : vec3(0.86, 0.90, 1.0);
                bg = mix(bg, sc, bright);
            }
        }
    }
    return bg;
}

void fragment() {
    vec2 res = coarse_before_mode ? vec2(320.0, 180.0) : native_res;
    vec2 shifted_uv = UV + subpixel_shift_uv;
    vec2 px_coord = floor(shifted_uv * res);
    vec2 px_uv = (px_coord + 0.5) / res;
    vec2 texel = 1.0 / native_res;

    vec3 bg = render_arcade_backdrop(px_coord, res, time_sec);

    vec4 col = texture(color_tex, px_uv);
    vec4 nd_c = texture(norm_depth_tex, px_uv);
    vec4 fx = texture(fx_tex, px_uv);
    float is_hull = step(0.5, nd_c.a);

    vec3 rgb = bg;

    if (is_hull > 0.5) {
        rgb = col.rgb;
    } else if (enable_outlines) {
        // CRISP BINARY 1px OUTER SILHOUETTE ONLY (drawn on background pixel adjacent to metal hull!)
        // Zero interior smudging, zero semi-transparent gray halo, zero black borders on thruster glow!
        float n_l = step(0.5, texture(norm_depth_tex, px_uv + vec2(-texel.x, 0.0)).a);
        float n_r = step(0.5, texture(norm_depth_tex, px_uv + vec2( texel.x, 0.0)).a);
        float n_u = step(0.5, texture(norm_depth_tex, px_uv + vec2(0.0, -texel.y)).a);
        float n_d = step(0.5, texture(norm_depth_tex, px_uv + vec2(0.0,  texel.y)).a);
        float adj = max(max(n_l, n_r), max(n_u, n_d));
        if (adj > 0.5) {
            rgb = outer_outline_col;
        }
    }

    // Separate UN-OUTLINED luminous pixel thruster plasma jet (NEVER gets black ink border!)
    float fx_lum = max(fx.r, max(fx.g, fx.b));
    if (fx_lum > 0.04) {
        rgb = min(vec3(1.0), rgb * 0.25 + fx.rgb * 1.15);
    }

    COLOR = vec4(rgb, 1.0);
}
