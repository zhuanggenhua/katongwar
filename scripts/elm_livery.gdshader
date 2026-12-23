shader_type canvas_item;
// Palette shift only the coloured fills on the original helmet and coat.
uniform vec3 dye : source_color;
void fragment(){
	float value=max(max(COLOR.r,COLOR.g),COLOR.b);
	float chroma=value-min(min(COLOR.r,COLOR.g),COLOR.b);
	float k=smoothstep(.12,.40,chroma)*smoothstep(.17,.52,value);
	vec3 pigment=dye*value+vec3(.23)*smoothstep(.78,1.,value);
	COLOR.rgb=mix(COLOR.rgb,pigment,k*.82);
}
