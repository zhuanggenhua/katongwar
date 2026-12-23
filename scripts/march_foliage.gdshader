shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D art : source_color, filter_linear_mipmap,repeat_disable;
uniform float foot_ratio;
varying vec3 tint;
void vertex(){
	vec3 size=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),1.0);
	vec3 facing=normalize(vec3(INV_VIEW_MATRIX[2].x,0.0,INV_VIEW_MATRIX[2].z));
	vec3 across=cross(vec3(0,1,0),facing);
	vec3 up=normalize(mix(vec3(0,1,0), INV_VIEW_MATRIX[1].xyz,smoothstep(.58,.97,INV_VIEW_MATRIX[2].y)*.68));
	vec3 pivot=MODEL_MATRIX[3].xyz;
	pivot+=foot_ratio*size.y*(up-vec3(0,1,0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(across*size.x,0.),vec4(up*size.y,0.),vec4(facing,0.),vec4(pivot,1.));
	if(INSTANCE_CUSTOM.w>0.5){ UV.x=1.-UV.x; }
	VERTEX.x+=0.011*(1.-UV.y)*sin(2.3*TIME+pivot.x*.75+pivot.z);
	tint=INSTANCE_CUSTOM.rgb*mix(vec3(1.),vec3(1.27,1.22,.98),smoothstep(12.,26.,pivot.x));
}
void fragment(){
	vec4 a=texture(art,UV);
	ALBEDO=a.rgb*tint*mix(vec3(1.04,1.04,.98),vec3(.77,.86,.91),UV.y);
	ALPHA=a.a;
	ALPHA_SCISSOR_THRESHOLD=.47;
}
