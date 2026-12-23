shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;
#include "res://scripts/march_light.gdshaderinc"
uniform sampler2D meadow : source_color, filter_linear, repeat_disable;
uniform sampler2D dirt : source_color, filter_linear, repeat_enable;
uniform vec2 crossing;
uniform float rail;
uniform float half_gate;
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
	float ramp=abs(z+21.3-.74*sin(x*.34)+.60*(drift-.5));
	float worn=(1.-smoothstep(.65,2.85,ramp))*smoothstep(14.,25.,x)*(1.-smoothstep(31.,38.,x));
	grass=mix(grass,vec3(.76,.752,.349),worn*(.42+.17*mottling));
	float toe=abs(z+11.36-.75*sin(x*.47));
	float occlusion=(1.-smoothstep(.1,1.96,toe))*smoothstep(30.,34.,x)*(1.-smoothstep(43.,48.,x));
	grass*=1.-.26*occlusion*(1.-smoothstep(.15,.6,height));
	float bend=smoothstep(7.56,21.,x)*sin((x-7.)*.103)*3.15;
	float center=mix(crossing.y,bend,smoothstep(10.,30.,crossing.x-x));
	if(x>crossing.x){center=crossing.y+7.*smoothstep(10.,40.,x-crossing.x);}
	float main=abs(z-center);
	float apron_width=mix(rail-.45,2.70+.32*noise(p*.1),smoothstep(7.0,18.0,abs(x-crossing.x)));
	float road=main-apron_width;
	// The muster ground is full width through the last rank, then joins the cart track.
	float flare=smoothstep(13.,24.,x);
	float muster=abs(z-center*flare)-mix(half_gate-.35,apron_width-.65,flare)+.33*(drift-.5);
	road=min(road,max(muster,-x));
	// Patrol trails taper off into the grass instead of ending on a cut line.
	float lane_x=7.3+sin(z*.25)*.56+1.48*(1.-smoothstep(3.,11.,abs(z)));
	float lane=abs(x-lane_x)-(1.29+.055*drift);
	float street=min(min(abs(x+24.),abs(x+46.))-2.45,min(abs(x+9.4)-2.2,abs(abs(z)-30.)-1.8));
	if(x<-7.){
		float shop=min(min(abs(x+18.),abs(x+32.)),abs(x+40.));
		float apron=max(shop-1.85,abs(z)-6.86);
		float square=max(abs(x+14.)-2.55,abs(z+5.)-2.48);
		road=min(min(road,square),min(street,apron));
	}
	float join=max(1.0-abs(road-lane)/1.5,0.0);
	float v=min(road,lane)-join*join*0.375+(.5-drift)*.20+smoothstep(10.,19.,x)*(.32*(mottling-.5)+.16*(grain-.5));
	vec3 clay=mix(vec3(.956,.766,.61),texture(dirt,p/4.2).rgb,.085);
	// Twin cart tracks and isolated patches of worn gravel.
	float track=abs(main-1.38+.14*(drift-.5));
	float wear=(1.-smoothstep(.085,.23,track))*smoothstep(.21,.55,field)*smoothstep(8.,15.,x);
	float fleck=smoothstep(.78,.84,noise(p*vec2(3.6,6.0)));
	clay*=.97+.06*field-.132*wear+.048*fleck;
	clay*=1.-.081*smoothstep(10.,21.,x)*smoothstep(.5,.55,mottling)*smoothstep(-1.4,0.,v);
	float rim=smoothstep(-.22,-.18,v);
	clay=mix(clay,vec3(.831,.584,.448),.68*rim);
	vec3 c=mix(clay,grass,smoothstep(-.038,.038,v));
	
	// Wide, framed pavers between the recessed doors and the meadow track.
	float entrance=max(abs(z)-half_gate-.38, max(x-8.82,-x-11.61));
	float curb=step(half_gate,abs(z))*step(entrance,0.);
	float paving=x<0.?min(v,entrance):entrance;
	vec2 grid=vec2(x/1.26,z/1.47);
	grid.x+=.5*mod(floor(grid.y),2.)*step(x,-5.);
	vec2 line=min(fract(grid),1.-fract(grid));
	float seam=min(line.x,line.y);
	if(x>0. && curb>.0){seam=min(line.x,abs(abs(z)-half_gate));}
	float gap=smoothstep(.0,max(fwidth(grid.x),.022),seam);
	vec3 stone=mix(vec3(.774,.65,.638),vec3(.938,.827,.758)+.048*(hash(floor(grid))-.5)+.05*curb,gap);
	// Darker courses mark the sill and the two edges of the paved approach.
	float gate_mask=1.-smoothstep(-.12,0.,entrance);
	float sill=1.-smoothstep(.27,.33,abs(x));
	float edging=1.-smoothstep(.13,.19,abs(abs(z)-(half_gate-1.1)));
	float trim=max(edging,1.-smoothstep(.13,.19,abs(abs(x)-6.3)));
	stone=mix(stone,vec3(.55,.47,.49)+.16*gap,gate_mask*max(sill,.72*trim));
	// Edge framing on the main avenue and gate landing.
	float curb_line = smoothstep(-.39,-.35,paving)*(1.-smoothstep(-.05,0.,paving));
	stone = mix(stone,vec3(.79,.69,.66)+.07*gap,curb_line*.64);
	stone*=mix(.91,1.,smoothstep(-20.,-7.,x));
	c=mix(c,stone,1.-smoothstep(-.04,.0,paving));
	c*=1.-.18*(1.-smoothstep(0.,.11,max(paving,0.)))*step(0.,paving);
	c*=1.-.12*(1.-smoothstep(0.,1.,abs(x)))*step(abs(z),half_gate);
	float base=min(length(vec2(x-1.06,abs(z)-half_gate-3.18))-2.78,abs(x)-2.12);
	c*=1.-.32*(1.-smoothstep(0.,.48,base))*smoothstep(half_gate-.46,half_gate+.1,abs(z));
	ALBEDO=c * mix(0.96, 0.84, 1.0-smoothstep(-0.04,0.0,paving));
	EMISSION = SKY_FILL * ALBEDO;
}
void light() {
	DIFFUSE_LIGHT += cel_sun(dot(NORMAL,LIGHT), ATTENUATION, LIGHT_COLOR);
}
