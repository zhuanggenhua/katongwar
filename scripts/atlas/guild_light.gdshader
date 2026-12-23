shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled;
uniform vec2 bar;
uniform vec3 registry_windows;
uniform bool following;
uniform vec3 walker;
uniform vec3 hall_lamp;
uniform vec2 hearth;
uniform vec2 council;
uniform vec2 office;
uniform vec2 cash_room;
uniform vec2 office_files;
uniform float corridor;
uniform float deck_y;
uniform vec2 table_span;
uniform vec2 desk_span;
uniform vec2 bar_span;
uniform vec2 west_glass;
uniform vec2 pantry_glass;
uniform vec4 items[24];
uniform int item_count;
uniform vec2 far_post;
uniform vec3 lamps[8];
uniform float rear;
uniform float pendant_y;
uniform vec2 waiting;
uniform vec2 feast;
uniform vec2 reception;
uniform float axis;
uniform vec2 common_table;
uniform vec2 near_post;
uniform float west;
uniform float front;
uniform float sill;
uniform float spring;
uniform float pane_radius;
uniform float floor_y;
uniform vec3 windows;
varying vec3 w;

varying vec3 surface;
void vertex() {
    w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    surface=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}

// 木件在顶点色 A 内标明 X/Y/Z 顺纹方向，普通材质保持不透明的默认值。
float timber(vec3 point, vec3 pixel, float grain) {
    vec3 p=grain<.325 ? point.xyz : (grain<.575 ? point.yzx : point.zxy);
    vec3 footprint=grain<.325 ? pixel.xyz : (grain<.575 ? pixel.yzx : pixel.zxy);
    float fade=1.-smoothstep(.018,.074,footprint.y+footprint.z);
    float across=p.y*.83+p.z;
    float bend=sin(2.47*p.x+.77*across)+.57*sin(4.46*p.x-3.25*across);
    float phase=across*35.+bend*.94+1.95*sin(across*10.8+p.y*1.8);
    float broad=sin(phase*.51+.42*sin(phase*.22));
    float fleck=1.-smoothstep(.02,.29,abs(sin(phase+1.38*sin(phase*.77))));
    float fine=1.-smoothstep(.004,.023,footprint.y+footprint.z);
    return .935+.056*broad*fade+(.047*sin(phase)-.118*fleck)*fine;
}

// 杯盘与木板之间的短阴影。中心和半径由摆放餐具的代码同步。
float table_contact(){
    float shade=0.;
    for(int i=0;i<item_count;i++){
        vec2 offset=(w.xz-items[i].xy+vec2(.038,-.022))*items[i].zw;
        shade=max(shade,1.-smoothstep(.36,1.64,dot(offset,offset)));
    }
    return 1.-.44*shade;
}

float table_light(vec2 center,float up){
    vec3 q=(w-vec3(center.x,floor_y+1.04,center.y))*vec3(.36,.65,.47);
    return (1.-smoothstep(.04,1.26,dot(q,q)))*(.58+.42*up);
}

float pane(vec2 glass, float z){
    float radius=.5*glass.y;
    float distance_to_center=abs(z-glass.x);
    return (1.-smoothstep(radius-.21,radius+.02,distance_to_center))*(.4+.6*smoothstep(.023,.11,distance_to_center));
}

float light_pool(vec3 center,float radius) {
    vec3 q=(w-center)/radius;
    return 1.-smoothstep(.0,1.,dot(q,q));
}
float footing(vec2 c,vec2 span){
    vec2 q=max(abs(w.xz-c)-span,vec2(0.));
    return 1.-smoothstep(.0,.52,length(q));
}
float leaded_light(float z,float window_z){
    float d=abs(z-window_z);
    return (1.-smoothstep(pane_radius-.19,pane_radius-.07,d))*(.38+.62*smoothstep(.02,.078,d));
}
void fragment(){
    // 在镜头与人物之间给近处梁柱让出视线。远墙、屋架和地面不参与。
    if(following && w.y>floor_y+.22){
        vec3 sight=walker-CAMERA_POSITION_WORLD;
        vec3 to_pixel=w-CAMERA_POSITION_WORLD;
        float t=dot(to_pixel,sight)/max(.001,dot(sight,sight));
        if(length(to_pixel)<.78 || (t>0. && t<.83 && length(to_pixel-sight*t)<.36+.23*t)) discard;
    }
    vec3 pixel=fwidth(w);
    vec3 normal=normalize(surface);
    float up=max(normal.y,0.);
    float brass=0.;
    for(int i=0;i<8;i++){
        vec3 ray=lamps[i]-w;
        float facing=max(0.,dot(normal,ray)*inversesqrt(max(.001,dot(ray,ray))));
        brass+=light_pool(lamps[i],i<4?3.07:2.94)*(.39+.52*facing);
    }
    float dist=w.x-west;
    float proximity=min(min(dist,2.*axis-west-w.x),min(w.z-rear,front-w.z));
    // 东墙是餐厅三连窗和厨房小窗，西墙仅一扇落在公共大厅。
    float east_dist=max(0.,2.*axis-west-w.x);
    float z=w.z-.42*east_dist;
    float aperture=leaded_light(z,windows.x)+leaded_light(z,windows.y)+leaded_light(z,windows.z);
    float fall=east_dist*.61+w.y-floor_y;
    float streak=aperture*smoothstep(sill,sill+.23,fall)*(1.-smoothstep(spring,spring+pane_radius,fall));
    streak*=.36+.64*smoothstep(.02,.21,abs(fall-.5*(sill+spring)));
    float kitchen=pane(pantry_glass,z)*smoothstep(.92,1.19,fall)*(1.-smoothstep(2.54,3.13,fall));
    float west_pane=pane(west_glass,w.z+.46*dist);
    float west_fall=dist*.58+w.y-floor_y;
    float west_ray=west_pane*smoothstep(sill,sill+.21,west_fall)*(1.-smoothstep(spring,spring+.7,west_fall));
    float entrance=(1.-smoothstep(.74,1.07,abs(w.x-axis+.24*(w.z-front))))*smoothstep(-3.64,-.05,w.z-front);
    entrance*=1.-smoothstep(floor_y+.04,floor_y+.23,w.y);
    float window_bounce=(1.-smoothstep(.0,5.,max(.0,dist)))*(1.-smoothstep(1.1,4.,abs(w.z-west_glass.x)));
    float east_window=(1.-smoothstep(.05,5.6,east_dist))*smoothstep(min(windows.x,windows.z)-1.64,min(windows.x,windows.z)+.61,w.z);
    vec3 daylight=vec3(.22,.31,.38)*west_ray+vec3(.35,.42,.49)*entrance+vec3(.12,.18,.22)*window_bounce;
    daylight+=vec3(.16,.265,.32)*east_window;
    daylight+=vec3(.27,.39,.43)*(streak+.82*kitchen)*(.31+.69*max(up,normal.x));
    float rear_run=max(0.,w.z-rear);
    float ref_x=w.x+.13*rear_run;
    vec3 offsets=abs(vec3(ref_x)-registry_windows);
    float mullion=min(min(offsets.x,offsets.y),offsets.z);
    float beam=1.-smoothstep(.33,.6,mullion);
    float fall_y=w.y-floor_y+rear_run*.86;
    float light=beam*smoothstep(4.95,5.29,fall_y)*(1.-smoothstep(6.01,6.44,fall_y));
    daylight+=vec3(.24,.34,.4)*(light+.66*light_pool(vec3(registry_windows.y,6.,rear),4.));
    vec3 col=COLOR.rgb;
    if(COLOR.a<.82) {
        col*=timber(w,pixel,COLOR.a)*vec3(.98,1.04,1.11);
    }
    float lamp_glass=step(.99,col.r)*step(.82,col.g)*(1.-step(.72,col.b));
    float window_glass=step(.665,col.b)*step(.18,col.b-col.r)*step(.09,col.g-col.r);
    float floor_mask=1.-smoothstep(floor_y+.07,floor_y+.19,w.y);
    float contact=max(footing(feast,table_span),footing(common_table,table_span));
    contact=max(contact,max(footing(waiting,vec2(1.64,.43)),footing(reception,desk_span)));
    vec2 piers=abs(w.xz-.5*(near_post+far_post))-.5*abs(near_post-far_post);
    contact=max(contact,1.-smoothstep(.26,1.05,length(piers)));
    float occlusion=1.-floor_mask*min(.72,.55*contact+.51*(1.-smoothstep(.0,1.29,proximity)));
    float ground=smoothstep(floor_y,floor_y+.86,w.y);
    occlusion*=mix(.6,1.,ground)*(1.-floor_mask)+floor_mask;
    float metal=step(.925,col.r)*(1.-step(.64,col.b));
    // 桌面光斑沿吊灯中心向下投射，灯池之间保留冷调暗部。
    float task=table_light(feast,up)+table_light(common_table,up);
    float hanging=light_pool(vec3(feast.x,pendant_y,feast.y),3.13)+light_pool(vec3(common_table.x,pendant_y,common_table.y),3.13);
    float bounce=light_pool(vec3(reception.x,2.2,reception.y-.26),4.09);
    float center=light_pool(vec3(hall_lamp.x,2.8,hall_lamp.z),3.63);
    vec3 warm=vec3(.91,.545,.23)*(brass+.65*hanging)+vec3(.80,.52,.24)*(.96*task+.65*bounce);
    vec3 ambient=vec3(.185,.187,.236)+vec3(.115,.145,.174)*smoothstep(0.,3.4,proximity);
    ambient+=vec3(.19,.19,.16)*center;
    ambient+=vec3(.14,.095,.1)*(1.-floor_mask)*smoothstep(4.,7.,w.y);
    warm+=vec3(.43,.24,.11)*light_pool(hall_lamp,4.1);
    float fire=light_pool(vec3(hearth.x,floor_y+1.13,hearth.y+.30),3.3);
    float flicker=.975+.021*sin(TIME*4.79)+.014*sin(TIME*7.21);
    warm+=vec3(1.18,.593,.21)*fire*flicker;
    float tavern=light_pool(vec3(bar.x,floor_y+1.55,bar.y),3.34)*(.76+.24*up);
    float candles=light_pool(vec3(council.x,deck_y+1.34,council.y),2.72)
        +light_pool(vec3(office.x,deck_y+1.34,office.y),2.58);
    warm+=vec3(.79,.46,.21)*(tavern+.95*candles);
    // 台沿在吊灯下透出蜂蜜色，酒柜后壁保留火光。坐凳和食物受少量反弹光。
    float honey=light_pool(vec3(bar.x-.67,floor_y+1.89,bar.y-.7),2.47);
    float edge=light_pool(vec3(bar.x+1.23,floor_y+1.46,bar.y+.37),1.52);
    warm+=vec3(.24,.13,.035)*(task+.87*honey+.65*edge);
    float deck_mask=1.-smoothstep(.016,.095,abs(w.y-deck_y));
    float seats=max(footing(council,vec2(.97,.46)),footing(office,vec2(.97,.46)));
    occlusion*=1.-.44*max(deck_mask*seats,floor_mask*footing(bar,bar_span));
    float skylight=light_pool(vec3(council.x,deck_y+1.85,rear+.55),4.1)+light_pool(vec3(office.x,deck_y+1.85,rear+.55),4.1);
    daylight+=vec3(.19,.32,.46)*skylight;
    float office_light=light_pool(vec3(cash_room.x,deck_y+1.25,cash_room.y),3.50)
        +light_pool(vec3(office_files.x,deck_y+1.45,office_files.y),4.30);
    float landing=1.0-smoothstep(.48,2.42,abs(w.z-corridor));
    float sconces=1.0-smoothstep(.08,2.90,abs(mod(w.x-west+1.52,5.30)-2.65));
    float office_mask=smoothstep(deck_y-.14,deck_y+.10,w.y)*(1.0-smoothstep(corridor+.9,corridor+1.68,w.z));
    ambient+=office_mask*(vec3(.25,.29,.32)*landing+vec3(.15,.18,.21)*office_light);
    warm+=vec3(.69,.43,.19)*(office_light*.74+sconces*landing*office_mask);
    warm+=vec3(.43,.24,.11)*light_pool(vec3(west+8.4,floor_y+1.6,rear+6.3),2.6);
    float h=w.y-floor_y;
    if(h>1.05 && h<1.15 && up>.9 && w.x>axis+3.){
        occlusion*=table_contact();
    }
    float upstairs=smoothstep(deck_y-.06,deck_y+.04,w.y);
    float wall_side=1.-abs(normal.y);
    // 吊灯在桌面聚光，桌板背面和屋梁底保持暗部，侧壁靠窗口透出冷调。
    vec3 dye=col*(ambient+warm*(1.-.27*max(-normal.y,0.))+daylight+metal*vec3(.27,.175,.077));
    dye*=1.-.06*wall_side*(1.-upstairs);
    if (COLOR.a<.82 && w.x>axis+3. && h>.34 && h<1.16) {
        float polish=(task+.76*tavern)*(.26+.74*up);
        dye+=vec3(.093,.048,.012)*polish;
    }
    ALBEDO=col*.72*occlusion;
    EMISSION=(dye-.70*max(dye-vec3(.68),vec3(.0)))*occlusion;
    EMISSION+=vec3(.41,.255,.131)*lamp_glass+vec3(.192,.279,.331)*window_glass;
}
void light(){
    float ndl=dot(NORMAL,LIGHT);
    DIFFUSE_LIGHT+=vec3(.155,.162,.19)*smoothstep(.055,.235,ndl)*mix(.28,1.,ATTENUATION);
}
