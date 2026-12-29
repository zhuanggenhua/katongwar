shader_type spatial;
// 半透明尘团按场景深度裁掉被遮挡的体积，不写入城墙的描边深度。
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
varying vec3 cloud;

void vertex() {
	// 全部时间由战斗时钟驱动，录像、暂停与逐帧检查共用同一姿态。
	cloud = INSTANCE_CUSTOM.xyz;
}

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031, .11369, .13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

float noise_2d(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0*f);
	return mix(mix(hash(cell), hash(cell+vec2(1.,0.)), f.x),
		mix(hash(cell+vec2(0.,1.)), hash(cell+vec2(1.)), f.x), f.y);
}

void fragment() {
	vec2 q = UV*2.0-1.0;
	float age = cloud.x;
	vec2 warp = q*2.9 + cloud.y*vec2(12.3,18.1) + vec2(-.39,.94)*age;
	float n = noise_2d(warp)*.67 + noise_2d(warp*2.65-1.65*age)*.33;
	// 随上升逐渐从边缘向内蚀空。明暗切面只保留地面阴影、尘心、受光絮边。
	float d = .71 + .62*(n-.5) - dot(q,q);
	d -= smoothstep(.30,1.,age) * (.34 + .68*(1.-n));
	if (d<=0.) { discard; }

	float depth = textureLod(scene_depth,SCREEN_UV,0.).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2.0 - 1.0;
	#endif
	vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.-1.,depth,1.);
	float half_depth = max(.01,cloud.z*4.*sqrt(d));
	float visible = clamp(.5 + (VERTEX.z-scene.z/scene.w)/(.01+2.*half_depth),0.,1.);
	float shade = n - .42*q.y - .15*q.x;
	vec3 base = COLOR.rgb;
	vec3 tone = mix(base*vec3(.73,.68,.71),base,smoothstep(.29,.39,shade));
	tone = mix(tone,vec3(1.,.934,.792),.48*smoothstep(.63,.73,shade));
	ALBEDO = tone;
	ALPHA = COLOR.a * visible * smoothstep(0.,.22,d);
}
