shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D atlas : source_color, filter_linear;
uniform float half_depth;
varying float shade;

void vertex() {
	// 依脚点统一压暗全身，避免转动镜头时同一份头盔分件明暗不一。
	float x = MODEL_MATRIX[3].x;
	shade = smoothstep(-half_depth-1.45,-half_depth+.65,x)
		  * (1.-smoothstep(half_depth-.55,half_depth+.65,x));
}

void fragment() {
	vec4 pixel = texture(atlas,UV)*COLOR;
	ALBEDO = pixel.rgb*mix(vec3(1.),vec3(.61,.63,.79),shade);
	ALPHA = pixel.a;
	ALPHA_SCISSOR_THRESHOLD = .4;
}
