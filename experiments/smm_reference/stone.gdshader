shader_type spatial;
render_mode specular_disabled;
uniform sampler2D source_stone : source_color,filter_linear;
void fragment() {
    // 参考残墙的实际3D几何适配；材质只采原石块内部、不把透明外轮廓贴成墙。
    ALBEDO = texture(source_stone,vec2(0.37,0.27)+UV*vec2(0.17,0.15)).rgb;
    ROUGHNESS = 1.0;
}
