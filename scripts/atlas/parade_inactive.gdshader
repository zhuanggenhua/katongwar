shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D sheet : source_color, filter_linear, repeat_disable;

// 沿用驻军分件的 UV、透明边界与姿态，只让禁用队伍降低对比度。
void fragment() {
    vec4 part=texture(sheet,UV)*COLOR;
    vec3 gray=vec3(dot(part.rgb,vec3(.28,.60,.12)));
    ALBEDO=mix(mix(gray,part.rgb,.32),vec3(.87,.93,.84),.42);
    ALPHA=part.a;
    ALPHA_SCISSOR_THRESHOLD=.4;
}
