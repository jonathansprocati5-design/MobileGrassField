shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec3 grass_color_a : source_color = vec3(0.17, 0.39, 0.14);
uniform vec3 grass_color_b : source_color = vec3(0.27, 0.50, 0.18);
uniform vec3 earth_tint_color : source_color = vec3(0.34, 0.43, 0.19);
uniform vec3 shore_sand_color : source_color = vec3(0.58, 0.53, 0.38);
uniform vec3 wet_bed_color : source_color = vec3(0.24, 0.28, 0.22);
uniform float water_level = -0.22;
uniform float macro_scale : hint_range(0.01, 0.5) = 0.075;
uniform float detail_scale : hint_range(0.1, 2.0) = 0.55;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 uv) {
	vec2 i = floor(uv);
	vec2 f = fract(uv);
	f = f * f * (3.0 - 2.0 * f);

	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));

	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float macro_patch = value_noise(v_world_pos.xz * macro_scale);
	float micro_detail = value_noise(v_world_pos.xz * detail_scale);

	vec3 grass_ground = mix(grass_color_a, grass_color_b, macro_patch);
	grass_ground = mix(grass_ground, earth_tint_color, smoothstep(0.60, 0.92, micro_detail) * 0.32);

	// Transição natural da grama para areia úmida na margem e fundo do lago.
	float height_above_water = v_world_pos.y - water_level;
	float shore_noise = (micro_detail - 0.5) * 0.14;
	float sand_mask = 1.0 - smoothstep(-0.08, 0.34, height_above_water + shore_noise);
	float wet_mask = 1.0 - smoothstep(-0.55, 0.06, height_above_water);

	vec3 shore_col = mix(shore_sand_color, wet_bed_color, wet_mask);
	vec3 albedo = mix(grass_ground, shore_col, sand_mask);

	ALBEDO = albedo;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
