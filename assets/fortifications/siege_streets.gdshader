shader_type canvas_item;
render_mode unshaded;

uniform bool paved = false;
uniform float paved_opacity : hint_range(0.0,1.0) = 0.94;
varying float ground_distance;

float cell_hash(vec2 cell) {
    vec3 p = fract(cell.xyx * vec3(0.1031,0.1030,0.0973));
    p += dot(p,p.yzx+33.33);
    return fract((p.x+p.y)*p.z);
}

float patch(vec2 point) {
    vec2 cell = floor(point);
    vec2 f = fract(point);
    f = f*f*(3.0-2.0*f);
    return mix(mix(cell_hash(cell),cell_hash(cell+vec2(1,0)),f.x),
               mix(cell_hash(cell+vec2(0,1)),cell_hash(cell+vec2(1)),f.x),f.y);
}

void vertex() {
    ground_distance = (COLOR.r - 0.5) * 48.0;
}

void fragment() {
    vec2 world = UV;
    float wide = patch(world/30.0);
    float chips = patch(world/5.0);
    float edge = ground_distance + (wide-0.5)*12.0 + (chips-0.5)*6.0;
    // 土和石都从原厂 8×8 图集的完整中心格采样。全图保持同一块石头尺度。
    vec2 tile = paved ? vec2(88.0,71.0) : vec2(85.0,68.0);
    vec2 atlas_uv = (vec2(1.0) + (fract(world/tile)*253.0+1.5)/256.0)/8.0;
    vec4 ink = texture(TEXTURE, fract(world / (paved ? vec2(150.0) : vec2(320.0))));
    if (paved) {
        ink.a *= smoothstep(-4.0,13.0,edge) * paved_opacity;
    } else {
        float verge = (1.0-smoothstep(1.0,12.0,edge)) * (0.28+wide*0.46);
        ink.rgb *= mix(vec3(1.0),vec3(0.87,0.90,0.76),verge);
        ink.rgb *= 0.966 + 0.05*smoothstep(0.25,0.69,patch(world/49.0)) + 0.015*chips;
        ink.a *= smoothstep(-1.0,1.3,edge);
    }
    COLOR = ink;
}
