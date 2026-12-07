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

// Supersonic fighter jet electric-blue / cyan-violet afterburner ramp (pixelfx PAL.electric + Mach violet!)
vec3 jet_ramp(int idx) {
    if (idx <= 0) return vec3(0.055, 0.075, 0.240); // deep midnight indigo
    if (idx == 1) return vec3(0.110, 0.195, 0.560); // dark cobalt ionization edge
    if (idx == 2) return vec3(0.170, 0.345, 0.860); // electric royal-blue crisp rim
    if (idx == 3) return vec3(0.245, 0.580, 1.000); // vivid azure afterburner sheath
    if (idx == 4) return vec3(0.380, 0.800, 1.000); // bright sky-cyan plasma
    if (idx == 5) return vec3(0.660, 0.935, 1.000); // luminous ice-cyan
    if (idx == 6) return vec3(0.880, 0.985, 1.000); // searing cyan-white shock core
    return vec3(1.000, 1.000, 1.000);               // #ffffff pure white-hot Mach diamond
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

// Supersonic Blue Fighter-Jet Afterburner + Surrounding Blue Plasma Particle System!
void eval_fighter_afterburner(
    vec2 px, vec4 noz, vec2 dir, float seed_off, float t,
    float is_hull, float hull_depth,
    inout vec3 color_buf, inout vec3 light_buf
) {
    vec2 perp = vec2(-dir.y, dir.x);
    vec2 rel = px - noz.xy;
    float u = dot(rel, dir);     // distance aft from turbine bell (640x360 pixels)
    float vp = dot(rel, perp);   // signed lateral offset from jet centerline

    // Tight high-frequency supersonic afterburner pulse (30fps arcade crispness)
    float fr = floor(t * 30.0);
    float flick = 0.93 + 0.06 * sin(t * 28.0 + seed_off) + 0.05 * (hash11(fr * 1.37 + seed_off) - 0.5);
    float L = 78.0 * noz.w * flick;

    if (u < -16.0 || u > L + 125.0 || abs(vp) > 56.0) {
        return;
    }

    float fx_depth = noz.z + u * thrust_depth_slope;
    bool behind_hull = (is_hull > 0.5) && (hull_depth < fx_depth - 0.008);

    // 1. SOFT VOLUMETRIC ELECTRIC-BLUE / CYAN-VIOLET ADDITIVE LIGHT BUFFER (bathes engine bell & surrounding wake!)
    float d_noz = length(rel - dir * 5.0);
    if (d_noz < 30.0) {
        float g = pow(1.0 - d_noz / 30.0, 2.0);
        light_buf += vec3(0.28, 0.74, 1.00) * g * 0.46;
    }
    float d_mid = length(rel - dir * (L * 0.42));
    if (d_mid < 66.0) {
        float g = pow(1.0 - d_mid / 66.0, 2.0);
        light_buf += vec3(0.16, 0.36, 1.00) * g * 0.28;
    }

    if (behind_hull) {
        return;
    }

    // 2. SURROUNDING OUTER IONIZED COBALT-VIOLET EMBER MOTES (crisp 1-2px plasma stardust, ZERO muddy smoke ovals!)
    for (int i = 0; i < 12; i++) {
        float fi = float(i);
        float life = 0.42 + hash11(fi * 7.1 + seed_off) * 0.28;
        float age = mod(t - hash11(fi * 13.7 + seed_off) * life, life);
        float k = age / life;
        float side = (mod(fi, 2.0) < 0.5) ? -1.0 : 1.0;
        float pu = L * (0.25 + hash11(fi * 3.3 + seed_off) * 0.45) + (120.0 + hash11(fi * 5.9 + seed_off) * 70.0) * age;
        float pvp = side * (6.0 + hash11(fi * 19.1 + seed_off) * 7.5) * (0.7 + 1.1 * k) + sin(age * 11.0 + fi * 1.9) * 2.2;
        float dist = length(vec2(u - pu, vp - pvp));
        if (dist < mix(1.35, 0.65, k)) {
            color_buf = (k < 0.45) ? jet_ramp(3) : ((k < 0.78) ? jet_ramp(2) : jet_ramp(1));
        }
        if (dist < 4.5) {
            float mg = pow(1.0 - dist / 4.5, 2.0);
            light_buf += vec3(0.20, 0.44, 1.00) * mg * (1.0 - k) * 0.24;
        }
    }

    // 3. SUPERSONIC BLUE AFTERBURNER SHEATH + DE LAVAL SHOCK ENVELOPE + 4 DISTINCT MACH SHOCK DIAMONDS!
    if (u >= -1.0 && u <= L * 1.10) {
        float q = clamp(u / max(1.0, L), 0.0, 1.15);
        // Authentic supersonic convergent-divergent nozzle shape: snug at turbine lip, swells & ripples at Mach nodes, tapers razor-sharp!
        float swell = mix(4.6, 6.8, smoothstep(0.0, 0.14, q));
        float shock_wave = 1.0 + 0.11 * sin(q * 24.0 - t * 22.0 + seed_off);
        float w = swell * shock_wave * (1.0 - 0.88 * pow(min(q, 1.0), 1.38));
        w = max(0.85, w);

        // Fast supersonic FBM shear along the ionized blue sheath
        float n = fbm2(vec2(vp * 0.26 + seed_off * 3.1, u * 0.15 - t * 36.0));
        float edge_q = abs(vp) / w + n * (0.12 + 0.34 * min(q, 1.0));

        if (edge_q <= 1.08) {
            // Keep outer sheath vivid royal-blue / azure so the 4 bright cyan-white Mach shock diamonds POP cleanly!
            float heat = (1.0 - q * 0.92) * 0.86 - edge_q * 0.76 + n * 0.14;
            vec3 fcol;
            if (edge_q > 0.80) {
                // Crisp electric cobalt / royal-blue outer plasma sheath rim
                fcol = (heat > 0.14) ? jet_ramp(2) : jet_ramp(1);
            } else {
                // Stepped electric-blue sheath (caps at sky-cyan 5 so Mach diamonds 6-7 shine unmistakably!)
                int step_i = (heat > 0.62) ? 5 :
                             (heat > 0.40) ? 4 :
                             (heat > 0.20) ? 3 : 2;
                fcol = jet_ramp(step_i);
            }

            // Searing cyan-white ignition throat right inside the circular turbine bell
            if (u >= 0.0 && u < 4.5 && abs(vp) < w * 0.58) {
                fcol = (abs(vp) < w * 0.34) ? jet_ramp(7) : jet_ramp(6);
            }

            // 4 Distinct Breathing Supersonic Mach Shock Diamonds down the centerline (◆ ◆ ◆ ◆)!
            for (int d_i = 0; d_i < 4; d_i++) {
                float fd = float(d_i);
                float du = (9.0 + fd * 14.2 + sin(t * 26.0 + fd * 1.9 + seed_off) * 1.1) * noz.w;
                if (du > L * 0.84) break;
                float rx = (5.4 - fd * 0.65) * noz.w;
                float ry = (3.4 - fd * 0.45) * noz.w;
                float md = abs(u - du) / max(1.0, rx) + abs(vp) / max(1.0, ry);
                if (md < 1.0) {
                    fcol = (md < 0.48) ? jet_ramp(7) : ((md < 0.78) ? jet_ramp(6) : jet_ramp(5));
                    // Electric cyan-violet shock glow halo on every diamond!
                    light_buf += vec3(0.32, 0.78, 1.00) * (1.0 - md) * 0.26;
                }
            }
            color_buf = fcol;
        }
    }

    // 4. SURROUNDING BLUE PLASMA PARTICLE SYSTEM (16 2-tone cyan/azure plasma droplets orbiting & streaming AROUND the jet!)
    for (int i = 0; i < 16; i++) {
        float fi = float(i);
        float life = 0.30 + hash11(fi * 9.3 + seed_off + 40.0) * 0.24;
        float age = mod(t - hash11(fi * 17.3 + seed_off + 40.0) * life, life);
        float k = age / life;
        float side = (mod(fi, 2.0) < 0.5) ? -1.0 : 1.0;
        float u0 = 3.0 + hash11(fi * 4.7 + seed_off) * (L * 0.74);
        float pu = u0 + (102.0 + hash11(fi * 11.1 + seed_off) * 78.0) * age;
        // Orbiting halo around the blue afterburner cone (stays visibly OUTSIDE the core sheath!)
        float ring_r = 5.4 + hash11(fi * 23.1 + seed_off) * 5.2;
        float swirl = sin(age * 15.0 + fi * 2.3) * (2.6 + 3.4 * k);
        float pvp = side * ring_r * (0.68 + 0.92 * k) + swirl;
        float rad = (1.65 + hash11(fi * 29.7 + seed_off) * 1.45) * (1.0 - k * 0.52);
        float dist = length(vec2(u - pu, vp - pvp));
        if (dist < rad + 0.35) {
            int cidx = int(clamp(floor(6.2 - pow(k, 0.72) * 3.6), 2.0, 6.0));
            vec3 pcol = jet_ramp(max(1, cidx - 2));
            if (dist < rad * 0.72) pcol = jet_ramp(cidx);
            if (cidx >= 5 && dist < rad * 0.38) pcol = jet_ramp(7);
            color_buf = pcol;
        }
        // Individual soft electric-blue micro-glow around every surrounding plasma particle!
        if (dist < rad * 3.6 + 2.8) {
            float pg = pow(1.0 - dist / (rad * 3.6 + 2.8), 2.0);
            light_buf += vec3(0.24, 0.74, 1.00) * pg * (1.0 - k) * 0.36;
        }
    }

    // 5. HIGH-SPEED RAZOR-THIN 1px ELECTRIC CYAN-BLUE ION SPARKS STREAKING AROUND & AFT OF THE JET (18 needles!)
    for (int i = 0; i < 18; i++) {
        float fi = float(i);
        float life = 0.17 + hash11(fi * 6.7 + seed_off + 90.0) * 0.21;
        float age = mod(t - hash11(fi * 14.3 + seed_off + 90.0) * life, life);
        float k = 1.0 - age / life;
        float side = (mod(fi, 2.0) < 0.5) ? -1.0 : 1.0;
        float u0 = 4.0 + hash11(fi * 2.9 + seed_off + 90.0) * (L * 0.62);
        float v_par = 195.0 + hash11(fi * 8.1 + seed_off + 90.0) * 135.0;
        float v_lat = side * (18.0 + hash11(fi * 15.7 + seed_off + 90.0) * 48.0);
        float su = u0 + v_par * age;
        float svp = side * (3.6 + hash11(fi * 19.9 + seed_off + 90.0) * 5.8) + v_lat * age;
        float slen = mix(2.8, 7.8, k);
        if (u >= su - slen && u <= su + 0.5 && abs(vp - svp) < 0.66) {
            bool is_head = (u > su - slen * 0.36);
            int sidx = (k > 0.55) ? (is_head ? 7 : 4) : ((k > 0.25) ? (is_head ? 5 : 3) : 2);
            color_buf = jet_ramp(sidx);
            light_buf += jet_ramp(sidx) * 0.34 * k;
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
