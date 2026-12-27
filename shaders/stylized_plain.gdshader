shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec3 primary_color : source_color = vec3(0.18, 0.41, 0.16);
uniform vec3 secondary_color : source_color = vec3(0.27, 0.52, 0.20);
uniform vec3 earth_tint_color : source_color = vec3(0.32, 0.44, 0.18);
uniform float macro_scale : hint_range(0.01, 0.5) = 0.08;
uniform float detail_scale : hint_range(0.1, 2.0) = 0.55;

varying vec2 v_world_xz;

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
	v_world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float macro_patch = value_noise(v_world_xz * macro_scale);
	float micro_detail = value_noise(v_world_xz * detail_scale);

	vec3 albedo = mix(primary_color, secondary_color, macro_patch);
	albedo = mix(albedo, earth_tint_color, smoothstep(0.62, 0.92, micro_detail) * 0.35);

	ALBEDO = albedo;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
