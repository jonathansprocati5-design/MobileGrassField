shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// Shader texturizado para árvores com folhas reais recortadas por alpha scissor:
// UV2.x < 0.20 => tronco/galhos/cacto (bark_tex * INSTANCE_CUSTOM.rgb)
// UV2.x ~ 0.35 => folha larga (leaf_tex * COLOR.rgb)
// UV2.x ~ 0.68 => agulhas de pinheiro (pine_tex * COLOR.rgb)
// UV2.x > 0.85 => folha de palmeira (palm_tex * COLOR.rgb)
// INSTANCE_CUSTOM.a controla neve nas faces superiores da folhagem.

uniform sampler2D bark_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap;
uniform sampler2D pine_tex : source_color, filter_linear_mipmap;
uniform sampler2D palm_tex : source_color, filter_linear_mipmap;
uniform int texture_quality_level = 2;

uniform int physics_mode = 2;
uniform float sim_time = 0.0;
uniform float wind_speed : hint_range(0.0, 6.0) = 1.9;
uniform float wind_strength : hint_range(0.0, 1.0) = 0.22;
uniform vec3 snow_color : source_color = vec3(0.92, 0.95, 0.98);

varying float v_part;
varying float v_height;
varying vec3 v_bark_col;
varying vec3 v_leaf_col;
varying float v_snow;
varying float v_ny;

void vertex() {
	float part = UV2.x;
	float h_t = clamp(UV2.y, 0.0, 1.0);
	float is_foliage = step(0.20, part);

	if (physics_mode > 0 && is_foliage > 0.5) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float phase = wp.x * 0.28 + wp.z * 0.24;
		float sway = sin(sim_time * wind_speed + phase) * wind_strength * 0.55 * h_t;
		float flutter = 0.0;
		if (physics_mode >= 2) {
			flutter = sin(sim_time * wind_speed * 2.6 + wp.x * 2.1 + wp.y * 1.7) * wind_strength * 0.16;
		}
		VERTEX.x += sway + flutter;
		VERTEX.z += sway * 0.62 - flutter * 0.7;
		VERTEX.y += flutter * 0.28;
	}

	v_part = part;
	v_height = h_t;
	v_bark_col = INSTANCE_CUSTOM.rgb;
	v_leaf_col = COLOR.rgb;
	v_snow = INSTANCE_CUSTOM.a;
	v_ny = NORMAL.y;
}

void fragment() {
	vec3 out_col = vec3(1.0);
	float out_alpha = 1.0;

	if (v_part < 0.20) {
		vec3 b_tex = texture(bark_tex, UV).rgb;
		out_col = b_tex * v_bark_col * mix(0.76, 1.06, v_height);
		out_alpha = 1.0;
	} else {
		vec4 tex_s;
		if (v_part < 0.52) {
			tex_s = texture(leaf_tex, UV);
		} else if (v_part < 0.85) {
			tex_s = texture(pine_tex, UV);
		} else {
			tex_s = texture(palm_tex, UV);
		}
		out_alpha = tex_s.a;
		vec3 tinted = tex_s.rgb * v_leaf_col * mix(0.72, 1.18, v_height);
		float snow_mask = smoothstep(0.30, 0.72, v_ny) * v_snow;
		out_col = mix(tinted, snow_color, snow_mask);
	}

	ALBEDO = out_col;
	ALPHA = out_alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.92;
	METALLIC = 0.0;
}
