shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

// Crisp 16-bit Arcade Supersonic Plasma Jet Shader (hot white core -> vivid amber/orange jet -> Bayer pixel sparks)
// Uses local VERTEX.y directly (100% UV-independent): -jet_len/2 = nozzle base (heat=1.0), +jet_len/2 = razor tip (heat=0.0)!
uniform float time_sec = 0.0;
uniform float jet_len = 1.65;
uniform vec3 core_col : source_color = vec3(1.0, 0.98, 0.84);
uniform vec3 mid_col : source_color = vec3(1.0, 0.66, 0.16);
uniform vec3 tip_col : source_color = vec3(0.98, 0.28, 0.08);
uniform float intensity = 1.0;

varying float v_heat;

float bayer4(vec2 p) {
    int x = int(mod(floor(p.x), 4.0));
    int y = int(mod(floor(p.y), 4.0));
    int m[16] = int[](0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5);
    return (float(m[y * 4 + x]) + 0.5) / 16.0;
}

void vertex() {
    // CylinderMesh local Y spans [-jet_len/2, +jet_len/2]; rotated +90 deg X puts -Y inside nozzle & +Y at aft tip!
    v_heat = clamp(0.5 - VERTEX.y / max(0.1, jet_len), 0.0, 1.0);
}

void fragment() {
    float wave = 0.5 + 0.5 * sin(v_heat * 18.0 + time_sec * 42.0);
    float energy = clamp(v_heat * 1.12 + wave * 0.14 - 0.06, 0.0, 1.0);

    // Crisp 4x4 pixel Bayer dither taper near the tip so flame dissolves into sharp arcade pixels!
    if (energy < bayer4(FRAGCOORD.xy) * 0.72) {
        discard;
    }

    vec3 col = tip_col;
    if (energy > 0.36) col = mid_col;
    if (energy > 0.68) col = core_col;

    ALBEDO = col * intensity;
    ALPHA = 1.0;
}
