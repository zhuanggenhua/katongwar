shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, fog_disabled;
#include "res://scripts/march_light.gdshaderinc"

float hash_wave(vec2 p) {
	vec3 seed = fract(p.xyx * vec3(.11369, .13137, .1099));
	seed += dot(seed, seed.yzx + 19.19);
	return fract((seed.x + seed.y) * seed.z);
}

float wave_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 u = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(
		mix(hash_wave(cell), hash_wave(cell + vec2(1, 0)), u.x),
		mix(hash_wave(cell + vec2(0, 1)), hash_wave(cell + vec2(1)), u.x),
		u.y
	);
}

void fragment() {
	float speed = TIME * .87;
	float across = UV.x;
	float distance_to_land = (1. - abs(across)) * 2.45;
	float drift = wave_noise(vec2(across * 3.6, UV.y * .72 - speed));
	float ripple = wave_noise(vec2(across * 4.5 + .47 * drift, UV.y * 3.12 - speed * 2.3));
	float pool = distance_to_land + .46 * (drift - .5);
	vec3 current = mix(vec3(.23, .76, .69), vec3(.085, .58, .69), smoothstep(.13, 1.6, pool));
	current = mix(current, vec3(.075, .48, .64), smoothstep(.9, 2.34, pool) * .82);
	current = mix(current, vec3(.53, .80, .64), (1. - smoothstep(.13, .58, distance_to_land)) * .77);
	float edge = distance_to_land - .18 - .085 * sin(UV.y * 5.1 - speed * 3.4) - .11 * (ripple - .5);
	float lace = 1. - smoothstep(.035, .098, abs(edge));
	float flicker = smoothstep(.60, .79, .54 * drift + .46 * ripple);
	float glint = flicker * (1. - smoothstep(.18, .49, fwidth(UV.y)));
	current = mix(current, vec3(.88, .986, .90), lace * (.39 + .28 * ripple) + .43 * glint);
	float bridge_shadow = min(abs(UV.y - 7.), abs(UV.y + 18.));
	current *= mix(vec3(.62, .71, .73), vec3(1.), smoothstep(1.32, 3.12, bridge_shadow));
	float haze = smoothstep(40., 114., abs(UV.y));
	ALBEDO = mix(current, vec3(.40, .66, .66), haze * .85);
	EMISSION = ALBEDO * (SKY_FILL + vec3(.12, .16, .10));
}

void light() {
	DIFFUSE_LIGHT += cel_sun(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR);
}
