shader_type spatial;
render_mode unshaded;
uniform sampler2D meadow : source_color, repeat_enable, filter_linear;
varying vec2 ground;

float hash(vec2 s){
	vec3 q=fract(s.xyx*vec3(.1031,.11369,.13787));
	q+=dot(q,q.yzx+19.19);
	return fract((q.x+q.y)*q.z);
}

float patch_noise(vec2 p){
	vec2 a=floor(p), w=smoothstep(0.,1.,fract(p));
	return mix(mix(hash(a),hash(a+vec2(1,0)),w.x),mix(hash(a+vec2(0,1)),hash(a+1.),w.x),w.y);
}

void vertex(){
	ground=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}

void fragment(){
	vec2 p=ground+vec2(27.2,91.5);
	float tufts=patch_noise(p*2.3);
	float shade=patch_noise(p*.083+tufts*.026);
	float light=patch_noise(p*.033+.16*shade);
	float grain=patch_noise(p*8.);
	vec3 lo=vec3(.266,.454,.235);
	vec3 hi=vec3(.563,.657,.268);
	vec3 c=mix(lo,hi,light*.72+shade*.28);
	float mass=shade*.69+.31*patch_noise(p*.31);
	c+=.031*smoothstep(.48,.50,mass)+.02*smoothstep(.62,.64,mass);
	c+=.025*(tufts-.5)+.022*(grain-.5);
	vec2 uv=(p+.45*vec2(shade,tufts))/16.;
	c=mix(c,texture(meadow,uv).rgb,.15);
	c=mix(c,c*vec3(.79,.86,.9),smoothstep(22.,69.,abs(ground.x)+shade*9.));
	c=mix(c,vec3(.70,.78,.71),smoothstep(25.,104.,-ground.y)*.23);
	ALBEDO=c;
}
