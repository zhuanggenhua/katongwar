shader_type canvas_item;
uniform float amplitude=1.5;
uniform bool banner=false;
void vertex(){
	float wave=sin(TIME*1.64+MODEL_MATRIX[3].x*.021+VERTEX.y*.026);
	if(banner){
		VERTEX.y+=amplitude*smoothstep(.16,1.,UV.x)*sin(TIME*3.6+UV.x*6.+MODEL_MATRIX[3].y);
	}else{
		VERTEX.x+=amplitude*wave*(1.-UV.y);
	}
}
