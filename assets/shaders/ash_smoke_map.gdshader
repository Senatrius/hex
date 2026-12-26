shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, shadows_disabled;
// The smoke on the strategy map: hatched shade over what towers can't see.
uniform sampler2D where_tex : filter_linear, repeat_disable;
uniform sampler2D ground_tex;
uniform vec2 from;
uniform vec2 size;
uniform float hex_size = 5.0;
uniform float top = 12.0;
uniform vec3 shade : source_color = vec3(0.16, 0.13, 0.14);
uniform float cover : hint_range(0.0, 1.0) = 1.0;
uniform float map_blend : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 at = (from + UV * size) / hex_size;
	float here = smoothstep(0.35, 0.6, texture(where_tex, UV).r * cover);
	float wide = fwidth(at.x + at.y);
	float hatch = smoothstep(0.32, 0.32 + wide * 1.5, abs(fract((at.x + at.y) * 0.7) - 0.5) * 1.4);
	ALBEDO = shade;
	ALPHA = here * mix(0.55, 0.72, hatch) * map_blend;
}
