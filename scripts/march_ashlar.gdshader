shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled, specular_disabled;
#include "res://scripts/march_light.gdshaderinc"

uniform vec3 gate;
uniform float walk;
uniform float deck;

// Each marked face is laid in physical units. One surface for the whole rampart.
float stone_id(vec2 cell) {
	vec3 h = fract(cell.xyx * vec3(.1031,.1030,.0973));
	h += dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}

vec3 coursing(vec2 coord, float paving) {
	vec2 grid = coord / mix(vec2(1.34,.66),vec2(1.39,1.18),paving);
	vec2 pixel = max(fwidth(grid),vec2(.0001));
	grid.x += mod(floor(grid.y),2.0)*.5;
	float id = stone_id(floor(grid));
	vec2 side = fract(grid);
	vec2 edge = min(side,1.-side);
	vec2 joint = mix(vec2(.015,.034),vec2(.014),paving);
	vec2 grout = 1.-smoothstep(joint-.56*pixel, joint+.56*pixel, edge);
	vec2 bevel = 1.-smoothstep(joint*1.35-.56*pixel, joint*1.35+.56*pixel,1.-side);
	float fade = 1.-smoothstep(.10,.35,max(pixel.x,pixel.y));
	float lip = max(bevel.y,bevel.x*.6);
	float seam = max(grout.x,grout.y);
	vec3 hue = mix(vec3(.91,.88,.89),vec3(1.045,1.052,1.064),id);
	return hue * (1.+fade*(.105*lip-seam*mix(.24,.31,paving)));
}

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX,1.)).xyz;
	float height = world.y;
	vec3 color = COLOR.rgb;
	if (UV2.x+UV2.y>.5) {
		color *= coursing(UV, UV2.y);
		float foot = smoothstep(.8,4.4,height);
		color *= mix(vec3(.80,.80,.90),vec3(1.025,1.00,.985),foot);
		float radius = length(vec2(world.x,abs(world.z))-gate.xy);
		float cornice = radius<3.68 ? gate.z : (abs(world.z)<gate.y ? deck : walk);
		float shelter = smoothstep(cornice-1.85,cornice-.57,height);
		float corner = 1.-smoothstep(3.28,4.23,radius);
		float joint = smoothstep(.0,.12,abs(radius-3.26)) * corner;
		color *= 1.-UV2.x*(.17*shelter+.19*joint);
		color *= 1.-UV2.y*.105*smoothstep(2.5,3.18,radius)*(1.-smoothstep(3.45,3.8,radius));
	}
	color *= mix(vec3(.67,.65,.74),vec3(1.),smoothstep(0.,.58,height));
	ALBEDO = color;
	EMISSION = (SKY_FILL+vec3(.016,.008,-.025)) * color;
}

void light() {
	float facing = dot(NORMAL,LIGHT);
	DIFFUSE_LIGHT += cel_sun(facing,ATTENUATION,LIGHT_COLOR);
	// Broad warm planes and a restrained reflected band on the stone.
	DIFFUSE_LIGHT += vec3(.12,.10,.068) * max(0.,facing) * ATTENUATION * LIGHT_COLOR / PI;
}
