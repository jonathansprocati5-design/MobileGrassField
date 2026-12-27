shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, world_vertex_coords;

uniform vec3 base_color : source_color = vec3(0.13, 0.32, 0.11);
uniform vec3 tip_color : source_color = vec3(0.52, 0.80, 0.25);
uniform vec3 translucency_color : source_color = vec3(0.95, 0.84, 0.36);
uniform float color_variation : hint_range(0.0, 0.35) = 0.14;

// Modo de simulação física da grama: 0 = Estática, 1 = Vento Leve, 2 = Completa (Vento + Rajadas + Interação)
uniform int physics_mode = 2;
uniform float sim_time = 0.0;
uniform float wind_speed : hint_range(0.0, 6.0) = 1.9;
uniform float wind_strength : hint_range(0.0, 1.0) = 0.22;
uniform float wind_frequency : hint_range(0.05, 1.5) = 0.30;
uniform vec2 wind_direction = vec2(1.0, 0.45);

uniform vec3 player_position = vec3(0.0, 0.0, 0.0);
uniform float interaction_radius : hint_range(0.5, 6.0) = 2.5;
uniform float interaction_strength : hint_range(0.0, 2.0) = 0.80;

varying float v_height;
varying float v_patch;

void vertex() {
	float height = clamp(UV.y, 0.0, 1.0);
	float bend_weight = height * height;

	if (physics_mode > 0) {
		vec2 w_dir = normalize(wind_direction + vec2(0.0001, 0.0));
		float phase = dot(VERTEX.xz, w_dir) * wind_frequency;
		float t = sim_time * wind_speed;

		float displacement = 0.0;
		if (physics_mode == 1) {
			// Simulação leve: apenas 1 onda senoidal simples.
			displacement = sin(t + phase) * wind_strength * bend_weight;
		} else {
			// Simulação completa: onda principal + rajadas + micro-turbulência lateral.
			float primary_wave = sin(t + phase);
			float gust_wave = sin(t * 0.42 + phase * 0.32) * 0.5 + 0.5;
			float flutter = sin(t * 2.3 + VERTEX.x * 1.9 - VERTEX.z * 1.7) * 0.16;
			displacement = (primary_wave * 0.62 + gust_wave * 0.38 + flutter) * wind_strength * bend_weight;
		}

		VERTEX.x += w_dir.x * displacement;
		VERTEX.z += w_dir.y * displacement;
		VERTEX.y -= abs(displacement) * 0.22;

		// Dobra física interativa afastando a grama quando o jogador caminha por perto.
		if (physics_mode >= 2 && interaction_strength > 0.001) {
			vec2 to_grass = VERTEX.xz - player_position.xz;
			float dist = length(to_grass);
			if (dist < interaction_radius) {
				float push = 1.0 - smoothstep(0.15, interaction_radius, dist);
				push = push * push * interaction_strength * bend_weight;
				vec2 push_dir = dist > 0.001 ? (to_grass / dist) : vec2(1.0, 0.0);
				VERTEX.x += push_dir.x * push * 0.72;
				VERTEX.z += push_dir.y * push * 0.72;
				VERTEX.y -= push * 0.36;
			}
		}
	}

	NORMAL = vec3(0.0, 1.0, 0.0);

	v_height = height;
	v_patch = sin(VERTEX.x * 0.16) * cos(VERTEX.z * 0.18) * 0.5 + 0.5;
}

void fragment() {
	vec3 albedo = mix(base_color, tip_color, v_height);
	float patch_shift = (v_patch - 0.5) * color_variation;
	albedo = clamp(albedo + vec3(patch_shift * 0.7, patch_shift, patch_shift * 0.3), 0.0, 1.0);

	ALBEDO = albedo;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	BACKLIGHT = translucency_color * (v_height * 0.55);
}
