shader_type spatial;
render_mode unshaded;
void fragment(){
    float x = UV.x;
    float y = UV.y * 108.0;
    float chop = sin(x*43.0+y*7.3+TIME*1.8) + sin(x*19.0-y*3.6+TIME);
    float shore = min(x,1.0-x);
    vec3 c = mix(vec3(.08,.46,.57),vec3(.13,.70,.72),smoothstep(.01,.25,shore));
    c+=vec3(.2,.23,.18)*smoothstep(1.73,1.87,chop);
    c+=vec3(.28,.28,.18)*(1.0-smoothstep(.0,.058,shore+chop*.008));
    ALBEDO=c;
}
