shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never;
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float eye_depth(vec2 uv, mat4 inv) {
	float z = textureLod(depth_map, uv, 0.0).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	z = z * 2.0 - 1.0;
	#endif
	return 1.0 / (inv[2].w * z + inv[3].w);
}

// Pair opposite samples so the slope of a flat roof or road cancels out.
// Only ink the farther side of a step. Keep the silhouette at narrow gaps.
float stroke(float a, float b, float depth) {
	float gap = depth - min(a,b);
	float bend = gap - (max(a,b) - depth);
	float outer = smoothstep(0.24, 0.72, gap);
	float inner = smoothstep(0.052, 0.19, bend) * smoothstep(0.045, 0.12, gap);
	return max(outer, 0.69 * inner) * (1.0 - smoothstep(56.0, 95.0, min(a,b)));
}

void fragment() {
	vec2 p = SCREEN_UV;
	float d = eye_depth(p, INV_PROJECTION_MATRIX);
	vec2 dx = vec2(2.6, 0.0) / VIEWPORT_SIZE;
	vec2 dy = vec2(0.0, 2.6) / VIEWPORT_SIZE;
	float x = stroke(eye_depth(p+dx, INV_PROJECTION_MATRIX), eye_depth(p-dx, INV_PROJECTION_MATRIX), d);
	float y = stroke(eye_depth(p+dy, INV_PROJECTION_MATRIX), eye_depth(p-dy, INV_PROJECTION_MATRIX), d);
	vec2 diag = (dx + dy) * 0.74;
	float u = stroke(eye_depth(p+diag, INV_PROJECTION_MATRIX), eye_depth(p-diag, INV_PROJECTION_MATRIX), d);
	diag.y *= -1.0;
	float v = stroke(eye_depth(p+diag, INV_PROJECTION_MATRIX), eye_depth(p-diag, INV_PROJECTION_MATRIX), d);
	float line = 0.58 * max(x,y) + 0.42 * max(u,v);
	ALBEDO = vec3(0.105, 0.041, 0.146);
	ALPHA = 0.93 * line;
}
