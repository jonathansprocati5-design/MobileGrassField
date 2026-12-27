shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec2 lake_center = vec2(12.0, -18.0);
uniform vec2 lake_radii = vec2(12.5, 9.5);
uniform vec3 shallow_color : source_color = vec3(0.20, 0.66, 0.68);
uniform vec3 deep_color : source_color = vec3(0.06, 0.26, 0.44);
uniform vec3 foam_color : source_color = vec3(0.88, 0.95, 0.97);
uniform vec3 sky_reflect_color : source_color = vec3(0.62, 0.80, 0.95);
uniform float wave_speed : hint_range(0.0, 3.0) = 0.95;
uniform float wave_height : hint_range(0.0, 0.15) = 0.035;

varying vec3 v_world_pos;

float lake_sdf(vec2 pos_xz) {
	vec2 d = pos_xz - lake_center;
	float angle = atan(d.y, d.x);
	float organic = 1.0 + 0.14 * sin(angle * 2.0 + 0.5) + 0.08 * cos(angle * 3.0 - 0.9) + 0.05 * sin(angle * 5.0 + 1.4);
	vec2 n = d / (lake_radii * organic);
	return length(n) - 1.0;
}

float ripple_pattern(vec2 p, float t) {
	float r1 = sin(p.x * 2.1 + t * 1.4 + cos(p.y * 1.7 - t * 1.1));
	float r2 = cos(p.y * 2.9 - t * 1.6 + sin(p.x * 2.3 + t * 0.9));
	return (r1 + r2) * 0.5;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(wp.x * 1.1 + TIME * wave_speed) * cos(wp.z * 1.3 - TIME * wave_speed * 0.8);
	VERTEX.y += w * wave_height;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float sdf = lake_sdf(v_world_pos.xz);
	float depth_factor = clamp(-sdf * 1.85, 0.0, 1.0);

	// Ondulações sutis na normal para brilho solar e reflexo do céu na superfície.
	float t = TIME * wave_speed;
	float r_c = ripple_pattern(v_world_pos.xz * 0.9, t);
	float r_x = ripple_pattern((v_world_pos.xz + vec2(0.18, 0.0)) * 0.9, t);
	float r_z = ripple_pattern((v_world_pos.xz + vec2(0.0, 0.18)) * 0.9, t);
	vec3 wave_n = normalize(vec3((r_c - r_x) * 0.35, 1.0, (r_c - r_z) * 0.35));
	NORMAL = normalize((VIEW_MATRIX * vec4(wave_n, 0.0)).xyz);

	// Cor da água por profundidade analítica + Fresnel do céu + espuma suave na margem.
	vec3 water_col = mix(shallow_color, deep_color, smoothstep(0.0, 0.78, depth_factor));
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	water_col = mix(water_col, sky_reflect_color, fresnel * 0.55);

	// Anéis suaves de espuma perto da borda do lago.
	float foam_wave = sin(sdf * 26.0 - TIME * 2.2 + r_c * 2.0) * 0.5 + 0.5;
	float shore_band = 1.0 - smoothstep(-0.14, 0.02, sdf);
	float foam_mask = smoothstep(0.55, 0.92, foam_wave) * (1.0 - smoothstep(0.0, 0.16, -sdf)) * step(sdf, 0.04);
	foam_mask = max(foam_mask, smoothstep(-0.045, 0.015, sdf) * 0.65);

	water_col = mix(water_col, foam_color, clamp(foam_mask, 0.0, 0.85));

	ALBEDO = water_col;
	ROUGHNESS = mix(0.10, 0.45, clamp(foam_mask, 0.0, 1.0));
	METALLIC = 0.05;
	SPECULAR = 0.85;
	ALPHA = mix(0.76, 0.95, smoothstep(0.0, 0.55, depth_factor) + fresnel * 0.35);
	ALPHA = max(ALPHA, shore_band * 0.0);
}
