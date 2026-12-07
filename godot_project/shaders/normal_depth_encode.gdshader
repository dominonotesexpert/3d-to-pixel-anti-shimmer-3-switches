shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always;

// Hull-Only Opaque Normal + Linear Depth Encoder (strictly excludes flames & alpha-cutout tail fin corners!)
uniform sampler2D side_tex_sharp : source_color, filter_nearest;
uniform bool is_tail_fin = false;

varying vec3 v_view_normal;
varying float v_linear_depth;

void vertex() {
    v_view_normal = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
    vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
    v_linear_depth = clamp((-vp.z - 6.0) / 22.0, 0.0, 1.0);
}

void fragment() {
    if (is_tail_fin && texture(side_tex_sharp, UV).a < 0.5) {
        discard;
    }
    vec3 n = normalize(v_view_normal);
    ALBEDO = vec3(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, v_linear_depth);
    ALPHA = 1.0;
}
