shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;
#include "res://scripts/march_light.gdshaderinc"
uniform sampler2D meadow : source_color, filter_linear, repeat_disable;
uniform sampler2D dirt : source_color, filter_linear, repeat_enable;
uniform vec2 crossing;
uniform float ridge_z;
uniform vec2 siege_track;
uniform vec4 gun_sites;
uniform float rail;
uniform float half_gate;
uniform float road_half;
uniform vec4 town_axes;
uniform vec4 town_courts;
uniform float town_front_end;
uniform vec3 tower;
uniform vec3 battery;
uniform vec2 flank;
uniform float grille_x;
uniform sampler2D footprints : filter_linear, repeat_disable;
uniform sampler2D canopy : filter_linear, repeat_disable;
uniform vec4 shade_bounds;
varying vec3 grade;
varying vec2 world;
varying float height;

float hash(vec2 p) {
	vec3 a=fract(p.xyx*vec3(.11369,.13137,.1099));
	a+=dot(a,a.yzx+19.19);
	return fract((a.x+a.y)*a.z);
}
float noise(vec2 p){
	vec2 cell=floor(p);
	vec2 u=smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(cell),hash(cell+vec2(1,0)),u.x),mix(hash(cell+vec2(0,1)),hash(cell+vec2(1)),u.x),u.y);
}
float block_distance(vec2 pt,vec2 half_size) {
	vec2 d=abs(pt)-half_size;
	return max(d.x,d.y);
}

// Local town coordinates point east and towards the gate. Roads share the same clear width.
float street_distance(vec2 uv) {
	vec2 side=vec2(abs(uv.x)-town_axes.w,uv.y);
	float end=town_courts.w;
	float cross_v=min(min(abs(uv.y),abs(uv.y-town_axes.y)),abs(uv.y-town_axes.z));
	float cross_street=max(abs(uv.x)-end,cross_v-road_half);
	cross_street=min(cross_street,max(abs(uv.x)-town_front_end,abs(uv.y-town_axes.y)-road_half));
	float turn=block_distance(vec2(side.x,cross_v),vec2(town_courts.z));
	float bypass=max(abs(side.x)-road_half,max(town_axes.z-uv.y,uv.y-town_axes.y));
	float avenue=max(abs(uv.x)-road_half,max(-uv.y,uv.y-town_courts.x-town_courts.y));
	return min(min(turn,cross_street),min(bypass,avenue));
}

float court_distance(vec2 uv) {
	vec2 gate=uv-vec2(0.,town_courts.x);
	return min(block_distance(uv,vec2(town_courts.y)),block_distance(gate,vec2(town_courts.y)));
}

// Small stone and brass inlay. It marks the square without occupying the march route.
vec3 inlay(vec3 base,vec2 p,float size) {
	float r=length(p);
	float aa=max(.018,fwidth(r));
	if(r>size+.1+aa) {
		return base;
	}
	float ring=1.-smoothstep(.07,.07+aa,abs(r-size));
	float inner=1.-smoothstep(.033,.033+aa,abs(r-size+.31));
	float angle=atan(p.y,p.x+.00001);
	float ray=abs(mod(angle+.392699,.785398)-.392699);
	float spoke=r*(cos(ray)+3.6*sin(ray));
	float rose=1.-smoothstep(size-.56,size-.56+aa,spoke);
	float hub=1.-smoothstep(.31,.31+aa,r);
	vec3 slate=mix(vec3(.57,.54,.56),vec3(.70,.57,.40),step(0.,sin(angle*8.)));
	base=mix(base,slate,.78*max(rose,ring));
	return mix(base,vec3(.88,.67,.33),.91*max(hub,inner));
}

void vertex(){
	height=VERTEX.y;
	grade=NORMAL;
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment(){
	vec2 p=world;
	float x=p.x;
	float z=p.y;
	float field=noise(p*.15);
	float drift=noise(p*.46);
	float sun=noise(p*.085);
	vec2 tile=fract((p+vec2(drift,field))/5.);
	vec3 original=texture(meadow,(vec2(4,3)+0.01+tile*0.98)*0.125).rgb;
	// Broad patches follow the valley, then break into small clipped tufts.
	float shelf=UV.x;
	float bar=UV.y;
	float rise=smoothstep(.28,4.5,height);
	float mottling=noise(p*1.2);
	float grain=noise(p*4.6);
	vec2 flow=p+vec2(3.*field+1.2*drift,3.*sun+1.4*field);
	float pasture=smoothstep(7.,20.,x)*smoothstep(1.3,5.,shelf);
	float patchwork=noise(vec2(flow.x*.064+flow.y*.029,flow.y*.114-flow.x*.038));
	float tone=.51*patchwork+.31*sun+.18*field+.038*(mottling-.5);
	float gold=smoothstep(.573,.595,tone+.072*rise);
	float cool=1.-smoothstep(.377,.406,tone);
	vec3 turf=mix(vec3(.29,.615,.265),vec3(.63,.804,.224),tone);
	turf=mix(turf,vec3(.25,.568,.285),cool*.59);
	turf=mix(turf,vec3(.712,.829,.274),gold*.72);
	turf+=.055*step(.695,mottling)*smoothstep(.58,.65,drift);
	vec3 grass=mix(vec3(.28,.64,.26),vec3(.61,.81,.21),sun);
	grass+=(smoothstep(.48,.495,sun*.68+field*.32)-.5)*vec3(.092,.067,.014)+.028*(drift-.5);
	grass=mix(grass,turf,pasture);
	grass=mix(grass,original,.115);
	grass+=pasture*(.043*(grain-.5)+.034*(mottling-.5));
	grass=mix(grass,vec3(.74,.846,.296),rise*.39);
	vec3 n=normalize(grade);
	// Colour the two sides of a gentle slope even within one toon light band.
	float aspect=dot(n.xz,vec2(.57,.82));
	grass+=pasture*clamp(aspect,-.44,.44)*vec3(.26,.17,.013);
	float edge=shelf+(mottling-.5)*.82+(grain-.5)*.34;
	float wet=1.-smoothstep(.25,3.4,edge);
	grass=mix(grass,vec3(.205,.54,.32),wet*(1.-bar)*.64);
	vec3 sand=mix(vec3(.70,.51,.345),vec3(.875,.729,.506),.5*field+.5*mottling);
	sand+=.084*step(.73,grain)-.067*step(grain,.24);
	float wash=bar*(1.1+1.24*drift)-.42;
	grass=mix(grass,vec3(.63,.718,.275),.64*bar*(1.-smoothstep(wash+.1,wash+1.4,edge)));
	grass=mix(grass,sand,smoothstep(.23,.62,bar)*(1.-smoothstep(wash-.12,wash+.11,edge)));
	vec2 shade_uv=(p-shade_bounds.xy)/shade_bounds.zw;
	float shade=texture(footprints,shade_uv).r;
	float fade=min(min(shade_uv.x,shade_uv.y),min(1.-shade_uv.x,1.-shade_uv.y));
	float inside=smoothstep(.0,.025,fade);
	shade*=inside;
	float crown=texture(canopy,shade_uv).r*inside;
	float moss=crown+.29*(drift-.5)+.23*(mottling-.5);
	float litter=smoothstep(.12,.63,crown)*smoothstep(.28,.52,drift);
	float verge=smoothstep(.15,.61,moss)*smoothstep(.9,2.6,shelf);
	float wood=smoothstep(.50,.92,moss)*verge;
	vec3 mulch=mix(vec3(.29,.455,.224),vec3(.512,.387,.196),smoothstep(.37,.63,field));
	mulch+=vec3(.15,.113,.032)*step(.754,grain)*step(.46,mottling);
	grass=mix(grass,vec3(.171,.467,.257)+.084*field,verge*.63);
	grass=mix(grass,mulch,wood*.74);
	// Windblown leaf patches reach past the dark centre of a crown.
	vec2 fleck_uv=(p+vec2(.43*mottling,.57*drift))*vec2(3.7,6.4);
	float leaf=step(.81,hash(floor(fleck_uv)))*(1.-smoothstep(.24,.36,length(fract(fleck_uv)-.5)));
	grass=mix(grass,mix(vec3(.76,.56,.24),vec3(.67,.77,.29),field),leaf*litter*.74);
	grass*=mix(vec3(1.),vec3(.61,.70,.79),shade);
	// The rock mesh covers the scarp. Keep its rounded end grassy.
	float rock_edge=smoothstep(.25,.59,1.-n.y)*smoothstep(4.,7.,shelf);
	grass=mix(grass,vec3(.435,.48,.205),rock_edge*.76);
	// Exposed dry turf along the rim. Worn grass marks the gentler west ascent.
	float ramp=abs(z-ridge_z+21.3-.74*sin(x*.34)+.60*(drift-.5));
	float worn=(1.-smoothstep(.65,2.85,ramp))*smoothstep(14.,25.,x)*(1.-smoothstep(31.,38.,x));
	grass=mix(grass,vec3(.76,.752,.349),worn*(.42+.17*mottling));
	float toe=abs(z-ridge_z+11.36-.75*sin(x*.47));
	float occlusion=(1.-smoothstep(.1,1.96,toe))*smoothstep(30.,34.,x)*(1.-smoothstep(43.,48.,x));
	grass*=1.-.26*occlusion*(1.-smoothstep(.15,.6,height));
	// 桥头的辙印分叉到左右阵后，接到梯车的轴线。拐弯处留草，不铺硬路。
	vec2 turn=vec2(crossing.x-10.,7.);
	vec2 inlet=vec2(x,abs(z-crossing.y))-turn;
	float bend_in=length(vec2(min(inlet.x,0.),inlet.y))-turn.y;
	vec2 elbow=vec2(x,abs(z))-vec2(turn.x-turn.y-10.,siege_track.x-10.);
	float bend_out=length(max(elbow,vec2(0.)))-10.;
	float trail=inlet.y<0.?bend_in:bend_out;
	// 轮迹在软土上断续显现，草地保留原有的色块和边缘。
	float churn=smoothstep(.35,.78,.51*field+.31*drift+.18*mottling);
	trail+=.88*sin(.14*z+.095*x)+.46*cos(.21*x-.14*z);
	float fork_dist=abs(trail+.54*(field-.5)+.13*sin(x*.6));
	float scuff=smoothstep(siege_track.y+11.,siege_track.y+22.,x)*(1.-smoothstep(turn.x-3.,turn.x,x));
	float wheel_wear=1.-smoothstep(.08,.44,abs(fork_dist-2.06));
	float soil=1.-smoothstep(1.4,4.2,fork_dist+.87*(drift-.5));
	grass=mix(grass,vec3(.77,.714,.376),soil*scuff*(.12+.40*churn));
	grass=mix(grass,vec3(.696,.514,.31),wheel_wear*scuff*(.08+.75*churn)*(.43+.65*grain));
	// 沿两条登墙线压出的双辙。只有车轮和队列踏足的部分露出土色。
	float flank_path=abs(z)-siege_track.x+smoothstep(siege_track.y,siege_track.y+14.,x)*.77*sin(.16*x+.12*z);
	float rut_distance=abs(abs(flank_path+.12*sin(.3*x)+.35*(drift-.5))-2.06);
	float approach_fade=smoothstep(siege_track.y-14.,siege_track.y-2.,x)*(1.-smoothstep(siege_track.y+13.,siege_track.y+22.,x));
	float dry_path=(1.-smoothstep(1.45,4.1,abs(flank_path)+.92*(field-.5)))*approach_fade;
	float tracks=(1.-smoothstep(.08,.35,rut_distance))*approach_fade;
	float wear_path=clamp(.25+.64*drift+.54*(grain-.5),0.,1.);
	grass=mix(grass,vec3(.81,.74,.37),dry_path*(.14+.49*churn));
	grass=mix(grass,vec3(.72,.54,.32),tracks*wear_path*(.37+.58*churn));
	// 架设点用混入草色的不规则压痕标识，给两组配重机各留出后场。
	vec2 site=vec2(x,abs(z));
	float pad=min(length((site-gun_sites.xy)*vec2(.76,1.)),length((site-gun_sites.zw)*vec2(.76,1.)));
	float trampled=1.-smoothstep(1.7,4.6,pad+1.05*(drift-.5)+.62*(mottling-.5));
	grass=mix(grass,vec3(.76,.605,.377)+.09*(field-.5),trampled*(.48+.42*wear_path));
	float bend=smoothstep(10.,27.,x)*sin((x-10.)*.113)*.94;
	float center=mix(crossing.y,bend,smoothstep(12.,39.,crossing.x-x));
	if(x>crossing.x){center=crossing.y+7.*smoothstep(10.,40.,x-crossing.x);}
	float main=abs(z-center);
	float apron_width=mix(rail-.45,2.70+.32*noise(p*.1),smoothstep(7.0,18.0,abs(x-crossing.x)));
	float road=main-apron_width;
	// The muster ground is full width through the last rank, then joins the cart track.
	float flare=smoothstep(18.,30.,x);
	float muster=abs(z-center*flare)-mix(road_half-.05,apron_width-.65,flare)+.33*(drift-.5);
	road=min(road,max(muster,-x));
	// Patrol trails taper off into the grass instead of ending on a cut line.
	float lane_x=7.3+sin(z*.25)*.56+1.48*(1.-smoothstep(3.,11.,abs(z)));
	float lane=abs(x-lane_x)-(1.29+.055*drift);
	vec2 town=vec2(-z,x-town_axes.x);
	float street=street_distance(town);
	float court=court_distance(town);
	// Recessed shop fronts and the fountain terrace sit outside the formation lanes.
	float porch=block_distance(town-vec2(.0,-.95),vec2(26.,10.9));
	float pavement=min(min(street-.54,court-.42),porch);
	// Doorstep aprons are lighter than the carriageway and meet small side lanes.
	float alley=block_distance(abs(town)-vec2(58.4,19.7),vec2(5.2,3.3));
	alley=min(alley,block_distance(town-vec2(-5.,-12.1),vec2(26.,1.6)));
	alley=min(alley,block_distance(town-vec2(0.,23.1),vec2(35.,1.12)));
	alley=min(alley,block_distance(town-vec2(8.4,-20.),vec2(1.67,6.85)));
	alley=min(alley,block_distance(town-vec2(33.,-21.),vec2(1.55,4.3)));
	vec2 sentry=vec2(abs(town.x)-town_courts.y-1.15,town.y-town_axes.y-road_half-1.6);
	alley=min(alley,block_distance(sentry,vec2(1.41,1.63)));
	pavement=min(pavement,alley);
	if(x<0.){road=pavement;}
	float join=max(1.0-abs(road-lane)/1.5,0.0);
	float v=min(road,lane)-join*join*0.375+(.5-drift)*.20+smoothstep(10.,19.,x)*(.32*(mottling-.5)+.16*(grain-.5));
	vec3 clay=mix(vec3(.956,.766,.61),texture(dirt,p/4.2).rgb,.085);
	// Twin cart tracks and isolated patches of worn gravel.
	float track=abs(main-1.75+.22*(drift-.5));
	float wear=(1.-smoothstep(.085,.23,track))*smoothstep(.21,.55,field)*smoothstep(8.,15.,x);
	float fleck=smoothstep(.78,.84,noise(p*vec2(3.6,6.0)));
	clay*=.97+.06*field-.132*wear+.048*fleck;
	clay*=1.-.081*smoothstep(10.,21.,x)*smoothstep(.5,.55,mottling)*smoothstep(-1.4,0.,v);
	float shoulder=smoothstep(12.,30.,x);
	v+=shoulder*(.31*(drift-.5)+.17*(grain-.5));
	float rim=smoothstep(-.22,-.18,v);
	clay=mix(clay,vec3(.831,.584,.448),.68*rim);
	vec3 dust=mix(vec3(.83,.677,.46),grass,.22+.34*field);
	grass=mix(grass,dust,shoulder*(1.-smoothstep(.0,1.74,v+.88*(mottling-.5))));
	vec3 c=mix(clay,grass,smoothstep(-.038,.038+shoulder*.27,v));
	
	// Wide, framed pavers between the recessed doors and the meadow track.
	float width=mix(half_gate,road_half,smoothstep(2.15,4.45,abs(x)));
	float entrance=max(abs(z)-width-.32, max(x-8.82,-x-11.61));
	float curb=step(width,abs(z))*step(entrance,0.);
	float paving=x<0.?min(pavement,entrance):entrance;
	vec2 grid=vec2(x/1.26,z/1.47);
	grid.x+=.5*mod(floor(grid.y),2.)*step(x,-5.);
	vec2 line=min(fract(grid),1.-fract(grid));
	float seam=min(line.x,line.y);
	if(x>0. && curb>.0){seam=min(line.x,abs(abs(z)-width));}
	float gap=smoothstep(.0,max(fwidth(grid.x),.022),seam);
	vec3 stone=mix(vec3(.774,.65,.638),vec3(.938,.827,.758)+.048*(hash(floor(grid))-.5)+.05*curb,gap);
	// Darker courses mark the sill and the two edges of the paved approach.
	float gate_mask=1.-smoothstep(-.12,0.,entrance);
	float sill=1.-smoothstep(.27,.33,abs(x-grille_x));
	float edging=1.-smoothstep(.13,.19,abs(abs(z)-(width-.4)));
	float trim=max(edging,1.-smoothstep(.13,.19,abs(abs(x)-6.3)));
	stone=mix(stone,vec3(.55,.47,.49)+.16*gap,gate_mask*max(sill,.72*trim));
	// Edge framing on the main avenue and gate landing.
	float curb_line = smoothstep(-.39,-.35,paving)*(1.-smoothstep(-.05,0.,paving));
	stone = mix(stone,vec3(.79,.69,.66)+.07*gap,curb_line*.64);
	// Paved avenues, ochre kerbs and two lighter squares tie the routes together.
	float inner_town=1.-smoothstep(-10.,-6.,x);
	float plaza=1.-smoothstep(-.03,.03,court);
	float curb_edge=1.-smoothstep(.10,.145,abs(min(street,court)));
	float apron=1.-smoothstep(.04,.11,porch);
	float slab=hash(floor(grid));
	vec3 limestone=mix(vec3(.68,.55,.505),vec3(.91,.785,.695)+.082*(slab-.5),.27+.73*gap);
	vec3 boulevard=mix(limestone*vec3(.95,.96,1.02),limestone,clamp(plaza+.42*apron,0.,1.));
	// Smaller setts mark the two street shoulders. Nothing projects above the surface.
	vec2 fine=grid*vec2(2.,2.75);
	fine.x+=.5*mod(floor(fine.y),2.);
	vec2 joints=min(fract(fine),1.-fract(fine));
	float brick=smoothstep(.0,max(fwidth(fine.x),.045),min(joints.x,joints.y));
	float verge_strip=smoothstep(-1.7,-1.63,min(street,court));
	vec3 setts=vec3(.72,.62,.585)*(.86+.12*brick+.094*hash(floor(fine)));
	boulevard=mix(boulevard,setts,.76*verge_strip*(1.-apron));
	boulevard+=.061*(noise(p*.37)-.5)+.03*(mottling-.5);
	boulevard*=1.+.09*plaza+.03*apron;
	float seamline=1.-smoothstep(.038,.066,abs(min(street,court)+.42));
	boulevard=mix(boulevard,vec3(.615,.488,.449)*(.79+.21*gap),max(.84*curb_edge,.58*seamline));
	float lip=1.-smoothstep(.05,.1,abs(court+1.2));
	boulevard=mix(boulevard,vec3(.72,.57,.40),lip*.76);
	boulevard=mix(boulevard,vec3(.94,.81,.65),curb_line*.72);
	boulevard=inlay(boulevard,town,4.9);
	boulevard=inlay(boulevard,town-vec2(0.,town_courts.x),3.6);
	stone=mix(stone,boulevard,inner_town);
	c=mix(c,stone,1.-smoothstep(-.04,.0,paving));
	c*=1.-.18*(1.-smoothstep(0.,.11,max(paving,0.)))*step(0.,paving);
	c*=1.-.12*(1.-smoothstep(0.,1.,abs(x)))*step(abs(z),half_gate);
	float base=min(length(vec2(x,abs(z))-tower.xy)-tower.z,abs(x)-2.22);
	base=min(base,length(vec2(x,z)-battery.xy)-battery.z);
	float flank_z=clamp(round((abs(z)-26.)/24.),0.,3.)*24.+26.;
	base=min(base,length(vec2(x-flank.x,abs(z)-flank_z))-flank.y);
	float outside_opening=smoothstep(half_gate-.46,half_gate+.1,abs(z));
	float apron_grass=(1.-smoothstep(.45,2.15,base+drift*.85)) * outside_opening * smoothstep(.05,.25,v);
	c=mix(c,vec3(.60,.57,.29),apron_grass*(.16+.20*mottling));
	c*=1.-.35*(1.-smoothstep(0.,.72,base))*outside_opening;
	ALBEDO=c * mix(0.96, 0.84, 1.0-smoothstep(-0.04,0.0,paving));
	EMISSION = SKY_FILL * ALBEDO;
}
void light() {
	DIFFUSE_LIGHT += cel_sun(dot(NORMAL,LIGHT), ATTENUATION, LIGHT_COLOR);
}
