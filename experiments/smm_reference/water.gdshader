shader_type spatial;
render_mode specular_disabled;
uniform sampler2D field_atlas : source_color, filter_linear;
void fragment() {
    // 原Forest_Field水色区，不引入第二套风格。
    ALBEDO = texture(field_atlas,vec2(0.025,0.667)).rgb;
    ROUGHNESS = 0.86;
}
