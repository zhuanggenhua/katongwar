shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D impression : source_color, filter_linear, repeat_disable;
uniform float leaf;
uniform float lift;
uniform float illumination = 1.0;

float grain(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * .1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}
float wash(vec2 uv){
    vec2 cell = floor(uv);
    vec2 f = smoothstep(0.,1.,fract(uv));
    return mix(mix(grain(cell),grain(cell+vec2(1,0)),f.x),
            mix(grain(cell+vec2(0,1)),grain(cell+vec2(1,1)),f.x),f.y);
}

void fragment() {
    vec2 p = UV*vec2(9.,12.)+leaf*25.42;
    float coarse = wash(p*1.72)*.45 + wash(p*4.35)*.35 + wash(p*11.)*.20;
    float fine = grain(floor(p*65.));
    vec2 side = min(UV,1.-UV);
    float edge = min(side.x*.75,side.y);
    float wear = smoothstep(.00,.08,edge+coarse*.048-.029);
    float fold = fract((UV.y+.003*coarse+.004*UV.x)*3.);
    float val = .96+coarse*.095+(fine-.5)*.055-.13*(1.-wear);
    val += .028*(1.-smoothstep(.0,.024,fold))-.05*smoothstep(.976,1.,fold);
    val -= .042*sin(UV.x*15.+UV.y*3.)*UV.y;
    val -= .15*smoothstep(.94,1.,UV.y)*cos(UV.x*5.);
    float spot = length((UV-vec2(.51,.053))*vec2(1.,1.35));
    if (leaf<2.0) {val -= .35*(1.-smoothstep(.034,.079,spot))*(1.-lift);}
    vec3 paper=mix(vec3(.85,.54,.30),vec3(1.,.888,.665),.47+.5*wear);
    // 视口印面没有 mip 层，斜看柜面或从大厅远看时按像素足迹收拢墨线。
    vec2 dx=dFdx(UV);
    vec2 dy=dFdy(UV);
    float footprint=max(length(dx),length(dy))*1000.;
    vec3 type=texture(impression,UV).rgb;
    if (footprint>1.45) {
        for (int y=-1; y<=1; y++){
            for (int x=-1; x<=1; x++){
                if (x!=0 || y!=0) type+=texture(impression,UV+(dx*float(x)+dy*float(y))*.33).rgb;
            }
        }
        type/=9.;
    }
    if (UV.y>.237 && UV.y<.512 && leaf<2. && UV.x>.088 && UV.x<.912) {
        float light = dot(type,vec3(.3,.56,.14));
        float hatch = .10*smoothstep(.68,.74,fract((UV.x-UV.y*1.32)*95.+coarse*.43));
        vec3 ink = leaf<.5 ? vec3(.08,.26,.26) : vec3(.42,.195,.13);
        vec3 tint = mix(ink,vec3(1.),smoothstep(.19,1.,light));
        type = mix(vec3(.18,.11,.1),tint-hatch*(1.-smoothstep(.79,1.,light)),smoothstep(.08,.31,light));
    }
    float rim=1.-smoothstep(.0,.045,edge+.022*(coarse-.5));
    vec3 warm=mix(vec3(1.),vec3(.87,.70,.54),rim*.45);
    ALBEDO = mix(type,vec3(1.),fine*.032)*paper*val*illumination*warm;
}
