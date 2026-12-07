shader_type canvas_item;
render_mode unshaded;

// Razor-Sharp 60 FPS 3D-to-Pixel Composite + Knowledge-Base PixelFX Dual-Buffer Thruster Fire!
// Thruster VFX adapted directly from local knowledge base `patch-gg/pixelfx` (`scifi/jetpack.js` & `projectiles/rocket.js`,
// Hugo Duprez / Sprite Fusion MIT recipe):
//   1. Two-buffer philosophy: HARD stepped pixel COLOR buffer + SOFT radial additive LIGHT glow buffer
//   2. Ragged FBM noise-torn supersonic plume with dark crimson rim (ZERO rigid cones, ZERO checkerboard Bayer!)
//   3. 3 breathing white-hot Mach shock diamonds pulsing down each core
//   4. Torn-off 2-tone cooling flame puffs (firePuff) + warm-lit translucent exhaust smoke puffs (smokePuff)
//   5. Velocity-streaking pixel sparks + drifting cooling embers
//   6. Proper 3D depth occlusion against the starfighter hull + warm engine-back rim light!

uniform sampler2D color_tex : filter_nearest;
uniform sampler2D norm_depth_tex : filter_nearest;

uniform vec2 native_res = vec2(640.0, 360.0);
uniform float time_sec = 0.0;
uniform bool enable_outlines = true;
uniform bool coarse_before_mode = false;
uniform vec2 subpixel_shift_uv = vec2(0.0, 0.0);
uniform vec3 outer_outline_col : source_color = vec3(0.04, 0.05, 0.12);

// Twin 3D nozzle projections in native 640x360 pixels: xy = nozzle center px, z = linear_depth, w = length scale
uniform vec4 nozzle0 = vec4(210.0, 235.0, 0.45, 1.0);
uniform vec4 nozzle1 = vec4(245.0, 250.0, 0.45, 1.0);
// Projected 2D screen-space thrust direction (normalized, pointing aft away from nozzles)
uniform vec2 thrust_dir = vec2(-0.86, 0.50);
// Depth change per pixel along thrust_dir (so plume occludes accurately as fighter rolls!)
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

// Hugo Duprez / pixelfx 8-step blackbody fire palette (dark crimson -> bright orange -> gold -> white-hot)
vec3 fire_ramp(int idx) {
    if (idx <= 0) return vec3(0.165, 0.055, 0.071); // #2a0e12
    if (idx == 1) return vec3(0.361, 0.094, 0.094); // #5c1818
    if (idx == 2) return vec3(0.627, 0.157, 0.094); // #a02818 (dark crimson rim)
    if (idx == 3) return vec3(0.878, 0.314, 0.102); // #e0501a (deep fiery orange)
    if (idx == 4) return vec3(1.000, 0.541, 0.165); // #ff8a2a (vivid orange)
    if (idx == 5) return vec3(1.000, 0.761, 0.239); // #ffc23d (bright gold)
    if (idx == 6) return vec3(1.000, 0.953, 0.651); // #fff3a6 (pale yellow-white)
    return vec3(1.000, 1.000, 1.000);               // #ffffff (white-hot core)
}

vec3 smoke_ramp(float age) {
    if (age < 0.28) return vec3(0.494, 0.471, 0.529); // #7e7887
    if (age < 0.58) return vec3(0.353, 0.329, 0.388); // #5a5463
    if (age < 0.82) return vec3(0.239, 0.220, 0.275); // #3d3846
    return vec3(0.149, 0.133, 0.180);                 // #26222e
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

// Evaluate one complete pixelfx thruster jet (smoke wake + ragged FBM plume + shock diamonds + torn fire puffs + streaking sparks + additive light!)
void eval_thruster(
    vec2 px, vec4 noz, vec2 dir, float seed_off, float t,
    float is_hull, float hull_depth,
    inout vec3 color_buf, inout vec3 light_buf
) {
    vec2 perp = vec2(-dir.y, dir.x);
    vec2 rel = px - noz.xy;
    float u = dot(rel, dir);     // distance aft from nozzle bell (in 640x360 pixels!)
    float vp = dot(rel, perp);   // signed lateral offset from centerline

    // Dynamic jet length with 30fps crisp arcade flicker (exact jetpack.js / rocket.js breathing!)
    float fr = floor(t * 30.0);
    float flick = 0.88 + 0.10 * sin(t * 23.0 + seed_off) + 0.08 * (hash11(fr * 1.37 + seed_off) - 0.5);
    float L = 52.0 * noz.w * flick;

    // Early bounding box reject for ultra-fast GPU performance
    if (u < -16.0 || u > L + 115.0 || abs(vp) > 52.0) {
        return;
    }

    float fx_depth = noz.z + u * thrust_depth_slope;
    bool behind_hull = (is_hull > 0.5) && (hull_depth < fx_depth - 0.008);

    // 1. SOFT ADDITIVE LIGHT BUFFER (p.glow — always glows warmly around nozzle & lights hull rear edge!)
    float d_noz = length(rel - dir * 3.0);
    if (d_noz < 26.0) {
        float g = pow(1.0 - d_noz / 26.0, 2.0);
        light_buf += fire_ramp(6) * g * 0.42;
    }
    float d_mid = length(rel - dir * (L * 0.48));
    if (d_mid < 52.0) {
        float g = pow(1.0 - d_mid / 52.0, 2.0);
        light_buf += fire_ramp(4) * g * 0.24;
    }

    if (behind_hull) {
        return;
    }

    // 2. TRANSLUCENT WARM-LIT SMOKE PUFFS (rocket.js / jetpack.js wake cooling behind the flame tip!)
    for (int i = 0; i < 12; i++) {
        float fi = float(i);
        float life = 0.65 + hash11(fi * 7.1 + seed_off) * 0.45;
        float born = hash11(fi * 13.7 + seed_off) * life;
        float age = mod(t - born, life);
        float k = age / life; // 0 = newborn near flame tip, 1 = faded far aft
        float u0 = L * (0.58 + hash11(fi * 3.3 + seed_off) * 0.30);
        float speed = 95.0 + hash11(fi * 5.9 + seed_off) * 45.0;
        float pu = u0 + speed * age * (1.0 - 0.28 * k);
        float sway = (hash11(fi * 19.1 + seed_off) - 0.5) * 10.0 * k + sin(age * 6.0 + fi) * 2.2 * k;
        float rad = mix(3.2, 10.5, pow(k, 0.72));
        float dist = length(vec2(u - pu, vp - sway));
        if (dist < rad) {
            float alpha = min(1.0, age * 14.0) * pow(1.0 - k, 1.35) * 0.46;
            // Young smoke glows warmly from the fire ahead of it!
            float warm = exp(-age * 4.8);
            vec3 sm_col = mix(smoke_ramp(k), fire_ramp(4), warm * 0.68);
            // Crisp lit upper-left smoke highlight disc (fire/_lib.js smokePuff recipe!)
            float hi_d = length(vec2(u - pu + rad * 0.22, vp - sway + rad * 0.22));
            if (hi_d < rad * 0.55) {
                sm_col = mix(sm_col, fire_ramp(5), warm * 0.42 + 0.08);
            }
            color_buf = mix(color_buf, sm_col, alpha);
        }
    }

    // 3. TORN-OFF COOLING FLAME PUFFS (firePuff: 2-tone pixel blobs torn off the tip, cooling down the ramp!)
    for (int i = 0; i < 10; i++) {
        float fi = float(i);
        float life = 0.22 + hash11(fi * 9.3 + seed_off + 40.0) * 0.16;
        float born = hash11(fi * 17.3 + seed_off + 40.0) * life;
        float age = mod(t - born, life);
        float k = age / life;
        float u0 = L * (0.62 + hash11(fi * 4.7 + seed_off) * 0.32);
        float pu = u0 + (82.0 + hash11(fi * 11.1 + seed_off) * 52.0) * age;
        float p_vp = (hash11(fi * 23.1 + seed_off) - 0.5) * (4.5 + 8.0 * k);
        float rad = (3.4 + hash11(fi * 29.7 + seed_off) * 2.4) * (1.0 - k * 0.65);
        float dist = length(vec2(u - pu, vp - p_vp));
        if (dist < rad) {
            // Cooling step down Hugo's 8-step ramp: gold(5) -> orange(4) -> deep orange(3) -> crimson(2)
            int cidx = int(clamp(floor(5.6 - pow(k, 0.72) * 3.8), 2.0, 6.0));
            // Outer darker crimson/orange rim + bright offset inner core (exact firePuff look!)
            int rim_idx = max(1, cidx - 2);
            vec3 pcol = fire_ramp(rim_idx);
            float core_d = length(vec2(u - pu + rad * 0.20, vp - p_vp));
            if (core_d < rad * 0.72) {
                pcol = fire_ramp(cidx);
            }
            if (cidx >= 4 && core_d < rad * 0.36) {
                pcol = fire_ramp(min(7, cidx + 1));
            }
            color_buf = pcol;
            if (dist < rad * 1.4) {
                light_buf += fire_ramp(cidx) * (1.0 - k) * 0.14;
            }
        }
    }

    // 4. RAGGED NOISE-TORN SUPERSONIC PLUME + DARK CRIMSON RIM + 3 BREATHING MACH SHOCK DIAMONDS!
    if (u >= -2.0 && u <= L * 1.15) {
        float q = max(0.0, u / max(1.0, L));
        // Plump flame envelope bulging out of nozzle bell then tapering organically (rocket.js + jetpack.js!)
        float w = (6.2 + 3.6 * sin(min(q, 1.0) * 3.14159)) * (1.0 - 0.80 * pow(min(q, 1.0), 1.65));
        w = max(0.9, w);
        // Scrolling 2-octave FBM noise tears edges raggedly along the supersonic stream!
        float n = fbm2(vec2(vp * 0.24 + seed_off * 3.1, u * 0.14 - t * 24.0));
        float edge_q = abs(vp) / w + n * (0.22 + 0.36 * min(q, 1.0));

        if (edge_q <= 1.12) {
            float heat = (1.0 - q) * 1.18 - edge_q * 0.88 + n * 0.24;
            vec3 fcol;
            if (edge_q > 0.90) {
                // Dark crimson pixel rim so the flame reads as a crisp hand-pixeled shape, NOT a blurry smear!
                fcol = (heat > 0.18) ? fire_ramp(3) : fire_ramp(2);
            } else {
                // Hard stepped 6-tier arcade fire ramp (ZERO gradients, ZERO Bayer checkerboard!)
                int step_i = (heat > 0.80) ? 7 :
                             (heat > 0.60) ? 6 :
                             (heat > 0.42) ? 5 :
                             (heat > 0.24) ? 4 :
                             (heat > 0.06) ? 3 : 2;
                fcol = fire_ramp(step_i);
            }

            // White-hot throat right at nozzle exit!
            if (u < 5.5 && abs(vp) < w * 0.68) {
                fcol = fire_ramp(7);
            }

            // 3 Breathing Supersonic Mach Shock Diamonds strung down the core (exact jetpack.js / rocket.js!)
            for (int d_i = 0; d_i < 3; d_i++) {
                float fd = float(d_i);
                float du = (7.5 + fd * 10.5 + sin(t * 20.0 + fd * 1.9 + seed_off) * 1.2) * noz.w;
                if (du > L * 0.78) break;
                float rx = (4.2 - fd * 0.7) * noz.w;
                float ry = (3.0 - fd * 0.55) * noz.w;
                float md = abs(u - du) / max(1.0, rx) + abs(vp) / max(1.0, ry);
                if (md < 1.0) {
                    fcol = (md < 0.56) ? fire_ramp(7) : fire_ramp(6);
                }
            }
            color_buf = fcol;
        }
    }

    // 5. STREAKING VELOCITY SPARKS & DRIFTING EMBERS (spark + ember from pixelfx!)
    for (int i = 0; i < 10; i++) {
        float fi = float(i);
        float life = 0.22 + hash11(fi * 6.7 + seed_off + 90.0) * 0.24;
        float born = hash11(fi * 14.3 + seed_off + 90.0) * life;
        float age = mod(t - born, life);
        float k = 1.0 - age / life;
        float u0 = 4.0 + hash11(fi * 2.9 + seed_off + 90.0) * (L * 0.55);
        float v_par = 155.0 + hash11(fi * 8.1 + seed_off + 90.0) * 120.0;
        float v_lat = (hash11(fi * 15.7 + seed_off + 90.0) - 0.5) * 68.0;
        float su = u0 + v_par * age;
        float svp = (hash11(fi * 19.9 + seed_off + 90.0) - 0.5) * 5.0 + v_lat * age;
        // 5px velocity-stretched crisp pixel spark needle!
        float slen = mix(2.5, 6.5, k);
        if (u >= su - slen && u <= su + 0.6 && abs(vp - svp) < 0.85) {
            bool is_head = (u > su - slen * 0.45);
            int sidx = (k > 0.6) ? (is_head ? 7 : 6) : ((k > 0.3) ? (is_head ? 6 : 4) : 3);
            color_buf = fire_ramp(sidx);
            light_buf += fire_ramp(sidx) * 0.35 * k;
        }
    }
}

void fragment() {
    vec2 res = coarse_before_mode ? vec2(320.0, 180.0) : native_res;
    vec2 shifted_uv = UV + subpixel_shift_uv;
    vec2 px_coord = floor(shifted_uv * res);
    vec2 px_uv = (px_coord + 0.5) / res;
    vec2 texel = 1.0 / native_res;
    // Canonical 640x360 pixel coordinates for crisp consistent thruster scale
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
        // CRISP BINARY 1px OUTER SILHOUETTE ONLY (zero fuzzy halo, never drawn on fire!)
        float n_l = step(0.5, texture(norm_depth_tex, px_uv + vec2(-texel.x, 0.0)).a);
        float n_r = step(0.5, texture(norm_depth_tex, px_uv + vec2( texel.x, 0.0)).a);
        float n_u = step(0.5, texture(norm_depth_tex, px_uv + vec2(0.0, -texel.y)).a);
        float n_d = step(0.5, texture(norm_depth_tex, px_uv + vec2(0.0,  texel.y)).a);
        if (max(max(n_l, n_r), max(n_u, n_d)) > 0.5) {
            color_buf = outer_outline_col;
        }
    }

    // Evaluate dual-buffer PixelFX twin thrusters (color_buf + additive light_buf!)
    vec3 light_buf = vec3(0.0);
    // In coarse_before_mode, snap fx_px to coarse 320x180 grid too so BEFORE vs AFTER stays apples-to-apples!
    vec2 eval_px = coarse_before_mode ? ((floor(shifted_uv * res) + 0.5) * (native_res / res)) : fx_px;
    eval_thruster(eval_px, nozzle0, thrust_dir, 11.3, time_sec, is_hull, hull_depth, color_buf, light_buf);
    eval_thruster(eval_px, nozzle1, thrust_dir, 47.9, time_sec, is_hull, hull_depth, color_buf, light_buf);

    // Final dual-buffer composite: crisp pixel COLOR + soft radial additive LIGHT!
    vec3 final_rgb = min(vec3(1.0), color_buf + light_buf);
    COLOR = vec4(final_rgb, 1.0);
}
