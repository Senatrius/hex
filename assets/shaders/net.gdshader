shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// A rope net: only the strings are drawn, along the mesh's UVs.

uniform vec4 rope_color : source_color = vec4(0.93, 0.87, 0.7, 1.0);
uniform vec2 meshes = vec2(18.0, 6.0);
uniform float rope_width : hint_range(0.02, 0.5) = 0.2;

void fragment() {
	// Diagonal strings, like a fishing net.
	vec2 at = UV * meshes;
	vec2 strings = abs(fract(vec2(at.x + at.y, at.x - at.y)) - 0.5) * 2.0;
	if (max(strings.x, strings.y) < 1.0 - rope_width) {
		discard;
	}
	ALBEDO = rope_color.rgb;
	ALPHA = rope_color.a;
}
