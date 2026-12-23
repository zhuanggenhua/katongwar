shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, fog_disabled;
#include "res://scripts/march_light.gdshaderinc"

uniform sampler2D contacts : filter_nearest, repeat_disable;
uniform float bridge_z;
uniform float rail;
uniform float reference_width;
uniform float speed : hint_range(0.0, 3.0, 0.05) = 1.15;
uniform float wave_height : hint_range(0.0, 0.12, 0.005) = 0.046;
uniform float foam_width : hint_range(0.02, 0.28, 0.01) = 0.10;
uniform vec3 deep_color : source_color = vec3(.067,.437,.638);
uniform vec3 current_color : source_color = vec3(.058,.608,.715);
uniform vec3 shallows : source_color = vec3(.242,.772,.742);
uniform vec3 foam_color : source_color = vec3(.84,.995,.97);
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
	float flow = UV.y-TIME*speed;
	// Keep the two bank vertices pinned to the ground mesh.
	float swell = sin(flow*2.36+UV.x*3.1) + .45*sin(flow*3.7-UV.x*7.5);
	VERTEX.y += wave_height*swell*(1.0-UV.x*UV.x);
}

float hash(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.11369, .13137, .1099));
	a += dot(a, a.yzx + 19.19);
	return fract((a.x + a.y) * a.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}

// Screen footprint keeps the thinnest ripples from flashing at command zoom.
float band(float threshold, float v) {
	float w = max(.009, .65*fwidth(v));
	return smoothstep(threshold-w,threshold+w,v);
}

// Work in world metres to preserve the rock collars and downstream wakes from all views.
vec2 obstacles(float t, vec2 downstream) {
	int rows = textureSize(contacts,0).y;
	int row = clamp(int(floor(world.y))+rows/2,0,rows-1);
	int count = int(texelFetch(contacts,ivec2(0,row),0).r);
	float shore = 4.0;
	float wake = 0.0;
	for (int k=1; k<=count; k++) {
		vec4 obj = texelFetch(contacts,ivec2(k,row),0);
		vec2 delta = world-obj.xy;
		vec2 d = abs(delta);
		float dist = max(max(d.x,d.y)-obj.z,(d.x+d.y-(2.0-obj.w)*obj.z)*.7071);
		shore = min(shore,dist);
		float downstream_dist = dot(delta,downstream);
		float across = abs(dot(delta,vec2(downstream.y,-downstream.x)));
		float along = max(downstream_dist,0.0);
		float width = obj.z+.2*along+.054*sin(6.5*along-t*5.0+obj.x*2.0);
		float trail = 1.0-smoothstep(.015,.145,abs(across-width));
		float decay = 1.0-smoothstep(.15,1.2+1.75*obj.z,along);
		wake = max(wake,trail*decay*smoothstep(-.16,.17,downstream_dist));
	}
	return vec2(shore,wake);
}

void fragment() {
	float t = TIME*speed;
	float bank = (1.0-abs(UV.x))*UV2.x;
	vec2 downstream = vec2(UV2.y,sqrt(max(0.,1.-UV2.y*UV2.y)));
	vec2 contact = obstacles(t,downstream);
	float dist = min(bank,contact.x);
	vec2 river = vec2(UV.x*reference_width,UV.y);
	vec2 drift = vec2(river.x,river.y-t);
	float meander = noise(river*vec2(.46,.32)+vec2(.0,-t*.12));
	float swell = noise(drift*vec2(.84,.68));
	float cross_wave = noise(vec2(river.x*.75+t*.17,river.y*1.81-t*1.42)+swell*.73);
	float ripple = noise(drift*vec2(1.30,4.48)+vec2(meander,1.42*swell+cross_wave));
	float detail = 1.0-smoothstep(.055,.17,length(fwidth(world)));
	float pool = bank + (meander-.5)*1.82 + (swell-.5)*.64;
	vec3 water = mix(shallows,current_color,smoothstep(.25,2.54,pool));
	water = mix(water,deep_color,.62*smoothstep(1.32,4.55,pool)+.25*band(2.69,pool));
	water += vec3(.035,.053,.04)*(band(.59,swell*.56+cross_wave*.44)-.4);
	float shoal = 1.0-smoothstep(.16,1.38,dist);
	water = mix(water,vec3(.54,.826,.669),shoal*.68);
	// Submerged gravel fades below the channel. It stays on the bed while the current moves.
	vec2 bed = world*1.98 + vec2(.083*swell,.06*ripple);
	bed.x += floor(bed.y)*.5;
	float seed = hash(floor(bed));
	vec2 pebble = fract(bed)-.5+vec2(seed-.5,hash(floor(bed)+5.1)-.5)*.34;
	float radius = length(pebble*vec2(1.15,.89));
	float stones = (1.0-band(.19+.11*seed,radius))*smoothstep(.28,.57,seed);
	water *= 1.0-.21*stones*shoal*detail;
	water *= .78+.22*smoothstep(.05,.39,contact.x);
	// Refracted light on the shallow bed, with broken crests over the deeper flow.
	float net = abs(noise(world*2.18+vec2(swell,.42*ripple))-.5);
	water += vec3(.10,.115,.066)*(1.0-band(.053,net))*shoal*detail;
	float wave = .42*cross_wave+.58*ripple;
	float sparkle = band(.805,wave)*.56 + band(.70,wave)*.21;
	water = mix(water,vec3(.83,.995,1.),sparkle*(.24+.74*detail));

	// A wet edge, then a broken second line, then fragments of trailing foam.
	float fizz = noise(vec2(world.x*4.7,world.y*4.7-t*2.6)+swell);
	float at_rock = 1.0-smoothstep(.08,.46,contact.x);
	float runup = foam_width*(.12+1.2*swell+.49*fizz+.74*at_rock);
	float rim = (1.0-band(0.0,dist-runup))*mix(.22,1.,smoothstep(.24,.55,swell*.69+fizz*.31+at_rock));
	rim *= .7+.3*band(.35,fizz+.25*swell);
	float curl = abs(dist-runup*1.48-.14-.045*sin(t*3.4-river.y*3.2));
	float lace = (1.0-band(.04,curl))*band(.54,fizz*.45+swell*.55);
	float wake = contact.y*(.67+.72*ripple);
	float bubbles = band(.71,fizz*.62+ripple*.38)*(1.0-smoothstep(.07,.66,dist));
	float froth = max(rim,max(lace,wake+bubbles));
	water = mix(water,foam_color,clamp(froth,0.,1.)*(.77+.23*detail));
	float under = smoothstep(rail+.17,rail+.99,abs(world.y-bridge_z)+.25*(ripple-.5));
	water *= mix(vec3(.49,.63,.80),vec3(1.),under);
	ALBEDO = water;
	EMISSION = water*(SKY_FILL+vec3(.02,.056,.065));
}

void light() {
	DIFFUSE_LIGHT += cel_sun(dot(NORMAL,LIGHT),ATTENUATION,LIGHT_COLOR);
}
