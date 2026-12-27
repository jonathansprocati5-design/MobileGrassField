shader_type sky;

// Shader de céu ultra-leve para mobile (apenas 3 amostras de ruído por pixel de céu).
// Contraste nítido entre céu azul, nuvens volumosas iluminadas e sol dourado sem estourar branco.

uniform vec3 sky_top_color : source_color = vec3(0.11, 0.40, 0.82);
uniform vec3 sky_mid_color : source_color = vec3(0.32, 0.64, 0.92);
uniform vec3 sky_horizon_color : source_color = vec3(0.68, 0.84, 0.95);
uniform vec3 ground_bottom_color : source_color = vec3(0.18, 0.34, 0.16);
uniform vec3 ground_horizon_color : source_color = vec3(0.56, 0.74, 0.68);

uniform vec3 sun_core_color : source_color = vec3(1.0, 0.97, 0.84);
uniform vec3 sun_halo_color : source_color = vec3(1.0, 0.78, 0.42);
uniform float sun_glow_strength : hint_range(0.0, 2.0) = 0.85;

uniform vec3 cloud_lit_color : source_color = vec3(0.99, 0.98, 0.95);
uniform vec3 cloud_shadow_color : source_color = vec3(0.48, 0.60, 0.78);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.46;
uniform float cloud_speed : hint_range(0.0, 0.08) = 0.011;
uniform float cloud_scale : hint_range(0.3, 3.0) = 1.05;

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

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(dir, sun_dir), 0.0);

	float up = clamp(dir.y, 0.0, 1.0);
	vec3 sky_col = mix(sky_horizon_color, sky_mid_color, pow(up, 0.50));
	sky_col = mix(sky_col, sky_top_color, pow(up, 1.25));

	// Halo solar controlado (dourado quente ao redor do disco, sem lavar o céu de branco).
	float soft_glow = pow(sun_dot, 10.0) * 0.26;
	float corona = pow(sun_dot, 85.0) * 0.68;
	float sun_disc = smoothstep(0.9985, 0.9994, sun_dot);

	sky_col += sun_halo_color * (soft_glow + corona) * sun_glow_strength;
	sky_col = mix(sky_col, sun_core_color * 1.45, sun_disc);

	// Nuvens estilizadas super leves (2 oitavas + 1 deslocamento de sombra solar).
	if (dir.y > 0.02) {
		vec2 dome_uv = (dir.xz / (dir.y + 0.26)) * cloud_scale;
		vec2 drift = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);

		float n1 = value_noise(dome_uv + drift);
		float n2 = value_noise(dome_uv * 2.35 - drift * 0.6 + vec2(5.2, 3.7));
		float density = n1 * 0.72 + n2 * 0.28;

		float threshold = 1.0 - cloud_coverage;
		float cloud_alpha = smoothstep(threshold - 0.06, threshold + 0.22, density);
		float horizon_fade = smoothstep(0.03, 0.24, dir.y);
		cloud_alpha *= horizon_fade;

		if (cloud_alpha > 0.01) {
			vec2 sun_shift = normalize(sun_dir.xz + vec2(0.0001, 0.0)) * 0.20;
			float n_sun = value_noise(dome_uv + drift + sun_shift);
			float lit = clamp((n1 - n_sun) * 2.6 + 0.58, 0.0, 1.0);

			vec3 cloud_col = mix(cloud_shadow_color, cloud_lit_color, lit);
			float rim = (1.0 - cloud_alpha * 0.5) * pow(sun_dot, 12.0);
			cloud_col += sun_halo_color * rim * 0.65;

			sky_col = mix(sky_col, cloud_col, cloud_alpha * 0.90);
		}
	}

	float down = clamp(-dir.y, 0.0, 1.0);
	vec3 ground_col = mix(ground_horizon_color, ground_bottom_color, pow(down, 0.55));
	COLOR = mix(ground_col, sky_col, smoothstep(-0.03, 0.02, dir.y));
}
