shader_type spatial;
render_mode unshaded;
uniform sampler2D meadow : source_color, repeat_enable, filter_linear;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world.xz;
	// Break up the spacing of the small grass marks without changing the tile edges.
	vec2 drift = vec2(sin(p.y * 0.69 + sin(p.x*0.43)), cos(p.x * 0.51 + sin(p.y*0.36)));
	vec3 turf = texture(meadow, (p + drift*0.86) / 16.0).rgb;
	float sun = 0.5 + 0.25*sin(p.x*0.27 + sin(p.y*0.7)) + 0.25*cos(p.y*0.53+p.x*0.14);
	turf *= mix(vec3(0.90,0.94,0.99),vec3(1.25,1.16,1.03),sun);
	turf = mix(turf,vec3(0.49,0.72,0.64),smoothstep(5.0,75.0,-p.y)*0.85);
	// A cooler verge frames the sunlit playable strip.
	float verge = smoothstep(0.44, 0.85, abs(p.x) / max(2.0, 22.0-p.y));
	turf *= mix(vec3(1.0), vec3(0.74,0.88,0.93), verge);
	ALBEDO = turf;
}
