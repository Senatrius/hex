#include "clouds.gdshaderinc"

uniform sampler2D cells : filter_nearest, repeat_disable;
uniform ivec2 cells_offset;
uniform vec2 board_origin;
uniform float hex_size = 5.0;

const float SQ3 = 1.7320508;
const float GROUND_GRASS = 0.0;
const float GROUND_FOREST = 1.0;
const float GROUND_ROCK = 2.0;
const float GROUND_DIRT = 3.0;
const float GROUND_FIELD = 4.0;
const float GROUND_SAND = 5.0;
const float GROUND_SNOW = 6.0;
const float GROUND_LAVA = 7.0;
const float GROUND_WATER = 8.0;
const float GROUND_ICE = 9.0;
const float GROUND_RIVERBED = 10.0;

ivec2 hex_dir(int k) {
	return k == 0 ? ivec2(0, 1) : k == 1 ? ivec2(1, 0) : k == 2 ? ivec2(1, -1)
			: k == 3 ? ivec2(0, -1) : k == 4 ? ivec2(-1, 0) : ivec2(-1, 1);
}
vec2 hex_centre(ivec2 h) {
	return vec2(1.5 * float(h.y), SQ3 * (float(h.x) + 0.5 * float(h.y)));
}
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
float rooted(ivec2 h) {
	ivec2 t = h + cells_offset;
	if (any(lessThan(t, ivec2(0))) || any(greaterThanEqual(t, textureSize(cells, 0)))) { return 0.0; }
	return step(0.001, texelFetch(cells, t, 0).a);
}
float hex_gap(vec2 p) {
	vec2 a = abs(p);
	float e = max(a.y, dot(a, vec2(SQ3 * 0.5, 0.5))) - SQ3 * 0.5;
	return max(e, 0.0);
}
bool is_lake(vec3 c) {
	return c.g == GROUND_WATER && c.r > 0.5;
}
float splash(vec2 p, float away) {
	float churn = fbm(p * 5.0 + vec2(TIME * 0.9, -TIME * 0.7)) * 0.6 + fbm(p * 11.0 - TIME * 1.3) * 0.4;
	return smoothstep(0.50, 0.62, churn + 0.42 * smoothstep(0.62, 0.05, away) - 0.18);
}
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
