shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, world_vertex_coords;

uniform vec3 base_color : source_color = vec3(0.14, 0.34, 0.13);
uniform vec3 tip_color : source_color = vec3(0.49, 0.78, 0.25);
uniform vec3 translucency_color : source_color = vec3(0.75, 0.90, 0.32);
uniform float color_variation : hint_range(0.0, 0.35) = 0.12;

uniform float wind_speed : hint_range(0.0, 6.0) = 1.85;
uniform float wind_strength : hint_range(0.0, 0.6) = 0.20;
uniform float wind_frequency : hint_range(0.05, 1.5) = 0.30;
uniform vec2 wind_direction = vec2(1.0, 0.45);

varying float v_height;
varying float v_patch;

void vertex() {
	float height = clamp(UV.y, 0.0, 1.0);
	float bend_weight = height * height;

	vec2 w_dir = normalize(wind_direction + vec2(0.0001, 0.0));
	float phase = dot(VERTEX.xz, w_dir) * wind_frequency;
	float primary_wave = sin(TIME * wind_speed + phase);
	float gust_wave = sin(TIME * (wind_speed * 0.45) + phase * 0.35) * 0.5 + 0.5;

	float displacement = (primary_wave * 0.65 + gust_wave * 0.35) * wind_strength * bend_weight;
	VERTEX.x += w_dir.x * displacement;
	VERTEX.z += w_dir.y * displacement;
	VERTEX.y -= abs(displacement) * 0.20;

	// Normal suave para cima evita faces escuras em grama low-poly mobile.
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
	BACKLIGHT = translucency_color * (v_height * 0.45);
}
