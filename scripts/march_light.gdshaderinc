// East March, Compatibility renderer. The shared sky fill is added once in
// fragment(), never once per light. Shadowed surfaces keep a cool violet tint.
const vec3 SKY_FILL = vec3(0.423, 0.462, 0.64);

vec3 cel_sun(float facing, float visibility, vec3 radiance) {
	float amount = max(facing, 0.0) * smoothstep(0.16, 0.76, visibility);
	float half_tone = smoothstep(0.095, 0.127, amount);
	float lit = smoothstep(0.508, 0.54, amount);
	vec3 bands = vec3(0.285, 0.239, 0.15) * half_tone
			   + vec3(0.235, 0.236, 0.17) * lit;
	return bands * radiance / PI;
}
