shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled;
varying vec2 site;
uniform vec4 service_yard;
uniform float rear_wall;

void vertex() {site=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
float hashv(vec2 q){return fract(sin(dot(q,vec2(111.1,325.7)))*4231.9);}
float patch(vec2 q){
    vec2 f=smoothstep(vec2(0.),vec2(1.),fract(q)),k=floor(q);
    return mix(mix(hashv(k),hashv(k+vec2(1.,0.)),f.x),mix(hashv(k+vec2(0.,1.)),hashv(k+1.),f.x),f.y);
}
void fragment(){
    vec2 p=site;
    float radial=length((p-vec2(0,5))/vec2(47,39));
    float lane=abs(length((p-vec2(0.,6.))*vec2(.88,1.))-20.);
    float road=min(max(abs(p.x)-3.65,-p.y-18.),lane-1.75);
    float bridge=min(min(abs(p.y-6.),abs(p.y+14.)),abs(p.y-26.));
    if(radial<.99){
        road=min(road,bridge-2.06);
        vec2 dock=service_yard.xy;
        vec2 corner=service_yard.zy;
        vec2 street=service_yard.zw;
        float loading=max(abs(p.x-dock.x)-1.25,max(dock.y-p.y,p.y-rear_wall));
        float lane_east=length(p-clamp(p,dock,corner))-.94;
        float link=length(p-clamp(p,corner,street))-.94;
        road=min(road,min(loading,min(lane_east,link)));
        road=min(road,abs(abs(p.x-22.)-5.12)-1.89);
        road=min(road,abs(p.x+21.)-1.48);
        road=min(road,abs(p.x-31.)-1.9);
        if(p.x<-18.) road=min(road,abs(p.y-19.)-1.8);
        if(p.x<-18. && p.y>1.8 && p.y<9.) road=min(abs(p.x+27.)-1.65,abs(p.x+21.)-1.48);
        if(p.x>26. && p.y<12. && p.y>0.) road=min(road,abs(p.x-32.)-4.8);
    }
    float plaza=max(abs(p.x)-16.8,abs(p.y-5.7)-6.4);
    float noise=patch(p*.58);
    float grit=patch(p*4.);
    float lawn=patch(p*.128+noise*.36);
    vec3 meadow=mix(vec3(.24,.51,.27),vec3(.59,.724,.324),.27+smoothstep(.18,.85,lawn)*.65);
    meadow*=.96+grit*.06+step(.64,noise)*.052;
    float stones=1.-smoothstep(-.06,.22,min(road,plaza)+.19*(noise-.5));
    vec2 q=p*vec2(.91,1.46);
    q.x+=.5*mod(floor(q.y),2.);
    vec2 dist=abs(fract(q)-.5);
    float mortar=smoothstep(.461,.50,max(dist.x,dist.y));
    vec3 tile=mix(vec3(.88,.749,.584),vec3(.8,.668,.565),hashv(floor(q)));
    if(abs(p.x-22.)<7.0 || p.y< -11.)tile=mix(tile,vec3(.65,.65,.69),.54);
    if(plaza<0.)tile=mix(tile,vec3(.86,.735,.67),.61);
    tile*=1.-.14*mortar;
    if(abs(road+.24)<.11&&plaza>.1) tile*=1.14;
    if(abs(p.x)<4.&&p.y>38.) stones=1.;
    ALBEDO=mix(meadow,tile,stones);
    EMISSION=ALBEDO*vec3(.52,.535,.651);
}
void light(){DIFFUSE_LIGHT+=vec3(.409,.373,.275)*smoothstep(.08,.96,ATTENUATION);}
