shader_type canvas_item;
uniform sampler2D distances : filter_linear, repeat_disable;
uniform vec4 extent;
uniform int surface;
varying vec2 world;
void vertex(){
	world = (MODEL_MATRIX * vec4(VERTEX,0.,1.)).xy;
}
float hash(vec2 p){
	vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 p){
	vec2 u=fract(p);
	u=u*u*(3.-2.*u);
	vec2 c=floor(p);
	return mix(mix(hash(c),hash(c+vec2(1,0)),u.x),mix(hash(c+vec2(0,1)),hash(c+1.),u.x),u.y);
}
void fragment(){
	vec2 p=world;
	vec3 data=texture(distances,(p-extent.xy)/extent.zw).rgb;
	vec2 d=data.xy*512.-180.;
	float cloud=noise(p*.0027+vec2(TIME*.019,0.));
	float field=noise(p*.0039);
	float stain=noise(p*.023);
	float grain=noise(p*.113);
	float tuft=noise(p*.34);
	float mottled=.63*field+.24*stain+.13*grain;
	float rough=(stain-.5)*29.+(grain-.5)*13.+(tuft-.5)*7.;
	float earth=d.x+rough;
	float pave=d.y+rough*.47;
	float sunlight=smoothstep(.18,.86,cloud*.62+field*.38);
	vec3 c=COLOR.rgb;
	float a=COLOR.a;
	if(surface==0){
		// Turf, worn verges and cooler shadows under the tree line.
		float edge=smoothstep(-38.,14.,max(earth,pave));
		vec3 grass=mix(vec3(.86,1.04,.92),vec3(1.43,1.29,.84),smoothstep(.13,.93,mottled));
		c*=grass;
		c=mix(c,vec3(.65,.74,.38),.18);
		c*=1.+.041*smoothstep(.50,.53,mottled)-.038*smoothstep(.48,.53,noise(p*.010));
		c*=1.+.041*step(.54,grain)-.043*step(.63,tuft);
		c=mix(c,c*vec3(1.14,.94,.83),edge*.49);
		c*=mix(vec3(1.),vec3(.58,.77,.89),data.z);
	} else if(surface==1){
		a*=smoothstep(-3.,3.,earth);
		float wheel=1.-smoothstep(2.,8.,abs(d.x-32.+(stain-.5)*6.));
		c*=vec3(1.12,1.095,1.035)*(.92+.17*mottled);
		c*=1.-.09*wheel-.085*(1.-smoothstep(0.,23.,earth))-.045*step(.75,grain);
		c=mix(c,vec3(.74,.62,.52),(1.-smoothstep(-40.,130.,p.x))*.30);
		c*=1.-.085*(1.-smoothstep(2.,12.,abs(earth-11.)));
	} else {
		a*=smoothstep(-1.,3.,pave);
		c*=vec3(.985,1.03,1.045)*(.98+.065*stain);
	}
	COLOR=vec4(c*mix(vec3(.87,.942,1.01),vec3(1.09,1.07,1.),sunlight),a);
}
