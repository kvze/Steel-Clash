shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.75, 0.85, 1.0, 0.13);

void fragment() {
	float feather = pow(max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 2.0);
	float fade = smoothstep(0.02, 0.17, UV.y) * (1.0 - smoothstep(0.12, 0.52, UV.y));
	ALBEDO = tint.rgb;
	ALPHA = tint.a * feather * fade;
}
