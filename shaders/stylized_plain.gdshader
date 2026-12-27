shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec3 grass_color_a : source_color = vec3(0.18, 0.42, 0.14);
uniform vec3 grass_color_b : source_color = vec3(0.28, 0.53, 0.19);
uniform vec3 shore_sand_color : source_color = vec3(0.66, 0.59, 0.42);
uniform vec3 wet_bed_color : source_color = vec3(0.20, 0.28, 0.24);
uniform float water_level = -0.25;

varying float v_height;
varying float v_patch;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_height = wp.y;
	// Variação orgânica calculada por vértice (custo quase zero na GPU mobile).
	v_patch = sin(wp.x * 0.11) * cos(wp.z * 0.13) * 0.5 + 0.5;
}

void fragment() {
	vec3 grass_ground = mix(grass_color_a, grass_color_b, v_patch);

	float h_above_water = v_height - water_level;
	float sand_mask = 1.0 - smoothstep(-0.06, 0.34, h_above_water);
	float wet_mask = 1.0 - smoothstep(-0.60, 0.04, h_above_water);

	vec3 shore_col = mix(shore_sand_color, wet_bed_color, wet_mask);
	ALBEDO = mix(grass_ground, shore_col, sand_mask);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
