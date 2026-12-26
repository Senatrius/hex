#include "clouds.gdshaderinc"

// Shared by the board's terrain and water shaders (see BoardCells). The whole map is a small texture, one texel
// per hex: R level, G ground type, B distance to land/water in hexes.
// Everything drawn per hex (grid lines, shores, edges, shading) is worked out
// from it per pixel, so a hex top only needs six triangles.
uniform sampler2D cells : filter_nearest, repeat_disable;
uniform ivec2 cells_offset;
// Added to map-space X/Z to measure from hex (0, 0), HexGrid.origin.
uniform vec2 board_origin;
uniform float hex_size = 5.0;

const float SQ3 = 1.7320508;
// HexFeature.Ground.
const float GROUND_GRASS = 0.0;
const float GROUND_FOREST = 1.0;
const float GROUND_ROCK = 2.0;
const float GROUND_DIRT = 3.0;
const float GROUND_FIELD = 4.0;
const float GROUND_SAND = 5.0;
const float GROUND_SNOW = 6.0;
const float GROUND_LAVA = 7.0;

ivec2 hex_dir(int k) {
	return k == 0 ? ivec2(0, 1) : k == 1 ? ivec2(1, 0) : k == 2 ? ivec2(1, -1)
			: k == 3 ? ivec2(0, -1) : k == 4 ? ivec2(-1, 0) : ivec2(-1, 1);
}
vec2 hex_centre(ivec2 h) {
	return vec2(1.5 * float(h.y), SQ3 * (float(h.x) + 0.5 * float(h.y)));
}
// p in hex sizes, from the grid's origin.
ivec2 hex_at(vec2 p) {
	float r = p.x / 1.5;
	float q = p.y / SQ3 - 0.5 * r;
	float s = -q - r;
	vec3 c = round(vec3(q, r, s));
	vec3 d = abs(c - vec3(q, r, s));
	if (d.x > d.y && d.x > d.z) { c.x = -c.y - c.z; }
	else if (d.y > d.z) { c.y = -c.x - c.z; }
	return ivec2(int(c.x), int(c.y));
}
vec3 cell(ivec2 h) {
	ivec2 t = h + cells_offset;
	ivec2 size = textureSize(cells, 0);
	if (t.x < 0 || t.y < 0 || t.x >= size.x || t.y >= size.y) { return vec3(0.0, 0.0, 8.0); }
	return round(texelFetch(cells, t, 0).rgb * 255.0);
}
// Ground textures are grey brushwork that lightens and darkens the ground's
// own colour: mid grey (0.58) leaves it as it is.
float detail(sampler2D tex, vec2 uv, float strength) {
	return mix(1.0, pow(texture(tex, uv).r / 0.58, 2.2), strength);
}
// A surface broken into plates (ice, the crust on lava): x how far inside a
// plate's edge, y a number of its own.
vec2 plates(vec2 p) {
	vec2 at = floor(p);
	float near = 8.0; float next = 8.0; vec2 id = vec2(0.0);
	for (int i = -1; i <= 1; i++) {
		for (int j = -1; j <= 1; j++) {
			vec2 c = at + vec2(float(i), float(j));
			vec2 q = c + 0.5 + (vec2(hash2(c), hash2(c + 57.0)) - 0.5) * 0.8;
			float d = distance(p, q);
			if (d < near) { next = near; near = d; id = c; } else { next = min(next, d); }
		}
	}
	return vec2(next - near, hash2(id + 13.0));
}
