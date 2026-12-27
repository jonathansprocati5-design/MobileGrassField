shader_type sky;

uniform vec3 sky_top_color : source_color = vec3(0.18, 0.48, 0.86);
uniform vec3 sky_mid_color : source_color = vec3(0.46, 0.74, 0.95);
uniform vec3 sky_horizon_color : source_color = vec3(0.86, 0.92, 0.96);
uniform vec3 ground_bottom_color : source_color = vec3(0.20, 0.34, 0.18);
uniform vec3 ground_horizon_color : source_color = vec3(0.66, 0.78, 0.72);

uniform vec3 sun_core_color : source_color = vec3(1.0, 0.98, 0.88);
uniform vec3 sun_halo_color : source_color = vec3(1.0, 0.78, 0.44);
uniform float sun_glow_strength : hint_range(0.0, 2.5) = 1.15;

uniform vec3 cloud_lit_color : source_color = vec3(1.0, 0.98, 0.94);
uniform vec3 cloud_shadow_color : source_color = vec3(0.56, 0.67, 0.82);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.48;
uniform float cloud_speed : hint_range(0.0, 0.08) = 0.012;
uniform float cloud_scale : hint_range(0.3, 3.0) = 1.15;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));

	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float cloud_fbm(vec2 p) {
	float value = 0.0;
	float amp = 0.52;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		value += amp * value_noise(p);
		p = rot * p * 2.04 + vec2(7.3, 4.1);
		amp *= 0.48;
	}
	return value;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(dir, sun_dir), 0.0);

	// Gradiente atmosférico suave do zênite ao horizonte e chão.
	float up = clamp(dir.y, 0.0, 1.0);
	vec3 upper_sky = mix(sky_horizon_color, sky_mid_color, pow(up, 0.45));
	upper_sky = mix(upper_sky, sky_top_color, pow(up, 1.25));

	// Brilho atmosférico dourado (Mie scattering) aquecendo o céu ao redor do sol.
	float horizon_haze = pow(1.0 - up, 3.2);
	float wide_glow = pow(sun_dot, 5.0) * (0.40 + 0.35 * horizon_haze);
	float mid_glow = pow(sun_dot, 28.0) * 0.62;
	float inner_corona = pow(sun_dot, 190.0) * 1.45;
	float sun_disc = smoothstep(0.9983, 0.9995, sun_dot);

	vec3 sky_col = upper_sky;
	sky_col += sun_halo_color * (wide_glow + mid_glow) * sun_glow_strength;
	sky_col += mix(sun_halo_color, sun_core_color, 0.65) * inner_corona * sun_glow_strength;
	sky_col = mix(sky_col, sun_core_color * 2.4, sun_disc);

	// Nuvens estilizadas em camadas com iluminação direcional e borda dourada perto do sol.
	if (dir.y > 0.01) {
		vec2 dome_uv = (dir.xz / (dir.y + 0.24)) * cloud_scale;
		vec2 drift = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.38);

		float n_main = cloud_fbm(dome_uv + drift);
		float n_detail = cloud_fbm(dome_uv * 2.15 - drift * 0.65);
		float density_raw = n_main * 0.78 + n_detail * 0.22;

		float threshold = 1.0 - cloud_coverage;
		float cloud_alpha = smoothstep(threshold - 0.08, threshold + 0.24, density_raw);

		// Desaparece suavemente na linha do horizonte para evitar serrilhado distante.
		float horizon_fade = smoothstep(0.02, 0.24, dir.y);
		cloud_alpha *= horizon_fade;

		if (cloud_alpha > 0.005) {
			// Auto-sombreamento barato deslocando a amostra na direção do sol.
			vec2 sun_offset = normalize(sun_dir.xz + vec2(0.0001, 0.0)) * 0.16;
			float n_towards_sun = cloud_fbm(dome_uv + drift + sun_offset);
			float lit_factor = clamp((density_raw - n_towards_sun) * 3.2 + 0.62, 0.0, 1.0);

			vec3 cloud_col = mix(cloud_shadow_color, cloud_lit_color, lit_factor);

			// Borda iluminada (silver lining) quando nuvens passam próximas ao sol.
			float rim = (1.0 - cloud_alpha * 0.55) * pow(sun_dot, 8.0);
			cloud_col += sun_halo_color * rim * 0.95;

			// Suaviza nuvens distantes misturando levemente com a cor do horizonte.
			cloud_col = mix(sky_horizon_color + sun_halo_color * wide_glow * 0.5, cloud_col, horizon_fade);

			// Se uma nuvem densa passar na frente do disco solar, ela atenua o núcleo suavemente.
			sky_col = mix(sky_col, cloud_col, cloud_alpha * 0.92);
		}
	}

	// Hemisfério inferior (abaixo do horizonte) para reflexões ambientes coerentes.
	float down = clamp(-dir.y, 0.0, 1.0);
	vec3 ground_col = mix(ground_horizon_color, ground_bottom_color, pow(down, 0.55));
	float horizon_blend = smoothstep(-0.04, 0.03, dir.y);

	COLOR = mix(ground_col, sky_col, horizon_blend);
}
