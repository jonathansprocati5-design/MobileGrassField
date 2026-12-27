shader_type canvas_item;
render_mode blend_add, unshaded;

// Raios de sol otimizados para mobile: 8 amostras com dithering + discard fora do cone do sol
// e limiar calibrado para nunca estourar o céu ou o lago de branco.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;

uniform vec2 sun_screen_pos = vec2(0.58, 0.24);
uniform float sun_visibility : hint_range(0.0, 1.0) = 1.0;

uniform float ray_intensity : hint_range(0.0, 2.0) = 0.55;
uniform float ray_length : hint_range(0.2, 1.5) = 0.72;
uniform float ray_spread : hint_range(0.2, 1.5) = 0.78;
uniform float ray_density : hint_range(0.2, 2.5) = 1.0;
uniform float ray_decay : hint_range(0.75, 0.96) = 0.88;
uniform vec3 ray_color : source_color = vec3(1.0, 0.84, 0.48);

float interleaved_noise(vec2 pos) {
	return fract(52.9829189 * fract(dot(pos, vec2(0.06711056, 0.00583715))));
}

void fragment() {
	if (sun_visibility <= 0.005 || ray_intensity <= 0.005) {
		discard;
	}

	vec2 uv = SCREEN_UV;
	vec2 to_sun = sun_screen_pos - uv;
	float aspect = SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 0.00001);
	vec2 corrected = vec2(to_sun.x * aspect, to_sun.y);
	float dist_to_sun = length(corrected);

	float max_radius = 0.88 * ray_spread;
	if (dist_to_sun >= max_radius) {
		discard;
	}

	float spread_mask = 1.0 - smoothstep(0.04, max_radius, dist_to_sun);
	spread_mask *= spread_mask;

	const int SAMPLES = 8;
	vec2 step_uv = (to_sun * ray_length) / float(SAMPLES);
	float jitter = interleaved_noise(FRAGCOORD.xy);
	vec2 sample_uv = uv + step_uv * jitter;

	float illum = 0.0;
	float weight = 1.0;

	for (int i = 0; i < SAMPLES; i++) {
		vec2 clamped_uv = clamp(sample_uv, vec2(0.002), vec2(0.998));
		vec3 sc = texture(screen_texture, clamped_uv).rgb;

		// Apenas o núcleo solar e frestas muito iluminadas geram feixes;
		// nuvens, pedras, colinas e grama bloqueiam os raios de forma visível.
		float lum = dot(sc, vec3(0.299, 0.587, 0.114));
		float bright_pass = smoothstep(0.84, 1.32, lum);

		illum += bright_pass * weight;
		weight *= ray_decay;
		sample_uv += step_uv;
	}

	illum /= float(SAMPLES);

	// Feixes radiais sutis que interagem com as bordas de nuvens e terreno.
	float angle = atan(corrected.y, corrected.x);
	float shafts = sin(angle * (10.0 * ray_density) + TIME * 0.20) * 0.5 + 0.5;
	float fine = cos(angle * (19.0 * ray_density) - TIME * 0.12) * 0.5 + 0.5;
	float beam_mod = mix(0.45, 1.30, shafts * 0.65 + fine * 0.35);

	float strength = min(illum * beam_mod * spread_mask * ray_intensity * sun_visibility, 0.52);
	COLOR = vec4(ray_color * strength, 1.0);
}
