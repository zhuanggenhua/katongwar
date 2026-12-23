shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, blend_add;
uniform bool steam;
void vertex(){
    MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment(){
    vec2 q=UV*2.-1.;
    if(steam){
        float h=1.-UV.y;
        float t=TIME*3.-h*5.;
        float x=q.x+(.17+h*.29)*sin(t);
        float swirl=exp(-28.*x*x)+.7*exp(-44.*pow(abs(x-.4+.2*sin(t*1.42)),2.));
        ALPHA=.34*swirl*smoothstep(.0,.17,h)*(1.-smoothstep(.18,1.,h));
        ALBEDO=vec3(.93,.81,.65);
    }else{
        float radius=dot(q,q);
        ALBEDO=vec3(1.,.45,.084);
        ALPHA=(.62+.036*sin(TIME*6.))*(1.-smoothstep(.0,1.,radius))/(1.+radius*5.);
    }
}
