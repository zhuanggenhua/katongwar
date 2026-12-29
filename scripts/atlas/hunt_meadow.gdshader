shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
#include "res://scripts/march_light.gdshaderinc"

uniform sampler2D meadow : source_color, filter_linear, repeat_disable;
uniform sampler2D short_grass : source_color, filter_linear, repeat_disable;
varying vec3 ground;

void vertex() {
    ground = VERTEX;
}

// 淡淡的短草跟着坡面透视缩小，远处不留闪烁的小点。
float blades(vec2 p) {
    vec2 cell = p * vec2(1.13, 1.42) + .36 * sin(p.yx * vec2(.75, 1.17));
    vec3 seed = fract(floor(cell).xyx * vec3(.133, .329, .171));
    seed += dot(seed, seed.yzx + 17.7);
    vec3 r = fract((seed.xxy + seed.yxx) * seed.zyx);
    vec2 uv = (fract(cell) - .5 - (r.xy - .5) * .60) * vec2(2.8, 3.4) + .5;
    if (r.z > .5) { uv.x = 1. - uv.x; }
    float inside = step(0., min(uv.x, uv.y)) * step(max(uv.x, uv.y), 1.);
    float fade = 1. - smoothstep(.045, .14, fwidth(cell.y));
    return texture(short_grass, uv).a * inside * fade * (r.z - .5) * smoothstep(.62, .88, seed.x - floor(seed.x));
}

void fragment() {
    // 只取原图集的纯草地块。背坡及坡谷的明暗来自实际高程和受光面。
    vec2 tile = fract((ground.xz + .34 * sin(ground.zx)) / 4.);
    vec3 field = texture(meadow, (vec2(4, 3) + .01 + .98 * tile) * .125).rgb;
    float crest = smoothstep(-2., 2.85, ground.y);
    vec3 grass = mix(vec3(.48, .78, .385), vec3(.82, .918, .43), crest);
    vec2 p = ground.xz;
    float streak = sin(p.x*.74+p.y*1.14) + sin(p.y*2.4-p.x*.56+sin(p.y)) + cos(p.y*4.15+p.x*.46);
    grass += vec3(.036,.026,.012) * (smoothstep(.67,1.3,streak)-.38);
    // 宽阔的光带顺着山脊经过，远端坡面在雾中转蓝。
    float light_band = smoothstep(.6, 1.22, sin(.28*p.x + .24*p.y) + .52*cos(.13*p.x - .82*p.y));
    grass += light_band * vec3(.038,.032,.015);
    float distance_to_eye = length(VERTEX);
    grass = mix(grass, vec3(.46,.665,.85), smoothstep(45., 87., distance_to_eye));
    ALBEDO = mix(grass, field, .16) + vec3(.18, .16, .06) * blades(ground.xz);
    EMISSION = ALBEDO * (SKY_FILL + vec3(.083, .102, .06));
}

void light() {
    float incidence = dot(NORMAL, LIGHT);
    float sun = .57 * smoothstep(.26, .98, incidence)
              + .32 * smoothstep(.515, .59, incidence) + .11 * smoothstep(.77, .855, incidence);
    vec3 radiance = mix(vec3(.018, .214, .419), vec3(.87, .79, .34), sun);
    DIFFUSE_LIGHT += radiance * mix(.15, 1., ATTENUATION) * LIGHT_COLOR / PI;
}
