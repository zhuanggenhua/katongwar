shader_type canvas_item;
render_mode unshaded;

varying vec2 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX,0.0,1.0)).xy;
}

float hash(vec2 p) {
    vec3 q = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
    q += dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}

void fragment() {
    // 水流纵向绕弯。亮纹按水面小片错时出现，使水面在静止镜头下也能读出流向。
    float drift = TIME*11.0;
    float course = world.x + 7.0*sin(world.y/78.0) + 3.0*sin(world.y/39.0);
    vec2 p = vec2(course,world.y-drift);
    vec2 lattice = vec2(55.0,67.0);
    vec2 cell = floor(p/lattice);
    vec2 uv = fract(p/lattice);
    float seed = hash(cell);
    vec2 center = vec2(0.30+0.39*hash(cell+7.0),0.26+0.46*hash(cell+19.0));
    vec2 d = (uv-center)*lattice;
    float length_px = 5.0+10.0*hash(cell+3.0);
    float x = d.x / length_px;
    float slope = 0.25*(hash(cell+12.0)-0.5);
    float crest = d.y - 1.8*x*x - d.x*slope;
    float tips = 1.0-smoothstep(0.40,1.0,abs(x));
    float line = (1.0-smoothstep(0.45,1.65,abs(crest))) * tips;
    float companion = (1.0-smoothstep(0.35,1.30,abs(crest-3.8))) * tips*tips*step(0.67,seed);
    float visible = smoothstep(0.20,0.67,seed) * (0.65+0.35*sin(TIME*0.85+seed*11.0));
    float long_flow = sin(course/17.0 + 0.8*sin(p.y/79.0))*0.5 + 0.5;
    vec3 water = COLOR.rgb * (0.986 + 0.042*smoothstep(0.49,0.75,long_flow));
    COLOR.rgb = mix(water,vec3(0.69,0.86,0.84),0.38*visible*(line+0.63*companion));
}
