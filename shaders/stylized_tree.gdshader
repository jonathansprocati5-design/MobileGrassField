shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Shader unificado e leve para árvores low-poly instanciadas (carvalho, acácia, pinheiro e cacto).
// UV.x < 0.5 => tronco (cor em INSTANCE_CUSTOM.rgb); UV.x >= 0.5 => copa/cacto (cor em COLOR.rgb).
// INSTANCE_CUSTOM.a controla a intensidade de neve nas faces superiores da copa.

uniform int physics_mode = 2;
uniform float sim_time = 0.0;
uniform float wind_speed : hint_range(0.0, 6.0) = 1.9;
uniform float wind_strength : hint_range(0.0, 1.0) = 0.22;
uniform vec3 snow_color : source_color = vec3(0.92, 0.95, 0.98);

varying vec3 v_albedo;

void vertex() {
	float is_canopy = step(0.5, UV.x);
	float h_t = clamp(UV.y, 0.0, 1.0);

	if (physics_mode > 0 && is_canopy > 0.5) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float phase = wp.x * 0.25 + wp.z * 0.21;
		float sway = sin(sim_time * wind_speed + phase) * wind_strength * 0.45 * h_t;
		VERTEX.x += sway;
		VERTEX.z += sway * 0.55;
	}

	vec3 bark_col = INSTANCE_CUSTOM.rgb * mix(0.75, 1.0, h_t);
	vec3 leaf_col = COLOR.rgb * mix(0.76, 1.12, h_t);

	float snow_mask = smoothstep(0.32, 0.72, NORMAL.y) * INSTANCE_CUSTOM.a;
	leaf_col = mix(leaf_col, snow_color, snow_mask);

	v_albedo = mix(bark_col, leaf_col, is_canopy);
}

void fragment() {
	ALBEDO = v_albedo;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
