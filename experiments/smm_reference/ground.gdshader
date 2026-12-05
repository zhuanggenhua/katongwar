shader_type spatial;
render_mode specular_disabled;

uniform sampler2D field_atlas : source_color, filter_linear_mipmap;
uniform sampler2D road_atlas : source_color, filter_linear_mipmap;
uniform sampler2D layout_mask : filter_linear,repeat_disable;
uniform vec4 world_bounds = vec4(-90.0,-60.0,180.0,120.0);
varying vec2 ground_position;
varying float terrain_height;

void vertex() {
    ground_position = (MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
    terrain_height = (MODEL_MATRIX*vec4(VERTEX,1.0)).y;
}
void fragment() {
    vec2 map_uv = (ground_position-world_bounds.xy)/world_bounds.zw;
    vec3 layout = texture(layout_mask,clamp(map_uv,vec2(0.001),vec2(0.999))).rgb;
    vec2 outside = max(max(world_bounds.xy-ground_position,ground_position-world_bounds.xy-world_bounds.zw),vec2(0.0));
    float exterior = length(outside);
    float far_dirt = smoothstep(0.42,0.66,sin(ground_position.x*0.018+sin(ground_position.y*0.022))*sin(ground_position.y*0.025-ground_position.x*0.014));
    float far_shade = (0.5+0.5*sin(ground_position.x*0.08+sin(ground_position.y*0.11)))*0.6;
    float far_bank = smoothstep(-2.5,-0.9,terrain_height)*(1.0-smoothstep(0.0,0.25,terrain_height));
    // 参考功能mask只负责原180×120区域；远景是真实地形，不重复原功能图。
    layout = mix(vec3(far_dirt,far_shade,far_bank),layout,1.0-smoothstep(0.0,18.0,exterior));
    // 逐像素核对的全不透明纯草区域(0,768,384,128)，土纹(112,120,460,460)。
    vec2 grass_uv = vec2(0.0,0.375)+fract(ground_position/13.0)*vec2(0.1875,0.0625);
    vec2 soil_uv = vec2(112.0,120.0)/2048.0+fract(ground_position/17.0)*vec2(460.0/2048.0);
    vec3 grass = texture(field_atlas,grass_uv).rgb;
    vec3 soil = texture(road_atlas,soil_uv).rgb;
    vec3 shade = texture(field_atlas,vec2(0.061,0.310)).rgb;
    vec3 sunlit = texture(field_atlas,vec2(0.557,0.433)).rgb;
    grass += (shade-sunlit)*layout.g*0.60;
    vec3 bank = texture(field_atlas,vec2(0.125,0.125)).rgb;
    ALBEDO = mix(mix(grass,soil,layout.r),bank,layout.b*0.82);
    ROUGHNESS = 1.0;
}
