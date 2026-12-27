shader_type canvas_item;
render_mode blend_add, unshaded;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;

uniform vec2 sun_screen_pos = vec2(0.62, 0.28);
uniform float sun_visibility : hint_range(0.0, 1.0) = 1.0;

uniform float ray_intensity : hint_range(0.0, 2.5) = 0.85;
uniform float ray_length : hint_range(0.2, 1.6) = 0.85;
uniform float ray_spread : hint_range(0.2, 1.6) = 0.95;
uniform float ray_density : hint_range(0.2, 2.5) = 1.0;
uniform float ray_decay : hint_range(0.80, 0.99) = 0.92;
uniform vec3 ray_color : source_color = vec3(1.0, 0.85, 0.52);

float interleaved_noise(vec2 pos) {
	return fract(52.9829189 * fract(dot(pos, vec2(0.06711056, 0.00583715))));
}

void fragment() {
	if (sun_visibility <= 0.005 || ray_intensity <= 0.005) {
		COLOR = vec4(0.0);
	} else {
		vec2 uv = SCREEN_UV;
		vec2 to_sun = sun_screen_pos - uv;
		float aspect = SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 0.00001);
		vec2 corrected_delta = vec2(to_sun.x * aspect, to_sun.y);
		float dist_to_sun = length(corrected_delta);

		// Máscara radial suave controlada por ray_spread.
		float spread_mask = 1.0 - smoothstep(0.0, 1.25 * ray_spread, dist_to_sun);

		if (spread_mask <= 0.001) {
			COLOR = vec4(0.0);
		} else {
			const int SAMPLES = 18;
			vec2 step_uv = (to_sun * ray_length) / float(SAMPLES);

			// Dithering por pixel elimina faixas visíveis mantendo apenas 18 amostras leves para mobile.
			float jitter = interleaved_noise(FRAGCOORD.xy);
			vec2 sample_uv = uv + step_uv * jitter;

			float illum = 0.0;
			float weight = 1.0;

			for (int i = 0; i < SAMPLES; i++) {
				vec2 clamped_uv = clamp(sample_uv, vec2(0.002), vec2(0.998));
				vec3 sc = texture(screen_texture, clamped_uv).rgb;

				// Objetos escuros (pedras, colinas, grama, nuvens espessas) bloqueiam o feixe;
				// frestas de céu brilhante e o disco solar deixam a luz passar.
				float lum = dot(sc, vec3(0.299, 0.587, 0.114));
				float sky_pass = smoothstep(0.64, 1.12, lum);

				illum += sky_pass * weight;
				weight *= ray_decay;
				sample_uv += step_uv;
			}

			illum /= float(SAMPLES);

			// Modulação orgânica de feixes crepusculares ao redor do ângulo do sol.
			float angle = atan(corrected_delta.y, corrected_delta.x);
			float shafts = sin(angle * (9.0 * ray_density) + TIME * 0.22) * 0.5 + 0.5;
			float fine_shafts = cos(angle * (17.0 * ray_density) - TIME * 0.14) * 0.5 + 0.5;
			float beam_pattern = mix(0.68, 1.28, shafts * 0.65 + fine_shafts * 0.35);

			float final_strength = illum * beam_pattern * spread_mask * ray_intensity * sun_visibility;
			COLOR = vec4(ray_color * final_strength, 1.0);
		}
	}
}
