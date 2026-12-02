shader_type spatial;
render_mode cull_disabled, specular_disabled;

varying vec3 world_point;

void vertex() {
    world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    vec2 p = world_point.xz;
    float channel = smoothstep(0.33, 1.28, abs(p.x));
    float wave = sin(21.0 * p.x + 6.0 * p.y - 1.2 * TIME + sin(p.y * 3.4 - TIME));
    float streak = smoothstep(0.94, 1.0, wave) * smoothstep(0.10, 0.80, sin(p.x * 4.7 - p.y * 9.1 + 0.7 * TIME));
    ALBEDO = mix(vec3(0.075, 0.31, 0.39), vec3(0.17, 0.47, 0.48), channel);
    ALBEDO += vec3(0.22, 0.29, 0.27) * streak * 0.52;
    ROUGHNESS = 0.97;
}