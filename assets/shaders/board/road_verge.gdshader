shader_type spatial;
render_mode specular_disabled, blend_mix, depth_draw_never;
// The painted road's worn edges. Drawn under every stretch of its surface
// (render_priority), so where roads fork the edges never cross the road.
#include "road.gdshaderinc"

uniform vec3 verge : source_color = vec3(0.58, 0.46, 0.31);

void fragment() {
	ALBEDO = verge * clouds(wpos.xz, TIME);
	ALPHA = (1.0 - smoothstep(0.78, 1.0, across(UV))) * COLOR.a;
	ROUGHNESS = 1.0;
}
