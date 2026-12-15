shader_type spatial;

uniform vec4 paint : source_color = vec4(0.7, 0.19, 0.1, 1.0);
uniform float wear : hint_range(0.0, 1.0) = 0.0;
uniform float impact : hint_range(0.0, 2.0) = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 grain = vec2(UV.x * 365.0, UV.y * 1560.0);
	float speck = hash(floor(grain));
	vec2 abrasion = UV * vec2(35.0, 260.0);
	float scratch = step(0.989 - wear * 0.035, hash(floor(abrasion))) *
		smoothstep(0.13, 0.47, fract(abrasion.y)) * (1.0 - smoothstep(0.5, 0.85, fract(abrasion.y)));
	ALBEDO = mix(paint.rgb * (0.95 + speck * 0.065) * (1.0 - wear * 0.55),
		vec3(0.38, 0.43, 0.46), scratch * 0.75);
	METALLIC = mix(0.34, 0.82, scratch);
	ROUGHNESS = clamp(0.37 + speck * 0.11 + wear * 0.29 - scratch * 0.17, 0.2, 0.92);
	EMISSION = vec3(1.0, 0.27, 0.07) * impact;
}
