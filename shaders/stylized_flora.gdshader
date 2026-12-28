shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// Shader dedicado para flora secundária (flores, arbustos folhosos, cogumelos e vitórias-régias).
// UV2.x < 0.20 => caule/haste (INSTANCE_CUSTOM.rgb)
// UV2.x ~ 0.35 => pétala/chapéu/vitória-régia (COLOR.rgb)
// UV2.x > 0.70 => cartão folhoso com alpha scissor (arbusto com leaf_tex)

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap;
uniform int physics_mode = 2;
uniform float sim_time = 0.0;
uniform float wind_speed : hint_range(0.0, 6.0) = 1.9;
uniform float wind_strength : hint_range(0.0, 1.0) = 0.22;

varying float v_part;
varying float v_height;
varying vec3 v_col;

void vertex() {
	float part = UV2.x;
	float h_t = clamp(UV2.y, 0.0, 1.0);

	if (physics_mode > 0 && h_t > 0.08) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float sway = sin(sim_time * wind_speed * 1.15 + wp.x * 0.45 + wp.z * 0.4) * wind_strength * 0.32 * h_t;
		VERTEX.x += sway;
		VERTEX.z += sway * 0.5;
	}

	v_part = part;
	v_height = h_t;
	v_col = part < 0.20 ? INSTANCE_CUSTOM.rgb : COLOR.rgb;
}

void fragment() {
	vec3 out_col = v_col * mix(0.80, 1.12, v_height);
	float out_alpha = 1.0;

	if (v_part > 0.70) {
		vec4 ts = texture(leaf_tex, UV);
		out_col = ts.rgb * v_col * mix(0.75, 1.16, v_height);
		out_alpha = ts.a;
	}

	ALBEDO = out_col;
	ALPHA = out_alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.94;
	METALLIC = 0.0;
}
