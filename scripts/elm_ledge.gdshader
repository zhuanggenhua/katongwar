shader_type canvas_item;
uniform vec2 origin;
uniform float width;
varying vec2 local;
void vertex(){
	local=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy-origin;
	float t=local.x/width;
	VERTEX.y+=sin(t*6.283)*32.+sin(t*12.566)*11.;
}
void fragment(){
	float edge=min(local.x,width-local.x);
	float rock=1.-smoothstep(.025,.1,COLOR.g-COLOR.r);
	COLOR.a*=smoothstep(-85.,12.,local.y)*smoothstep(0.,72.,edge);
	COLOR.a*=1.-smoothstep(93.,104.,local.y);
	COLOR.a*=mix(.04,1.,rock);
	COLOR.rgb*=vec3(1.10,1.06,.98);
}
