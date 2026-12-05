shader_type canvas_item;
render_mode unshaded;

varying vec2 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX,0.0,1.0)).xy;
}

void fragment() {
    vec4 grass = texture(TEXTURE,UV);
    // 原图中草场的阴、阳两种绿，保留图块本身的碎叶笔触。
    vec3 shaded = texture(TEXTURE,vec2(0.061,0.310)).rgb;
    vec3 open = texture(TEXTURE,vec2(0.557,0.433)).rgb;
    float bank_axis = 32.0*sin(world.y/275.0) + 50.0*sin(world.y/600.0);
    float bank_margin = abs(world.x-bank_axis) + 25.0*sin(world.y/61.0);
    float bank_grass = 1.0-smoothstep(154.0,306.0,bank_margin);
    float windbreak = -510.0 + sin(world.x/121.0)*43.0 + sin(world.x/59.0)*11.0;
    float tree_line = 1.0-smoothstep(windbreak,windbreak+138.0,world.y);
    float dry_slope = smoothstep(265.0,585.0,world.y+sin(world.x/117.0)*53.0);
    float sun = 0.5 + 0.5*sin(world.x/180.0 + 0.65*sin(world.y/104.0));
    grass.rgb += (shaded-open) * (0.66*bank_grass + 0.32*tree_line);
    grass.rgb += vec3(0.050,0.024,-0.009)*dry_slope*(0.50+0.50*sun);
    COLOR = grass;
}
