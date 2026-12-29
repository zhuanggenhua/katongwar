shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;

uniform vec3 paper : source_color = vec3(.941, .957, .894);
uniform vec2 focus=vec2(-10.);
uniform vec2 extent=vec2(.13,.12);

void fragment() {
    vec2 uv=SCREEN_UV;
    vec2 local=(uv-focus)/extent;
    float halo=1.-smoothstep(.34,1.06,length(local));
    float light=1.-smoothstep(.0,.72,distance(uv,vec2(.42,.39)));
    float feather=smoothstep(.125,.24,uv.y)*(1.-smoothstep(.74,.846,uv.y));
    ALBEDO=mix(paper+vec3(.035,.025,.017)*light*feather,vec3(1.,.86,.29),halo*.42);
}
