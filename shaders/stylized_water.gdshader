shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

uniform vec2 lake_center = vec2(0.0, 0.0);
uniform vec2 lake_radii = vec2(12.5, 10.5);
uniform vec3 shallow_color : source_color = vec3(0.18, 0.68, 0.74);
uniform vec3 deep_color : source_color = vec3(0.06, 0.30, 0.54);
uniform vec3 foam_color : source_color = vec3(0.92, 0.97, 0.99);
uniform vec3 sky_reflect_color : source_color = vec3(0.55, 0.78, 0.96);
uniform vec3 sun_glint_color : source_color = vec3(1.0, 0.92, 0.72);
uniform vec3 sun_direction = vec3(0.24, 0.37, -0.90);
uniform float wave_speed : hint_range(0.0, 3.0) = 1.0;

varying vec3 v_world_pos;
varying float v_sdf;

float calc_lake_sdf(vec2 pos_xz) {
	vec2 d = pos_xz - lake_center;
	float angle = atan(d.y, d.x);
	float organic = 1.0 + 0.10 * sin(angle * 2.0 + 0.4) + 0.06 * cos(angle * 3.0 - 0.8) + 0.04 * sin(angle * 5.0 + 1.2);
	return length(d / (lake_radii * organic)) - 1.0;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(wp.x * 0.9 + TIME * wave_speed) * cos(wp.z * 1.1 - TIME * wave_speed * 0.75);
	VERTEX.y += w * 0.028;
	wp.y += w * 0.028;
	v_world_pos = wp;
	v_sdf = calc_lake_sdf(wp.xz);
}

void fragment() {
	float depth_factor = clamp(-v_sdf * 1.9, 0.0, 1.0);

	// Ondulação super leve (apenas 2 senos) para brilho solar e reflexo do céu na água.
	float t = TIME * wave_speed;
	float r1 = sin(v_world_pos.x * 1.8 + t * 1.5 + cos(v_world_pos.z * 1.5 - t));
	float r2 = cos(v_world_pos.z * 2.2 - t * 1.3 + sin(v_world_pos.x * 1.7 + t * 0.8));

	vec3 n_ws = normalize(vec3(r1 * 0.08, 1.0, r2 * 0.08));
	vec3 view_ws = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 sun_ws = normalize(sun_direction);

	float fresnel = pow(1.0 - clamp(dot(n_ws, view_ws), 0.0, 1.0), 3.0);
	vec3 half_vec = normalize(sun_ws + view_ws);
	float sun_spec = pow(max(dot(n_ws, half_vec), 0.0), 64.0);

	vec3 water_col = mix(shallow_color, deep_color, smoothstep(0.0, 0.72, depth_factor));
	water_col = mix(water_col, sky_reflect_color, fresnel * 0.52);
	water_col += sun_glint_color * sun_spec * 0.95;

	// Espuma delicada contornando a margem do lago.
	float foam_wave = sin(v_sdf * 24.0 - t * 2.0 + r1 * 1.5) * 0.5 + 0.5;
	float shore_foam = smoothstep(0.58, 0.92, foam_wave) * (1.0 - smoothstep(0.0, 0.16, -v_sdf)) * step(v_sdf, 0.03);
	shore_foam = max(shore_foam, smoothstep(-0.04, 0.015, v_sdf) * 0.72);

	water_col = mix(water_col, foam_color, clamp(shore_foam, 0.0, 0.88));

	ALBEDO = water_col;
	ALPHA = mix(0.82, 0.96, smoothstep(0.0, 0.5, depth_factor) + fresnel * 0.25);
}
