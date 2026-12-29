shader_type canvas_item;
// 名册会放大分件。沿一个源像素的邻域收紧墨线，保持动画的透明边和原有染色。
varying vec4 tint;
void vertex() {
    tint = COLOR;
}

void fragment() {
    vec2 dx = vec2(TEXTURE_PIXEL_SIZE.x, 0.0);
    vec2 dy = vec2(0.0, TEXTURE_PIXEL_SIZE.y);
    vec4 c = texture(TEXTURE, UV);
    vec4 mean = (texture(TEXTURE, UV + dx) + texture(TEXTURE, UV - dx)
        + texture(TEXTURE, UV + dy) + texture(TEXTURE, UV - dy)) * 0.25;
    c.rgb = clamp(c.rgb + 0.68 * (c.rgb - mean.rgb), vec3(0.0), vec3(1.0));
    c.a = smoothstep(0.17, 0.83, c.a);
    COLOR = c * tint;
}
