shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Shader de terreno com cores contínuas de biomas vindas do vertex COLOR (linear),
// mais micro-variação orgânica barata calculada no vertex shader.

varying vec3 v_albedo;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float patch_n = sin(wp.x * 0.17) * cos(wp.z * 0.19) * 0.04;
	v_albedo = clamp(COLOR.rgb * (1.0 + patch_n), 0.0, 1.0);
}

void fragment() {
	ALBEDO = v_albedo;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
