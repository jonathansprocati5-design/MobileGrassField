shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Shader de terreno texturizado com 4 mapas seamless (grama, areia, rocha, neve)
// multiplicados pelas cores contínuas de biomas (vertex COLOR linear).

uniform sampler2D tex_grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_sand : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_rock : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_snow : source_color, filter_linear_mipmap, repeat_enable;
uniform int texture_quality_level = 2;
uniform vec3 world_origin_offset = vec3(0.0, 0.0, 0.0);

varying vec3 v_biome_color;
varying vec2 v_tex_uv;
varying vec2 v_weights; // x = areia, y = neve
varying float v_normal_y;
varying float v_cam_dist;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 abs_p = wp + world_origin_offset;
	float patch_n = sin(abs_p.x * 0.14) * cos(abs_p.z * 0.16) * 0.05;
	v_biome_color = clamp(COLOR.rgb * (1.0 + patch_n), 0.0, 1.0);
	v_tex_uv = UV;
	v_weights = UV2;
	v_normal_y = NORMAL.y;
	v_cam_dist = length(CAMERA_POSITION_WORLD - wp);
}

void fragment() {
	vec3 detail_tex;
	if (texture_quality_level <= 0) {
		detail_tex = texture(tex_grass, v_tex_uv).rgb;
	} else {
		float w_sand = clamp(v_weights.x, 0.0, 1.0);
		float force_rock = clamp(-v_weights.x, 0.0, 1.0);
		float w_snow = clamp(v_weights.y, 0.0, 1.0) * (1.0 - force_rock);
		float w_rock = max(clamp((0.82 - v_normal_y) / 0.24, 0.0, 1.0), force_rock);
		float w_grass = max(1.0 - max(w_sand, max(w_snow, w_rock)), 0.0);

		float sum_w = max(w_grass + w_sand + w_rock + w_snow, 0.001);
		w_grass /= sum_w;
		w_sand /= sum_w;
		w_rock /= sum_w;
		w_snow /= sum_w;

		vec3 c_g = texture(tex_grass, v_tex_uv).rgb;
		vec3 c_s = texture(tex_sand, v_tex_uv * 1.15).rgb;
		vec3 c_r = texture(tex_rock, v_tex_uv * 0.85).rgb;
		vec3 c_n = texture(tex_snow, v_tex_uv * 0.90).rgb;
		detail_tex = c_g * w_grass + c_s * w_sand + c_r * w_rock + c_n * w_snow;

		if (texture_quality_level >= 2) {
			float close_fade = 1.0 - smoothstep(10.0, 30.0, v_cam_dist);
			if (close_fade > 0.01) {
				vec3 micro = texture(tex_grass, v_tex_uv * 2.85 + vec2(0.37, 0.61)).rgb;
				detail_tex = mix(detail_tex, detail_tex * mix(vec3(0.86), vec3(1.16), micro), 0.55 * close_fade);
			}
		}
	}

	// Mantém boa luminosidade para preservar as cores vibrantes de cada bioma.
	vec3 boosted = mix(vec3(0.72), vec3(1.12), detail_tex);
	ALBEDO = clamp(v_biome_color * boosted, 0.0, 1.0);
	ROUGHNESS = 0.96;
	METALLIC = 0.0;
}
