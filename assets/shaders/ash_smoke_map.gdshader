shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, shadows_disabled;
// The smoke on the strategy map: hatched shade over the hexes it lies on.
#include "board/board.gdshaderinc"
#include "board/cover.gdshaderinc"

uniform vec3 shade : source_color = vec3(0.16, 0.13, 0.14);
uniform float map_blend : hint_range(0.0, 1.0) = 0.0;

varying vec3 mpos;
varying flat vec2 owner;

void vertex() {
	mpos = VERTEX;
	owner = UV;
}

void fragment() {
	vec2 at = (mpos.xz + board_origin) / hex_size;
	float wide = fwidth(at.x + at.y);
	float hatch = smoothstep(0.32, 0.32 + wide * 1.5, abs(fract((at.x + at.y) * 0.7) - 0.5) * 1.4);
	ALBEDO = shade;
	ALPHA = cover_on(ivec2(round(owner))) * mix(0.55, 0.72, hatch) * map_blend;
}
