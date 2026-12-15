shader_type spatial;

uniform vec4 base_color : source_color = vec4(0.26, 0.30, 0.32, 1.0);
uniform float grid_size = 1.5;
uniform float metalness = 0.28;
uniform bool deck = false;
uniform bool grip = false;
varying vec3 location;
varying vec3 world_normal;

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise_at(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(grain(cell), grain(cell + vec2(1, 0)), blend.x),
		mix(grain(cell + vec2(0, 1)), grain(cell + vec2(1)), blend.x), blend.y);
}

void vertex() {
	location = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec2 planar = abs(world_normal.y) > 0.55 ? location.xz :
		vec2(abs(world_normal.x) > 0.55 ? location.z : location.x, location.y);
	vec2 p = planar / grid_size;
	if (!deck) {
		p.y *= 0.57;
	}
	vec2 cell = fract(p);
	vec2 border = min(cell, 1.0 - cell);
	float joint = 1.0 - smoothstep(0.003, 0.017, min(border.x, border.y));
	float bevel = smoothstep(0.010, 0.015, min(border.x, border.y)) *
		(1.0 - smoothstep(0.017, 0.030, min(border.x, border.y)));
	vec2 rivet_offset = (border - vec2(0.052)) * vec2(grid_size, deck ? grid_size : grid_size / 0.57);
	float rivet = 1.0 - smoothstep(0.014, 0.025, length(rivet_offset));
	float rub = noise_at(planar * vec2(2.6, 8.9)) * noise_at(planar * 0.39);
	float micro = grain(floor(planar * 160.0));
	micro = mix(micro, 0.5, smoothstep(0.25, 1.0, length(fwidth(planar)) * 160.0));
	float scuff = smoothstep(0.78, 0.94, noise_at(planar * vec2(8, 151))) *
		noise_at(planar * 6.3);
	vec3 steel = base_color.rgb * (0.66 + grain(floor(p)) * 0.24 + rub * 0.32 + micro * 0.075);
	steel *= 1.0 - joint * 0.54;
	steel += vec3(0.10, 0.12, 0.13) * (bevel * 0.33 + scuff * 0.52 + rivet * 0.64);
	if (grip) {
		vec2 lattice = planar * 11.0;
		float angle = step(0.5, fract((floor(lattice.x) + floor(lattice.y)) * 0.5)) * 2.0 - 1.0;
		vec2 local = fract(lattice) - 0.5;
		float raised = 1.0 - smoothstep(0.78, 1.04, abs(local.x + local.y * angle) * 4.9 + abs(local.y) * 1.75);
		steel += vec3(0.14, 0.16, 0.17) * raised * 0.26;
	}
	float base_dirt = deck ? 0.0 : (1.0 - smoothstep(0.1, 1.02, location.y)) * (0.36 + rub * 0.23);
	ALBEDO = steel * (1.0 - base_dirt);
	METALLIC = metalness;
	ROUGHNESS = clamp(0.52 + rub * 0.22 + joint * 0.14 - scuff * 0.19, 0.22, 0.93);
}
