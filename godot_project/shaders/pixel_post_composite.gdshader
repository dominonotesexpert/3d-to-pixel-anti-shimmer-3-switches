shader_type canvas_item;
render_mode unshaded;

// Razor-Sharp 60 FPS 3D-to-Pixel Composite + Supersonic Fighter Jet Blue Afterburner & Plasma Particle System!
// Built on local knowledge base `patch-gg/pixelfx` (`PAL.electric` + `scifi/jetpack.js` Mach shock diamonds
// + `projectiles/plasma-shot.js` surrounding ionized droplets, streaks & dual-buffer color + light glow):
//   1. Two-buffer philosophy: HARD stepped pixel COLOR buffer + SOFT radial electric-blue additive LIGHT buffer
//   2. Sleek pressurized supersonic blue-cyan afterburner plume with cobalt-blue rim & 4 breathing Mach shock diamonds
//   3. ZERO dirty gray rocket smoke — replaced with translucent ionized blue vapor & surrounding blue plasma particles
//   4. 14 surrounding 2-tone cyan/azure plasma droplets streaming around & aft of the jet + 16 velocity-stretched ion sparks
//   5. Proper 3D depth occlusion against the starfighter hull + cool electric-blue afterburner rim glow on engine bells!

uniform sampler2D color_tex : filter_nearest;
uniform sampler2D norm_depth_tex : filter_nearest;

uniform vec2 native_res = vec2(640.0, 360.0);
uniform float time_sec = 0.0;
uniform bool enable_outlines = true;
uniform bool coarse_before_mode = false;
uniform vec2 subpixel_shift_uv = vec2(0.0, 0.0);
uniform vec3 outer_outline_col : source_color = vec3(0.04, 0.05, 0.12);

uniform vec4 nozzle0 = vec4(210.0, 235.0, 0.45, 1.0);
uniform vec4 nozzle1 = vec4(245.0, 250.0, 0.45, 1.0);
uniform vec2 thrust_dir = vec2(-0.86, 0.50);
uniform float thrust_depth_slope = 0.0005;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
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

float fbm2(vec2 p) {
    return (vnoise(p) * 0.65 + vnoise(p * 2.13 + vec2(17.3, 9.1)) * 0.35) * 2.0 - 1.0;
}

// Authentic Supersonic Fighter-Jet Afterburner Palette (Real F-15 / F-14 Physics in Stepped Pixel Art!)
// Outer sheath: Electric Blue -> Periwinkle Violet -> Magenta
// Inner standing Mach shock diamonds (X-wave lattice): Rose-Coral -> Peach-Orange -> Cream-Gold -> White-Hot!
vec3 sheath_ramp(int idx) {
    if (idx <= 0) return vec3(0.118, 0.184, 0.541); // #1e2f8a deep cobalt outer fade
    if (idx == 1) return vec3(0.200, 0.345, 0.910); // #3358e8 vivid electric blue outer boundary!
    if (idx == 2) return vec3(0.361, 0.388, 1.000); // #5c63ff luminous blue-violet sheath
    if (idx == 3) return vec3(0.541, 0.329, 0.949); // #8a54f2 electric violet transition
    return vec3(0.745, 0.337, 0.831);               // #be56d4 ionized magenta-lavender chamber
}

vec3 diamond_ramp(int idx) {
    if (idx <= 0) return vec3(0.765, 0.345, 0.840); // #c358d6 magenta expansion gap
    if (idx == 1) return vec3(0.945, 0.435, 0.560); // #f16f8f hot rose-magenta shock shoulder
    if (idx == 2) return vec3(1.000, 0.612, 0.388); // #ff9c63 warm afterburner peach-orange X-wave
    if (idx == 3) return vec3(1.000, 0.820, 0.541); // #ffd18a luminous amber-gold diamond ridge
    if (idx == 4) return vec3(1.000, 0.935, 0.820); // #ffefd1 searing warm cream-white core
    return vec3(1.000, 0.990, 0.965);               // #fffcf6 pure white-hot Mach diamond pinch
}

vec3 render_arcade_backdrop(vec2 px_coord, vec2 res, float t) {
    vec2 uv = (px_coord + 0.5) / res;
    float gy = floor(uv.y * 28.0) / 28.0;
    vec3 top_c = vec3(0.045, 0.062, 0.115);
    vec3 mid_c = vec3(0.075, 0.100, 0.175);
    vec3 bot_c = vec3(0.115, 0.130, 0.220);
    vec3 bg = mix(top_c, mid_c, smoothstep(0.0, 0.65, gy));
    bg = mix(bg, bot_c, smoothstep(0.65, 1.0, gy));

    float horiz = exp(-pow((uv.y - 0.90) * 9.5, 2.0));
    bg += vec3(0.12, 0.14, 0.24) * floor(horiz * 6.0) / 6.0;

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
            float is_star = (layer < 2)
                ? step(abs(d.x), 0.5) * step(abs(d.y), 0.5)
                : step(abs(d.x), 1.5) * step(abs(d.y), 0.5);
            if (is_star > 0.5) {
                float bright = (layer == 0) ? 0.35 : ((layer == 1) ? 0.58 : 0.82);
                vec3 sc = (rnd > 0.95) ? vec3(0.65, 0.88, 1.0) : vec3(0.86, 0.90, 1.0);
                bg = mix(bg, sc, bright);
            }
        }
    }
    return bg;
}

// Real Supersonic Fighter-Jet Afterburner (F-15/F-14 Physics in Stepped Dual-Buffer Pixel Art!)
//   - Full-diameter cylindrical-to-gently-tapered supersonic column flush with the circular turbine bell
//   - Translucent electric blue -> periwinkle blue-violet -> lavender-magenta outer supersonic shear sheath
//   - 6 standing X-wave / hourglass Mach shock diamonds in hot rose-coral -> peach-orange -> cream-gold -> white
//   - Tight high-speed blue-violet shear boundary streaks hugging the plume (ZERO wild sci-fi bubbles, ZERO gray smoke!)
//   - Soft additive dual-buffer light_buf casting cool blue-violet glow on the engine bells & warm peach-violet core halo
void eval_fighter_afterburner(
    vec2 px, vec4 noz, vec2 dir, float seed_off, float t,
    float is_hull, float hull_depth,
    inout vec3 color_buf, inout vec3 light_buf
) {
    vec2 perp = vec2(-dir.y, dir.x);
    vec2 rel = px - noz.xy;
    float u = dot(rel, dir);     // axial distance aft from circular turbine bell (640x360 px)
    float vp = dot(rel, perp);   // signed lateral offset from engine centerline

    // Tight supersonic turbine shimmer (30fps crisp arcade pulse — straight, high-pressure, zero floppy wiggle!)
    float fr = floor(t * 30.0);
    float flick = 0.96 + 0.03 * sin(t * 34.0 + seed_off) + 0.025 * (hash11(fr * 1.37 + seed_off) - 0.5);
    float L = 114.0 * noz.w * flick;

    if (u < -14.0 || u > L + 36.0 || abs(vp) > 42.0) {
        return;
    }

    float fx_depth = noz.z + u * thrust_depth_slope;
    bool behind_hull = (is_hull > 0.5) && (hull_depth < fx_depth - 0.008);

    // 1. SOFT DUAL-BUFFER ADDITIVE ATMOSPHERIC GLOW (electric blue-violet sheath glow + turbine rim bounce!)
    if (u >= -12.0 && u <= L + 22.0) {
        float qg = clamp(u / max(1.0, L), 0.0, 1.0);
        float w_glow = mix(22.0, 12.0, qg) * noz.w;
        float d_axis = abs(vp) / max(1.0, w_glow);
        if (d_axis < 1.0) {
            float axial_env = smoothstep(-10.0, 3.0, u) * pow(1.0 - smoothstep(0.45, 1.15, u / max(1.0, L)), 1.35);
            float rad_env = pow(1.0 - d_axis, 2.1);
            // Vivid electric blue-violet atmospheric halo surrounding the entire jet column!
            light_buf += vec3(0.24, 0.44, 1.00) * rad_env * axial_env * 0.38;
        }
    }
    // Cool blue-violet reflection right inside & around the circular metal engine bell
    float d_noz = length(rel - dir * 2.5);
    if (d_noz < 28.0) {
        float g = pow(1.0 - d_noz / 28.0, 2.0);
        light_buf += vec3(0.32, 0.50, 1.00) * g * 0.42;
    }

    if (behind_hull) {
        return;
    }

    // 2. MAIN SUPERSONIC AFTERBURNER COLUMN (Full-Diameter Electric Blue-Violet Sheath + 6 X-Wave Peach-White Mach Diamonds!)
    if (u >= -2.5 && u <= L * 1.04) {
        float q = clamp(u / max(1.0, L), 0.0, 1.04);

        // Full circular turbine exit width (fills 100% of dark engine bell!), beefy over Mach cells, wisps cleanly at far tip!
        float qm = min(q, 1.0);
        float w = (9.6 * (1.0 - 0.38 * qm - 0.36 * qm * qm * qm)) * noz.w;
        // Subtle standing-wave barrel compression along the outer shear boundary
        w *= (1.0 + 0.05 * sin(q * 34.0 - t * 18.0 + seed_off) * (1.0 - q * 0.5));
        w = max(1.6, w);

        // High-speed supersonic shear-layer FBM micro-turbulence (razor-tight at nozzle, gentle dissipation near tail)
        float n = fbm2(vec2(vp * 0.28 + seed_off * 3.1, u * 0.15 - t * 48.0));
        float r = abs(vp) / w;
        float rq = r + n * mix(0.045, 0.22, q);

        // Graceful translucent tail fade (real jet exhaust fades seamlessly into night sky at the far tip!)
        float tail_fade = 1.0 - smoothstep(0.48, 1.04, q);
        float tip_alpha = pow(max(0.0, tail_fade), 1.55);

        if (rq <= 1.12 && tip_alpha > 0.04) {
            // --- A. OUTER ELECTRIC BLUE-VIOLET SHEATH + MAGENTA EXPANSION CORE ---
            float streak = 0.5 + 0.5 * sin(vp * 1.35 + seed_off + n * 2.0);
            float near_noz = 1.0 - smoothstep(0.0, 0.26, q);

            // Outer boundary (rq ~ 0.58..1.08) is electric blue -> periwinkle blue-violet!
            float inner_zone = clamp(1.0 - rq * 1.22 + near_noz * 0.14 * streak, 0.0, 1.0);
            int s_idx = (inner_zone > 0.66) ? 4 :
                        (inner_zone > 0.44) ? 3 :
                        (inner_zone > 0.24) ? 2 :
                        (inner_zone > 0.09) ? 1 : 0;

            // Lock crisp electric blue -> blue-violet outer sheath all along the pressurized upper/mid plume!
            if (q < 0.48 && rq > 0.54 && rq < 1.04) {
                s_idx = (rq > 0.80) ? 1 : 2;
            }
            vec3 plume_col = sheath_ramp(s_idx);

            // Stepped pixel-art translucency: solid luminous near nozzle/core, crisp semi-translucent blue-violet outer sheath & tail!
            float edge_soft = clamp((1.12 - rq) / 0.34, 0.0, 1.0);
            float raw_alpha = clamp(tip_alpha * mix(0.34, 0.94, edge_soft) * mix(0.88, 1.0, near_noz), 0.0, 0.96);
            float sheath_alpha = floor(raw_alpha * 5.0 + 0.35) / 5.0;

            // --- B. 6 STANDING X-WAVE / HOURGLASS MACH SHOCK DIAMONDS (Rose-Coral -> Peach-Orange -> Cream-Gold -> White-Hot!) ---
            float shock_val = 0.0;
            for (int d_i = 0; d_i < 6; d_i++) {
                float fd = float(d_i);
                float du = (7.8 + fd * 16.0 - fd * fd * 0.30 + sin(t * 30.0 + fd * 1.7 + seed_off) * 0.45) * noz.w;
                if (du > L * 0.90) break;

                float rx = (9.2 - fd * 0.42) * noz.w;
                float ry = (6.8 - fd * 0.45) * noz.w;
                float dx = (u - du) / max(1.0, rx);
                float dy = abs(vp) / max(1.0, ry);
                float adx = abs(dx);

                if (adx < 1.08 && dy < 1.08) {
                    float cell_amp = max(0.32, 1.04 - fd * 0.105);
                    // 1. Hot pinched Mach diamond core (blazing central pinch!)
                    float md = adx * 1.08 + dy * 1.26;
                    float core = max(0.0, 1.0 - md) * 1.24;

                    // 2. Signature X-shaped oblique Mach shock walls (>< luminous diagonal shock cones!)
                    float x_dist = abs(dy - adx * 0.80);
                    float x_arm = max(0.0, 1.0 - x_dist / 0.32) * (1.0 - adx * 0.38) * step(dy, 0.95) * 0.84;

                    float cell_v = max(core, x_arm) * cell_amp * (0.94 + 0.12 * n);
                    shock_val = max(shock_val, cell_v);
                }
            }

            // Inside circular nozzle throat (u < 7.0): hot peach-pink burner petals feeding into Diamond #0!
            if (u >= -2.0 && u < 7.5 && rq < 0.70) {
                float throat_v = (1.0 - rq / 0.70) * (0.82 + 0.22 * streak);
                shock_val = max(shock_val, throat_v);
            }

            // Composite hot Mach shock diamonds onto the electric blue-violet sheath using stepped pixel ramp!
            if (shock_val > 0.18) {
                int d_idx = (shock_val > 0.94) ? 5 :
                            (shock_val > 0.74) ? 4 :
                            (shock_val > 0.54) ? 3 :
                            (shock_val > 0.36) ? 2 :
                            (shock_val > 0.24) ? 1 : 0;
                plume_col = diamond_ramp(d_idx);
                sheath_alpha = max(sheath_alpha, clamp(shock_val * 1.28 * tip_alpha, 0.25, 1.0));
                sheath_alpha = floor(sheath_alpha * 5.0 + 0.45) / 5.0;

                // Soft warm rose-peach internal light bounce right on the brightest shock nodes!
                if (shock_val > 0.48) {
                    light_buf += vec3(1.00, 0.58, 0.64) * (shock_val - 0.48) * 0.44 * tip_alpha;
                }
            }

            color_buf = mix(color_buf, plume_col, clamp(sheath_alpha, 0.0, 1.0));
        }
    }

    // 3. TIGHT SUPERSONIC BLUE-VIOLET BOUNDARY SHEAR STREAKS (14 crisp 1px ionized wisps hugging the outer blue sheath!)
    for (int i = 0; i < 14; i++) {
        float fi = float(i);
        float life = 0.16 + hash11(fi * 7.3 + seed_off + 31.0) * 0.14;
        float age = mod(t - hash11(fi * 15.1 + seed_off + 31.0) * life, life);
        float k = age / life;
        float side = (mod(fi, 2.0) < 0.5) ? -1.0 : 1.0;
        float su = 2.0 + hash11(fi * 3.7 + seed_off + 31.0) * (L * 0.45) + (240.0 + hash11(fi * 9.1 + seed_off) * 130.0) * age;
        if (su > L * 1.15) continue;
        float q_p = clamp(su / max(1.0, L), 0.0, 1.0);
        float w_at = (9.6 * (1.0 - 0.38 * q_p - 0.36 * q_p * q_p * q_p)) * noz.w;
        float svp = side * w_at * (0.86 + 0.34 * hash11(fi * 19.7 + seed_off + 31.0) + 0.16 * k);
        float slen = mix(6.5, 2.5, k);
        if (u >= su - slen && u <= su + 0.5 && abs(vp - svp) < 0.62) {
            vec3 sc = (k < 0.45) ? sheath_ramp(2) : ((k < 0.78) ? sheath_ramp(1) : sheath_ramp(0));
            color_buf = mix(color_buf, sc, (1.0 - k) * 0.85);
            light_buf += vec3(0.32, 0.52, 1.00) * (1.0 - k) * 0.24;
        }
    }

    // 4. FINE HIGH-SPEED AFTERBURNER MICRO-SPARKS INSIDE THE WAKE (8 tiny 1px peach-white/violet sparks shooting straight aft!)
    for (int i = 0; i < 8; i++) {
        float fi = float(i);
        float life = 0.14 + hash11(fi * 6.1 + seed_off + 83.0) * 0.14;
        float age = mod(t - hash11(fi * 13.9 + seed_off + 83.0) * life, life);
        float k = 1.0 - age / life;
        float su = 8.0 + hash11(fi * 2.9 + seed_off + 83.0) * (L * 0.55) + (270.0 + hash11(fi * 8.3 + seed_off) * 140.0) * age;
        float svp = (hash11(fi * 17.7 + seed_off + 83.0) - 0.5) * 7.5 * noz.w;
        float slen = mix(2.0, 5.5, k);
        if (u >= su - slen && u <= su + 0.5 && abs(vp - svp) < 0.55) {
            vec3 spc = (k > 0.55) ? diamond_ramp(3) : ((k > 0.25) ? diamond_ramp(1) : sheath_ramp(2));
            color_buf = mix(color_buf, spc, k * 0.85);
            light_buf += spc * 0.22 * k;
        }
    }
}

void fragment() {
    vec2 res = coarse_before_mode ? vec2(320.0, 180.0) : native_res;
    vec2 shifted_uv = UV + subpixel_shift_uv;
    vec2 px_coord = floor(shifted_uv * res);
    vec2 px_uv = (px_coord + 0.5) / res;
    vec2 texel = 1.0 / native_res;
    vec2 fx_px = floor(shifted_uv * native_res) + 0.5;

    vec3 bg = render_arcade_backdrop(px_coord, res, time_sec);

    vec4 col = texture(color_tex, px_uv);
    vec4 nd_c = texture(norm_depth_tex, px_uv);
    float is_hull = step(0.5, nd_c.a);
    float hull_depth = nd_c.b;

    vec3 color_buf = bg;
    if (is_hull > 0.5) {
        color_buf = col.rgb;
    } else if (enable_outlines) {
        float n_l = step(0.5, texture(norm_depth_tex, px_uv + vec2(-texel.x, 0.0)).a);
        float n_r = step(0.5, texture(norm_depth_tex, px_uv + vec2( texel.x, 0.0)).a);
        float n_u = step(0.5, texture(norm_depth_tex, px_uv + vec2(0.0, -texel.y)).a);
        float n_d = step(0.5, texture(norm_depth_tex, px_uv + vec2(0.0,  texel.y)).a);
        if (max(max(n_l, n_r), max(n_u, n_d)) > 0.5) {
            color_buf = outer_outline_col;
        }
    }

    vec3 light_buf = vec3(0.0);
    vec2 eval_px = coarse_before_mode ? ((floor(shifted_uv * res) + 0.5) * (native_res / res)) : fx_px;
    eval_fighter_afterburner(eval_px, nozzle0, thrust_dir, 11.3, time_sec, is_hull, hull_depth, color_buf, light_buf);
    eval_fighter_afterburner(eval_px, nozzle1, thrust_dir, 47.9, time_sec, is_hull, hull_depth, color_buf, light_buf);

    vec3 final_rgb = min(vec3(1.0), color_buf + light_buf);
    COLOR = vec4(final_rgb, 1.0);
}
