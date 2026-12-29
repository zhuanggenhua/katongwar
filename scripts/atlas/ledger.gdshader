shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D impression : source_color, filter_linear, repeat_disable;

void fragment() {
    vec4 page = texture(impression,UV);
    if (page.a < .55) { discard; }
    ALBEDO = page.rgb;
}
