shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never;
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D armor : source_color, filter_linear, repeat_disable;

uniform bool highlight = true;
// Only mark the portion hidden behind opaque scenery. Use the actual pose and atlas UVs.
void fragment() {
    if (!highlight) discard;
    float z = textureLod(depth_map, SCREEN_UV, 0.0).r;
    #if CURRENT_RENDERER == RENDERER_COMPATIBILITY
    z = z * 2.0 - 1.0;
    #endif
    float front = 1.0 / (INV_PROJECTION_MATRIX[2].w*z + INV_PROJECTION_MATRIX[3].w);
    if (-VERTEX.z - front < 0.24 || texture(armor, UV).a * COLOR.a < 0.4) discard;
    ALBEDO = vec3(1.0, 0.69, 0.18);
    ALPHA = 0.63;
}
