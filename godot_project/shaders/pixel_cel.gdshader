shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Hue-shifted quantized cel-pixel shader (works cleanly in GL Compatibility & Forward+)
uniform vec3 base_color : source_color = vec3(0.86, 0.90, 0.95);
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy : hint_range(0.0, 6.0) = 0.0;
uniform bool use_cel_ramp = true;
uniform float cel_steps : hint_range(2.0, 8.0) = 4.0;
uniform vec3 shadow_tint : source_color = vec3(0.18, 0.16, 0.34);
uniform vec3 highlight_tint : source_color = vec3(1.00, 0.94, 0.80);

void fragment() {
    ALBEDO = base_color;
    EMISSION = emission_color * emission_energy;
    ROUGHNESS = 0.85;
    METALLIC = 0.0;
}

void light() {
    float ndl = dot(NORMAL, LIGHT);
    if (!use_cel_ramp) {
        // Raw smooth 3D shading (muddy gradients + blurry pixel ramps)
        float diff = max(ndl, 0.0) * ATTENUATION;
        DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * diff;
    } else {
        // Crisp 4-tier hue-shifted pixel art shading ramp
        float raw = clamp(ndl * 0.5 + 0.5, 0.0, 1.0) * ATTENUATION;
        float q = floor(raw * cel_steps + 0.15) / cel_steps;
        vec3 shaded;
        if (q < 0.28) {
            shaded = mix(ALBEDO * shadow_tint * 1.45, ALBEDO * 0.52, q / 0.28);
        } else if (q < 0.62) {
            shaded = ALBEDO * mix(0.68, 0.96, (q - 0.28) / 0.34);
        } else {
            shaded = mix(ALBEDO, ALBEDO * highlight_tint * 1.18, (q - 0.62) / 0.38);
        }
        // Keep emission zones vivid
        DIFFUSE_LIGHT += shaded * LIGHT_COLOR * 0.92;
    }
}
