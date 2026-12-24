shader_type spatial;
render_mode specular_disabled, blend_mix, depth_draw_never;
// The painted road's sandy surface with two wheel ruts.
#include "road.gdshaderinc"

uniform sampler2D dirt_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 sand : source_color = vec3(0.78, 0.67, 0.48);
uniform vec3 rut : source_color = vec3(0.68, 0.54, 0.37);
uniform float rut_strength : hint_range(0.0, 1.0) = 0.55;

void fragment() {
	float ruts = 1.0 - smoothstep(0.10, 0.22, abs(abs(UV.x) - 0.34));
	vec3 colour = mix(sand, rut, ruts * rut_strength);
	// Grey brushwork: mid grey (0.58) leaves the colour as it is.
	colour *= mix(1.0, pow(texture(dirt_tex, wpos.xz / hex_size * 0.6).r / 0.58, 2.2), 0.5);
	ALBEDO = colour * clouds(wpos.xz, TIME);
	ALPHA = (1.0 - smoothstep(0.58, 0.80, across(UV))) * COLOR.a;
	ROUGHNESS = 1.0;
}
