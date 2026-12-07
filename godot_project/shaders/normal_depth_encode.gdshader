shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always;

// Opaque Normal + Depth encoder (ZERO alpha-blending X-ray bug!):
// R = view_normal.x * 0.5 + 0.5
// G = view_normal.y * 0.5 + 0.5
// B = normalized linear depth in [0.02, 1.0]
// A = 1.0 (solid geometry; sky background stays A = 0.0 via transparent_bg)
uniform float near_plane = 0.5;
uniform float far_plane = 45.0;

varying vec3 v_view_normal;
varying float v_linear_depth;

void vertex() {
    v_view_normal = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
    vec4 view_pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
    v_linear_depth = clamp((-view_pos.z - near_plane) / (far_plane - near_plane), 0.02, 1.0);
}

void fragment() {
    vec3 n = normalize(v_view_normal);
    ALBEDO = vec3(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, v_linear_depth);
    ALPHA = 1.0;
}
