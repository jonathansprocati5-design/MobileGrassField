shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

// Água infinita por chunk: profundidade normalizada vem gravada em UV.x (0 = margem, 1 = fundo).
uniform vec3 shallow_color : source_color = vec3(0.18, 0.68, 0.74);
uniform vec3 deep_color : source_color = vec3(0.06, 0.30, 0.54);
uniform vec3 foam_color : source_color = vec3(0.92, 0.97, 0.99);
uniform vec3 sky_reflect_color : source_color = vec3(0.55, 0.78, 0.96);
uniform vec3 sun_glint_color : source_color = vec3(1.0, 0.92, 0.72);
uniform vec3 sun_direction = vec3(0.256, 0.38, -0.889);
uniform vec3 world_origin_offset = vec3(0.0, 0.0, 0.0);
uniform float wave_speed : hint_range(0.0, 3.0) = 1.0;

varying vec3 v_world_pos;
varying vec3 v_abs_pos;
varying float v_depth;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 ap = wp + world_origin_offset;
	float w = sin(ap.x * 0.9 + TIME * wave_speed) * cos(ap.z * 1.1 - TIME * wave_speed * 0.75);
	VERTEX.y += w * 0.025;
	wp.y += w * 0.025;
	ap.y += w * 0.025;
	v_world_pos = wp;
	v_abs_pos = ap;
	v_depth = clamp(UV.x, 0.0, 1.0);
}

void fragment() {
	float t = TIME * wave_speed;
	float r1 = sin(v_abs_pos.x * 1.8 + t * 1.5 + cos(v_abs_pos.z * 1.5 - t));
	float r2 = cos(v_abs_pos.z * 2.2 - t * 1.3 + sin(v_abs_pos.x * 1.7 + t * 0.8));

	vec3 n_ws = normalize(vec3(r1 * 0.08, 1.0, r2 * 0.08));
	vec3 view_ws = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 sun_ws = normalize(sun_direction);

	float fresnel = pow(1.0 - clamp(dot(n_ws, view_ws), 0.0, 1.0), 3.0);
	vec3 half_vec = normalize(sun_ws + view_ws);
	float sun_spec = pow(max(dot(n_ws, half_vec), 0.0), 64.0);

	vec3 water_col = mix(shallow_color, deep_color, smoothstep(0.0, 0.72, v_depth));
	water_col = mix(water_col, sky_reflect_color, fresnel * 0.52);
	water_col += sun_glint_color * sun_spec * 0.95;

	float foam_wave = sin(v_depth * 24.0 + t * 2.1 + r1 * 1.5) * 0.5 + 0.5;
	float shore_band = 1.0 - smoothstep(0.02, 0.22, v_depth);
	float edge_line = 1.0 - smoothstep(0.0, 0.06, v_depth);
	float shore_foam = max(smoothstep(0.58, 0.92, foam_wave) * shore_band, edge_line * 0.72);

	water_col = mix(water_col, foam_color, clamp(shore_foam, 0.0, 0.88));

	ALBEDO = water_col;
	ALPHA = mix(0.78, 0.96, smoothstep(0.0, 0.45, v_depth) + fresnel * 0.25);
}
