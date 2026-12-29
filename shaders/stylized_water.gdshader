shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

// Água infinita com ondas Gerstner multi-direcionais, inclinação física para reflexos,
// correnteza, cáusticas em águas rasas, espuma pulsante nas margens e anéis interativos
// ao redor do jogador e da boia de pesca.

uniform sampler2D water_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform int texture_quality_level = 2;

uniform vec3 shallow_color : source_color = vec3(0.16, 0.72, 0.78);
uniform vec3 deep_color : source_color = vec3(0.05, 0.28, 0.52);
uniform vec3 foam_color : source_color = vec3(0.94, 0.98, 1.0);
uniform vec3 sky_reflect_color : source_color = vec3(0.55, 0.78, 0.96);
uniform vec3 sun_glint_color : source_color = vec3(1.0, 0.92, 0.72);
uniform vec3 sun_direction = vec3(0.256, 0.38, -0.889);
uniform vec3 world_origin_offset = vec3(0.0, 0.0, 0.0);
uniform float wave_speed : hint_range(0.0, 3.0) = 1.0;
uniform float water_time = 0.0;

// Interação em tempo real (jogador nadando + boia de pesca)
uniform vec3 player_position = vec3(0.0, 0.0, 0.0);
uniform float player_water_factor = 0.0;
uniform vec3 bobber_position = vec3(0.0, 0.0, 0.0);
uniform float bobber_active = 0.0;
uniform float bobber_bite = 0.0;

varying vec3 v_world_pos;
varying vec3 v_abs_pos;
varying float v_depth;
varying vec2 v_wave_slope;
varying float v_wave_height;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 ap = wp + world_origin_offset;
	float depth_val = clamp(UV.x, 0.0, 1.0);
	float amp_mask = mix(0.28, 1.0, smoothstep(0.0, 0.35, depth_val));
	float t = water_time * wave_speed;

	// 4 ondas direcionais estilo Gerstner (sincronizadas com WorldManager.get_water_wave_y).
	float p1 = dot(ap.xz, vec2(0.42, 0.26)) + t * 1.45;
	float p2 = dot(ap.xz, vec2(-0.34, 0.52)) + t * 1.85;
	float p3 = dot(ap.xz, vec2(0.75, -0.58)) + t * 2.40;
	float p4 = dot(ap.xz, vec2(-0.92, -0.68)) + t * 2.95;

	float h1 = sin(p1) * 0.070;
	float h2 = sin(p2) * 0.048;
	float h3 = sin(p3) * 0.026;
	float h4 = sin(p4) * 0.015;

	float dy = (h1 + h2 + h3 + h4) * amp_mask;
	// Deslocamento horizontal orbital suave para cristas mais naturais.
	float dx = (cos(p1) * 0.036 * 0.85 - cos(p2) * 0.024 * 0.55) * amp_mask;
	float dz = (cos(p1) * 0.036 * 0.52 + cos(p2) * 0.024 * 0.83) * amp_mask;

	// Gradiente analítico da superfície para iluminar cristas e cavados.
	float dhd_x = (cos(p1) * 0.070 * 0.42 - cos(p2) * 0.048 * 0.34 + cos(p3) * 0.026 * 0.75 - cos(p4) * 0.015 * 0.92) * amp_mask;
	float dhd_z = (cos(p1) * 0.070 * 0.26 + cos(p2) * 0.048 * 0.52 - cos(p3) * 0.026 * 0.58 - cos(p4) * 0.015 * 0.68) * amp_mask;

	VERTEX.x += dx;
	VERTEX.y += dy;
	VERTEX.z += dz;
	wp += vec3(dx, dy, dz);
	ap += vec3(dx, dy, dz);

	v_world_pos = wp;
	v_abs_pos = ap;
	v_depth = depth_val;
	v_wave_slope = vec2(dhd_x, dhd_z);
	v_wave_height = dy;
}

void fragment() {
	float t = water_time * wave_speed;
	vec3 n_ws;
	float ripple_bias = 0.0;

	if (texture_quality_level >= 1) {
		// Correnteza principal + contra-ondulação fina.
		vec2 uv1 = v_abs_pos.xz * 0.13 + vec2(t * 0.048, t * 0.030);
		vec2 uv2 = v_abs_pos.xz * 0.22 + vec2(-t * 0.034, t * 0.042);
		vec3 nm1 = texture(water_normal_tex, uv1).rgb * 2.0 - 1.0;
		vec3 nm2 = texture(water_normal_tex, uv2).rgb * 2.0 - 1.0;
		vec2 detail_n = (nm1.xy + nm2.xy) * (texture_quality_level >= 2 ? 0.24 : 0.17);
		vec2 total_slope = v_wave_slope * 1.85 + detail_n;
		n_ws = normalize(vec3(-total_slope.x, 1.0, -total_slope.y));
		ripple_bias = detail_n.x * 3.4 + v_wave_height * 6.0;
	} else {
		float r1 = sin(v_abs_pos.x * 1.9 + t * 1.8 + cos(v_abs_pos.z * 1.6 - t * 1.3));
		float r2 = cos(v_abs_pos.z * 2.3 - t * 1.5 + sin(v_abs_pos.x * 1.8 + t * 1.1));
		n_ws = normalize(vec3(-v_wave_slope.x * 1.5 + r1 * 0.09, 1.0, -v_wave_slope.y * 1.5 + r2 * 0.09));
		ripple_bias = r1 * 1.6;
	}

	// Ondas circulares interativas ao redor do jogador e da boia de pesca.
	float ring_foam = 0.0;
	if (player_water_factor > 0.05) {
		float dp = length(v_world_pos.xz - player_position.xz);
		if (dp < 5.5) {
			float falloff = (1.0 - smoothstep(0.3, 5.5, dp)) * player_water_factor;
			float wave_ring = sin(dp * 6.5 - t * 6.2);
			vec2 dir_p = dp > 0.001 ? (v_world_pos.xz - player_position.xz) / dp : vec2(1.0, 0.0);
			n_ws = normalize(n_ws + vec3(dir_p.x, 0.0, dir_p.y) * wave_ring * 0.22 * falloff);
			ring_foam = max(ring_foam, smoothstep(0.55, 0.96, wave_ring) * falloff * 0.72);
		}
	}
	if (bobber_active > 0.5) {
		float db = length(v_world_pos.xz - bobber_position.xz);
		float max_r = mix(2.6, 4.8, bobber_bite);
		if (db < max_r) {
			float falloff_b = 1.0 - smoothstep(0.08, max_r, db);
			float ring_spd = mix(5.2, 11.5, bobber_bite);
			float ring_b = sin(db * 9.5 - t * ring_spd);
			vec2 dir_b = db > 0.001 ? (v_world_pos.xz - bobber_position.xz) / db : vec2(1.0, 0.0);
			n_ws = normalize(n_ws + vec3(dir_b.x, 0.0, dir_b.y) * ring_b * mix(0.18, 0.42, bobber_bite) * falloff_b);
			ring_foam = max(ring_foam, smoothstep(0.45, 0.92, ring_b) * falloff_b * mix(0.45, 0.95, bobber_bite));
		}
	}

	vec3 view_ws = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 sun_ws = normalize(sun_direction);

	float fresnel = pow(1.0 - clamp(dot(n_ws, view_ws), 0.0, 1.0), 3.0);
	vec3 half_vec = normalize(sun_ws + view_ws);
	float sun_spec = pow(max(dot(n_ws, half_vec), 0.0), 76.0);

	// Cor de profundidade + brilho sutil de cáusticas em águas rasas.
	vec3 water_col = mix(shallow_color, deep_color, smoothstep(0.0, 0.74, v_depth));
	if (texture_quality_level >= 1 && v_depth < 0.72) {
		float c1 = sin(v_abs_pos.x * 2.8 + t * 1.4 + sin(v_abs_pos.z * 2.4 - t * 1.1));
		float c2 = cos(v_abs_pos.z * 3.1 - t * 1.3 + cos(v_abs_pos.x * 2.2 + t * 0.9));
		float caustic = pow(clamp(0.5 + 0.5 * (c1 * c2), 0.0, 1.0), 4.0);
		float shallow_mask = (1.0 - smoothstep(0.05, 0.70, v_depth)) * smoothstep(0.0, 0.06, v_depth);
		water_col += vec3(0.26, 0.46, 0.42) * caustic * shallow_mask * 0.45;
	}

	// Leve clareamento translúcido nas cristas iluminadas pelo sol.
	float crest_glow = smoothstep(0.03, 0.13, v_wave_height);
	water_col = mix(water_col, shallow_color * 1.18, crest_glow * 0.25);

	water_col = mix(water_col, sky_reflect_color, fresnel * 0.58);
	water_col += sun_glint_color * sun_spec * 1.12;

	// Espuma dinâmica batendo e recuando nas margens + cristas brancas + anéis interativos.
	float lap = sin(t * 2.3 + v_abs_pos.x * 0.45 + v_abs_pos.z * 0.35) * 0.035;
	float eff_depth = max(v_depth + lap, 0.0);
	float foam_wave = sin(eff_depth * 28.0 - t * 2.8 + ripple_bias) * 0.5 + 0.5;
	float shore_band = 1.0 - smoothstep(0.02, 0.27, eff_depth);
	float edge_line = 1.0 - smoothstep(0.0, 0.075, eff_depth);
	float crest_foam = smoothstep(0.095, 0.145, v_wave_height) * 0.42;
	float shore_foam = max(max(smoothstep(0.52, 0.88, foam_wave) * shore_band, edge_line * 0.80), max(crest_foam, ring_foam));

	water_col = mix(water_col, foam_color, clamp(shore_foam, 0.0, 0.92));

	ALBEDO = water_col;
	ALPHA = mix(0.74, 0.96, smoothstep(0.0, 0.45, v_depth) + fresnel * 0.26 + ring_foam * 0.2);
}
