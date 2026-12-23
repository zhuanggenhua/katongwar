shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled, specular_disabled;
#include "res://scripts/march_light.gdshaderinc"
uniform bool flag=false;
uniform bool badge=false;
void vertex(){
	if(flag){
		float wave=TIME*3.2-UV.x*6.5;
		VERTEX.z += UV.x*(.27*sin(wave)+.056*sin(wave*2.+UV.y));
		VERTEX.y += (.09+.11*UV.x)*sin(wave+.95)+.18*UV.x;
	}else if(!badge){
		VERTEX.z+=.037*sin(UV.x*14.+UV.y);
	}
}
// A lobed oak leaf and central raised rib, shared by the seal and the two hangings.
float leaf(vec2 p){
	p.x=abs(p.x);
	float l=length((p-vec2(0,-.225))*vec2(1.39,.92))-.135;
	for(int i=0;i<3;i++){
		vec2 q=p-vec2(.152-.019*float(i),-.087+.129*float(i));
		l=min(l,length(vec2(q.x*.83-q.y*.55,q.x*.55+q.y*.83)*vec2(.66,1.43))-.104);
	}
	return min(min(l,length(p*vec2(1.,.45))-.097),max(p.x-.024,abs(p.y-.24)-.115));
}
void fragment(){
	vec2 p=UV;
	float t=flag?p.x:p.y;
	float u=abs((flag?p.y:p.x)-.5);
	float border=(.5-u)*(flag?.4:1.);
	float tip=flag?(.76+.48*u-t)*2.5:(.84+.32*u-t)*1.81;
	float margin=min(border,tip);
	vec2 q=(p-vec2(.5,badge?.5:.445))*vec2(badge?1.0:1.07,badge?1.:1.72);
	float d=leaf(q);
	if((badge && d>.018)||(!badge && margin<0.)){ discard; }
	float fold = flag ? sin(7.0*p.x - 3.2*TIME + p.y) : cos(12.0*p.x - 1.25*p.y);
	vec3 gold=mix(vec3(.95,.61,.073),vec3(1.0,.805,.19),smoothstep(.31,.42,fold));
	vec3 cloth=mix(vec3(.07,.19,.65),vec3(.11,.33,.91),smoothstep(-.28,-.17,fold));
	cloth += vec3(.045, .084, .064)*smoothstep(.72, .86, fold);
	vec3 color=margin<.061?gold:cloth;
	if(!flag && d<.019){
		color=d>.0 ? vec3(.32,.16,.07) : mix(vec3(1.,.63,.022),vec3(1.,.87,.13),step(q.x,0.));
		if(d>-.014 && d<.0){ color=vec3(1.,.85,.24); }
		if(abs(q.x)<.009&&q.y>-.22){color=vec3(.87,.44,.015);}
		for(int j=0;j<3;j++){
			float vein=q.y+.56*abs(q.x)+.017-.13*float(j);
			if(abs(vein)<.007 && abs(q.x)<.17){color=vec3(.84,.38,.008);}
		}
	}
	ALBEDO=color;
	EMISSION=(SKY_FILL + vec3(.042, .032, .025)) * ALBEDO;
	ALPHA_SCISSOR_THRESHOLD=.5;
	ALPHA=1.;
}

void light(){
	// Cloth is double-sided. The moving pennant transmits sunlight.
	float facing = abs(dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += cel_sun(facing, ATTENUATION, LIGHT_COLOR);
}
