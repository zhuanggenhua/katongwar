shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled;
#include "res://scripts/march_light.gdshaderinc"

void fragment() {
	float height = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
	float foot = smoothstep(0.0, 0.52, height);
	ALBEDO = COLOR.rgb * mix(vec3(0.77, 0.74, 0.85), vec3(1.0), foot);
	// Warm scattered light on the white stone, cooling towards the foot.
	float ivory = smoothstep(0.81, 0.9, COLOR.b)*smoothstep(0.9, 0.98, COLOR.r);
	vec3 fill = SKY_FILL + ivory * vec3(0.03, 0.015, -0.02);
	float metal = step(.97, COLOR.r) * (1.0 - step(.25, COLOR.b));
	fill += vec3(.045,.041,.0) * metal;
	EMISSION = fill * ALBEDO;
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += cel_sun(facing, ATTENUATION, LIGHT_COLOR);
	// Reserve a small graphic glint for the gold hardware and a cool edge for blue tiles.
	float gold = step(0.97, ALBEDO.r) * (1.0 - step(0.25, ALBEDO.b));
	float tile = step(0.34, ALBEDO.b - ALBEDO.r);
	float h = max(0.0, dot(NORMAL, normalize(LIGHT + VIEW)));
	float sunlit = smoothstep(0.1, 0.15, facing * ATTENUATION);
	vec3 highlight = vec3(0.32, 0.32, 0.195) * gold * smoothstep(0.903, 0.924, h);
	highlight += vec3(0.55, 0.59, 0.52) * gold * smoothstep(0.976, 0.986, h);
	highlight += vec3(0.069, 0.136, 0.194) * tile * smoothstep(0.915, 0.93, h);
	SPECULAR_LIGHT += highlight * sunlit * LIGHT_COLOR / PI;
}
