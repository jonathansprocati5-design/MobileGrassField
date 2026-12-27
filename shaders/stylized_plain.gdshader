shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Shader de terreno com cores contínuas de biomas (vertex COLOR linear),
// micro-detalhe procedural barato perto da câmera e suporte a Floating Origin.

uniform vec3 world_origin_offset = vec3(0.0, 0.0, 0.0);

varying vec3 v_albedo;
varying vec2 v_abs_xz;
varying float v_cam_dist;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 abs_p = wp + world_origin_offset;
	float patch_n = sin(abs_p.x * 0.17) * cos(abs_p.z * 0.19) * 0.04;
	v_albedo = clamp(COLOR.rgb * (1.0 + patch_n), 0.0, 1.0);
	v_abs_xz = abs_p.xz;
	v_cam_dist = length(CAMERA_POSITION_WORLD - wp);
}

void fragment() {
	vec3 col = v_albedo;
	// Micro-detalhe procedural barato sem texturas/VRAM, com fade suave após 28m.
	float detail_fade = 1.0 - smoothstep(10.0, 28.0, v_cam_dist);
	if (detail_fade > 0.01) {
		float g1 = sin(v_abs_xz.x * 2.7 + sin(v_abs_xz.y * 1.9));
		float g2 = cos(v_abs_xz.y * 3.1 - cos(v_abs_xz.x * 2.3));
		float micro = (g1 * g2) * 0.075 * detail_fade;
		col = clamp(col * (1.0 + micro), 0.0, 1.0);
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
