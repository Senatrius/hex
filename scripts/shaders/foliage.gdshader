
shader_type spatial;

uniform vec4 bottom_color : source_color = vec4(0.08, 0.25, 0.22, 1.0);
uniform vec4 middle_color : source_color = vec4(0.22, 0.47, 0.36, 1.0);
uniform vec4 top_color : source_color = vec4(0.48, 0.70, 0.48, 1.0);

uniform float gradient_min_y = 0.0;
uniform float gradient_max_y = 3.0;

varying float local_y;

void vertex() {
	// Height relative to this tree's mesh, not the world.
	local_y = VERTEX.y;
}

void fragment() {
	float h = clamp(
		(local_y - gradient_min_y) /
		max(gradient_max_y - gradient_min_y, 0.0001),
		0.0,
		1.0
	);

	vec3 foliage;

	// Dark at the bottom, medium in the middle, light at the top.
	if (h < 0.55) {
		float t = smoothstep(0.0, 0.55, h);
		foliage = mix(bottom_color.rgb, middle_color.rgb, t);
	} else {
		float t = smoothstep(0.55, 1.0, h);
		foliage = mix(middle_color.rgb, top_color.rgb, t);
	}

	ALBEDO = foliage * COLOR.rgb;
	ROUGHNESS = 1.0;
}
