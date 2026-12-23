shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled;
varying vec3 w;
uniform vec3 accent;
uniform bool fire;
float pool(vec3 p,float r){
    vec3 q=(w-p)/r;
    return 1.0-smoothstep(.01,1.,dot(q,q));
}
void vertex(){w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
    float lamps=pool(vec3(0.,2.,-3.),4.9)*.55+pool(vec3(-5.,1.8,3.6),3.9)*.59+pool(vec3(5.,1.8,3.6),3.9)*.57;
    lamps+=pool(vec3(-7.,2.,-5.),3.8)*.42+pool(vec3(6.7,1.,-4.7),5.)*(fire?.98+.095*sin(TIME*5.):.48);
    float gold=step(.966,COLOR.r)*(1.-step(.66,COLOR.b));
    float inside=1.-smoothstep(9.25,11.,abs(w.x));
    ALBEDO=COLOR.rgb;
    EMISSION=ALBEDO*(vec3(.41,.37,.44)+lamps*vec3(.55,.32,.145)+gold*vec3(.49,.38,.2)+accent*.1)*mix(.72,1.,inside);
}
void light(){
    float ndl=dot(NORMAL,LIGHT);
    DIFFUSE_LIGHT+=vec3(.29,.24,.19)*smoothstep(.01,.13,ndl)*mix(.12,1.,ATTENUATION);
}
