shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;
#include "res://scripts/march_light.gdshaderinc"

uniform int road_count;
uniform bool watch_active = false;
uniform vec4 watch_pose;
uniform vec3 watch_shape; // half angle, near distance, maximum range
uniform float watch_ranges[41];
uniform vec3 watch_ink : source_color;
uniform vec4 roads[40];
uniform float road_widths[40];
uniform vec4 plots[10];
uniform float plot_angles[10];
varying vec3 terrain_position;
varying vec3 terrain_normal;

float hash_field(vec2 p) {
	vec3 seed = fract(p.xyx * vec3(.11369, .13137, .1099));
	seed += dot(seed, seed.yzx + 19.19);
	return fract((seed.x + seed.y) * seed.z);
}

float field_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 u = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(
		mix(hash_field(cell), hash_field(cell + vec2(1, 0)), u.x),
		mix(hash_field(cell + vec2(0, 1)), hash_field(cell + vec2(1)), u.x),
		u.y
	);
}

void vertex() {
	terrain_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	terrain_normal = NORMAL;
}

vec3 crop_field(vec2 p, vec3 grass, float variation, float fine) {
	for (int i = 0; i < 10; i++) {
		vec4 plot = plots[i];
		vec2 delta = p - plot.xy;
		if (dot(delta, delta) > 38.) {
			continue;
		}
		float cs = cos(plot_angles[i]);
		float sn = sin(plot_angles[i]);
		vec2 local = vec2(cs * delta.x + sn * delta.y, -sn * delta.x + cs * delta.y);
		vec2 bound = abs(local) - plot.zw;
		float edge = max(bound.x, bound.y) + .12 * (variation - .5);
		if (edge > .26) {
			continue;
		}
		float style = mod(float(i), 3.);
		vec3 earth = vec3(.58, .37, .21);
		vec3 leaves = vec3(.98, .78, .31);
		if (style > .5 && style < 1.5) {
			leaves = vec3(.44, .69, .30);
			earth = vec3(.43, .40, .218);
		}
		if (style > 1.5) {
			leaves = vec3(.67, .49, .25);
			earth = vec3(.492, .337, .20);
		}
		float seed = hash_field(vec2(float(i), floor(local.y * 2.15)));
		float furrow = abs(fract(local.y * 2.15 + .043 * variation + .08 * sin(local.x * .74)) - .5);
		float rows = 1. - smoothstep(.16, .49, furrow+.32*(fine-.5));
		float washed = 1. - .16 * sin(local.x * 3.6 + seed * 3.14) * smoothstep(.19,.72, variation);
		vec3 field = mix(earth, leaves, rows * (.76 + .22 * seed)) * (washed + .06 * (fine - .5));
		field = mix(field, earth * 1.17, smoothstep(-.30, -.10, edge));
		grass = mix(grass, field, 1. - smoothstep(-.025, .17, edge));
	}
	return grass;
}

// Use the actual ground surface. No screen tint over trees, buildings or parties.
vec3 patrol_sector(vec2 p, vec3 base) {
    vec2 delta = p - watch_pose.xy;
    float d = length(delta);
    if (d > watch_shape.z + .15 || d < .02) return base;
    vec2 f = watch_pose.zw;
    float a = atan(dot(delta,vec2(-f.y,f.x)),dot(delta,f));
    float index = clamp(.5 + .5 * a / watch_shape.x,0.,1.) * 40.;
    int i = min(int(index),39);
    float reach = mix(watch_ranges[i],watch_ranges[i+1],index-float(i));
    float edge = max(d-reach, (abs(a)-watch_shape.x)*d);
    float aa = clamp(fwidth(d),.022,.115);
    float stripe = 1.-smoothstep(.035,.035+aa,abs(edge));
    float wash = (1.-smoothstep(-aa,aa,edge)) * (.14+.13*d/watch_shape.z);
    // Broken inner perimeter marks the distance at which concealment no longer helps.
    float near_line = (1.-smoothstep(.025,.025+aa,abs(d-watch_shape.y))) * smoothstep(-.1,.15,cos(a*24.));
    return mix(base,watch_ink,max(max(wash,stripe*.94),near_line*.74));
}

void fragment() {
	vec2 p = terrain_position.xz;
	float wide = field_noise(p * .047);
	float broad = field_noise(p * .124 + vec2(3.2, -1.0));
	float brush = field_noise(p * .55);
	float fine = field_noise(p * vec2(3.4, 4.8));
	float island = field_noise((p + vec2(broad, wide) * 5.0) * vec2(.116, .19));
	float patch = .47 * wide + .35 * broad + .18 * island;
	vec3 grass = mix(vec3(.34, .65, .33), vec3(.62, .79, .36), patch);
	grass = mix(grass, vec3(.73, .76, .37), smoothstep(.57, .63, patch) * .58);
	grass = mix(grass, vec3(.31, .56, .31), (1. - smoothstep(.31, .42, patch)) * .62);
	grass += vec3(.084, .076, .03) * (brush - .5) + vec3(.025, .037, .02) * (fine - .5);
	grass += vec3(.07, .055, .02) * smoothstep(.72, .84, brush) * smoothstep(.38, .64, broad);

	// The meadow changes to silty gold, then to a narrow moist green seam at water level.
	float bank = UV.x + (brush - .5) * .49 + (fine - .5) * .13;
	vec3 verge = mix(vec3(.36, .57, .32), vec3(.55, .64, .32), broad);
	vec3 sand = mix(vec3(.63, .515, .35), vec3(.84, .747, .49), .36 * fine + .64 * broad);
	grass = mix(grass, verge, (1. - smoothstep(.35, 1.83, bank)) * .70);
	grass = mix(grass, sand, (1. - smoothstep(.08, .66, bank)) * .89);
	grass = mix(grass, vec3(.34, .52, .37), (1. - smoothstep(-.12, .25, bank)) * .49);
	grass = crop_field(p, grass, brush, fine);

	// Pale faces follow actual slope normals, with muted strata across exposed hill faces.
	vec3 normal = normalize(terrain_normal);
	float rise = smoothstep(1.9, 11.5, terrain_position.y);
	float exposed = smoothstep(.115, .36, 1. - normal.y + (brush - .5) * .14) * rise;
	float strata = field_noise(vec2(p.x * .31 + p.y * .21, terrain_position.y * 1.7 + p.y * .17));
	vec3 stone = mix(vec3(.38, .48, .46), vec3(.69, .665, .522), smoothstep(.22, .78, strata + .24 * normal.x));
	grass = mix(grass, mix(vec3(.36, .56, .36), vec3(.63, .69, .43), broad), rise * .48);
	grass = mix(grass, stone, exposed * .84);

	float road_edge = 50.;
	float road_middle = 50.;
	float road_half = 1.;
	if (abs(p.x) < 68. && abs(p.y) < 53.) {
		for (int i = 0; i < road_count; i++) {
			vec4 lane = roads[i];
			vec2 offset = p - lane.xy;
			vec2 direction = lane.zw - lane.xy;
			float along = clamp(dot(offset, direction) / dot(direction, direction), 0., 1.);
			float distance = length(offset - direction * along);
			if (distance - road_widths[i] < road_edge) {
				road_edge = distance - road_widths[i];
				road_middle = distance;
				road_half = road_widths[i];
			}
		}
	}
	road_edge += (brush - .5) * .24 + (fine - .5) * .18;
	vec3 clay = mix(vec3(.72, .527, .328), vec3(.88, .726, .486), broad * .61 + fine * .14);
	float track = 1. - smoothstep(.067, .148, abs(road_middle - road_half * .51 + .10 * (brush - .5)));
	clay *= 1. - track * (.072 + .05 * brush);
	clay += vec3(.052, .041, .024) * smoothstep(.71, .84, fine);
	grass = mix(grass, clay * .73, (1. - smoothstep(-.11, .19, road_edge)) * .48);
	grass = mix(grass, clay, 1. - smoothstep(-.25, -.07, road_edge));

	// Air perspective pulls the edge of the map behind the handcraft-sized settlements.
	float haze = smoothstep(38., 103., length(p * vec2(.88, 1.)));
	ALBEDO = mix(grass, vec3(.42, .59, .56), .71 * haze);
	if (watch_active) ALBEDO = patrol_sector(p, ALBEDO);
	EMISSION = ALBEDO * (SKY_FILL + vec3(.055, .041, .02));
}

void light() {
	DIFFUSE_LIGHT += cel_sun(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR);
}
