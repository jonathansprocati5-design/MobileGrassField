shader_type spatial;
render_mode cull_disabled, unshaded, world_vertex_coords;

// Shader de grama otimizado para GPU mobile com textura de veios da lâmina,
// cores por bioma via MultiMesh COLOR e iluminação solar calculada no vertex shader.

uniform sampler2D blade_tex : source_color, filter_linear_mipmap;
uniform int texture_quality_level = 2;

uniform vec3 sun_tint : source_color = vec3(1.0, 0.92, 0.74);
uniform vec3 ambient_tint : source_color = vec3(0.42, 0.56, 0.62);
uniform vec3 translucency_color : source_color = vec3(0.95, 0.86, 0.34);
uniform vec3 sun_direction = vec3(0.256, 0.38, -0.889);
uniform float color_variation : hint_range(0.0, 0.35) = 0.10;

uniform int physics_mode = 2;
uniform float sim_time = 0.0;
uniform float wind_speed : hint_range(0.0, 6.0) = 1.9;
uniform float wind_strength : hint_range(0.0, 1.0) = 0.22;
uniform float wind_frequency : hint_range(0.05, 1.5) = 0.30;
uniform vec2 wind_direction = vec2(1.0, 0.45);

uniform vec3 player_position = vec3(0.0, 0.0, 0.0);
uniform float interaction_radius : hint_range(0.5, 6.0) = 2.5;
uniform float interaction_strength : hint_range(0.0, 2.0) = 0.80;

varying vec3 v_lit_color;
varying vec2 v_uv;

void vertex() {
	float height = clamp(UV.y, 0.0, 1.0);
	float bend_weight = height * height;

	if (physics_mode > 0) {
		vec2 w_dir = normalize(wind_direction + vec2(0.0001, 0.0));
		float phase = dot(VERTEX.xz, w_dir) * wind_frequency;
		float t = sim_time * wind_speed;

		float displacement = 0.0;
		if (physics_mode == 1) {
			displacement = sin(t + phase) * wind_strength * bend_weight;
		} else {
			float primary_wave = sin(t + phase);
			float gust_wave = sin(t * 0.42 + phase * 0.32) * 0.5 + 0.5;
			float flutter = sin(t * 2.3 + VERTEX.x * 1.9 - VERTEX.z * 1.7) * 0.14;
			displacement = (primary_wave * 0.62 + gust_wave * 0.38 + flutter) * wind_strength * bend_weight;
		}

		VERTEX.x += w_dir.x * displacement;
		VERTEX.z += w_dir.y * displacement;
		VERTEX.y -= abs(displacement) * 0.22;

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

	vec3 tip_col = COLOR.rgb;
	vec3 root_col = tip_col * vec3(0.34, 0.42, 0.34);
	float patch_n = sin(VERTEX.x * 0.15) * cos(VERTEX.z * 0.17) * 0.5 + 0.5;
	vec3 albedo = mix(root_col, tip_col, height);
	float shift = (patch_n - 0.5) * color_variation;
	albedo = clamp(albedo + vec3(shift * 0.7, shift, shift * 0.3), 0.0, 1.0);

	vec3 sun_ws = normalize(sun_direction);
	vec3 view_ws = normalize(CAMERA_POSITION_WORLD - VERTEX);
	float back_light = max(dot(view_ws, -sun_ws), 0.0);
	float sun_wrap = clamp(sun_ws.y * 0.65 + 0.45, 0.0, 1.0);
	float ao = mix(0.58, 1.08, height);

	vec3 light_col = sun_tint * (sun_wrap * ao * 0.92) + ambient_tint * 0.44;
	vec3 translucency = translucency_color * (back_light * back_light * height * 0.34);

	v_lit_color = albedo * light_col + translucency;
	v_uv = vec2(UV.x, 1.0 - UV.y);
}

void fragment() {
	vec3 col = v_lit_color;
	if (texture_quality_level >= 1) {
		vec3 bt = texture(blade_tex, v_uv).rgb;
		col *= mix(vec3(1.0), bt * 1.18, 0.48);
	}
	ALBEDO = col;
}
