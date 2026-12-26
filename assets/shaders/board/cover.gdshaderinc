// Something lying over whole hexes (see HexCover): one mass wherever covered
// hexes touch, rounded off along the border of every bare one. Needs
// board.gdshaderinc.

// How much lies on each hex, laid out like `cells`.
uniform sampler2D cover_tex : filter_nearest, repeat_disable;

float cover_on(ivec2 h) {
	ivec2 t = h + cells_offset;
	ivec2 size = textureSize(cover_tex, 0);
	if (t.x < 0 || t.y < 0 || t.x >= size.x || t.y >= size.y) { return 0.0; }
	return texelFetch(cover_tex, t, 0).r;
}
// From p to a hex round the origin, in hex sizes; negative inside.
float hex_distance(vec2 p) {
	const vec2 k = vec2(-0.8660254, 0.5);
	p = abs(p);
	p -= 2.0 * min(dot(k, p), 0.0) * k;
	p -= vec2(clamp(p.x, -0.5, 0.5), SQ3 * 0.5);
	return length(p) * sign(p.y);
}
// How bare each neighbour of a hex is, 0 to 1. With `by_level`, a lower one is
// bare to it: the cover doesn't hang down a step.
void cover_gaps(ivec2 own, bool by_level, out float gaps[6], out bool any) {
	any = false;
	float level = by_level ? cell(own).r : 0.0;
	for (int k = 0; k < 6; k++) {
		ivec2 other = own + hex_dir(k);
		gaps[k] = by_level && cell(other).r < level ? 1.0 : 1.0 - cover_on(other);
		any = any || gaps[k] > 0.0;
	}
}
// A quarter circle: 0 at the border of a hex, 1 from `rounding` away from it.
float round_off(float distance_to, float rounding) {
	float t = clamp(distance_to / rounding, 0.0, 1.0);
	return sqrt(1.0 - (1.0 - t) * (1.0 - t));
}
// How far the cover has risen at p, 0 to 1: a quarter circle up from the border
// of bare hexes, `rounding` wide. Two hexes agree along the edge they share.
float cover_rise(vec2 p, ivec2 own, float gaps[6], float rounding) {
	float rise = 1.0;
	vec2 local = p - hex_centre(own);
	for (int k = 0; k < 6; k++) {
		if (gaps[k] > 0.0) {
			rise = min(rise, mix(1.0, round_off(hex_distance(local - hex_centre(hex_dir(k))), rounding), gaps[k]));
		}
	}
	return rise;
}
