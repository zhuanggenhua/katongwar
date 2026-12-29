shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec2 cells = vec2(4.,3.);
uniform float active = 0.;
uniform float hover = 0.;
uniform float inactive = 0.;
uniform float soldiers = 1.;

// 每个编队占一块草坪。分格让人数可以按行清点，金色只用于整队选中。
void fragment(){
    vec2 g=UV*cells;
    vec2 k=floor(g);
    vec2 f=fract(g);
    vec2 border=min(f,1.-f)/max(fwidth(g),vec2(.0001));
    float edge=min(border.x,border.y);
    vec3 a=mix(vec3(.52,.77,.42),vec3(.58,.81,.46),mod(k.x+k.y,2.));
    a=mix(a,vec3(.67,.94,.70),hover*.42);
    a=mix(a,mix(vec3(1.,.72,.13),vec3(1.,.84,.24),mod(k.x+k.y,2.)),active);
    a*=.90+.1*UV.y+.05*(1.-UV.x);
    a*=mix(.96,1.,smoothstep(.0,1.,edge));
    vec2 rim=min(UV,1.-UV)/max(fwidth(UV),vec2(.0001));
    a=mix(mix(vec3(.87,1.,.65),vec3(1.,.97,.68),active),a,smoothstep(.9,2.6,min(rim.x,rim.y)));
    float row=clamp(k.y,0.,cells.y-1.);
    float count=ceil((row+1.)*soldiers/cells.y)-ceil(row*soldiers/cells.y);
    float dx=(cells.x-count)*.5;
    vec2 local=vec2(g.x-dx,f.y);
    float shadow=0.;
    if (local.x>=0. && local.x<count){
        vec2 p=vec2(fract(local.x)-.5,f.y-.51);
        shadow=.41*exp(-dot(p,p*vec2(9.,44.)));
    }
    ALBEDO=mix(a*(1.-shadow),vec3(.79,.83,.77),inactive*.76);
}
