shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never;
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 shell;
uniform float amount = 0.;
void vertex(){ POSITION=vec4(VERTEX.xy,1.,1.); }
void fragment(){
    float z=textureLod(depth_map,SCREEN_UV,0.).r;
    #if CURRENT_RENDERER == RENDERER_COMPATIBILITY
        z=z*2.-1.;
    #endif
    vec4 w=INV_VIEW_MATRIX*INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,z,1.);
    vec2 p=w.xz/w.w;
    vec2 edge=max(shell.xy-p,p-shell.zw);
    float yard=max(edge.x,edge.y);
    float shade=smoothstep(.09,1.02,yard);
    ALBEDO=vec3(.054,.043,.109);
    ALPHA=amount*shade;
}
