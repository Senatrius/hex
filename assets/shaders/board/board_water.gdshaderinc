// The sea. SEE_THROUGH: where it covers ground, that shows through.
#include "board.gdshaderinc"
// Ground up to this level is under water (see MapGenerator.set_tide()).
uniform float flooded = 0.0;
uniform vec3 deep : source_color;
uniform vec3 mid : source_color;
uniform vec3 shallow : source_color;
uniform vec3 foam : source_color;
// Ice along the shores, breaking up into floes further out: 0 none, 1 thick.
uniform float ice : hint_range(0.0, 1.0) = 0.0;
uniform vec3 ice_color : source_color = vec3(0.82, 0.91, 0.96);
// The strategy map's flat look: 0 the board, 1 the map.
uniform float map_blend : hint_range(0.0, 1.0) = 0.0;
uniform vec3 map_sea : source_color;
uniform vec3 map_shallow : source_color;
// Map space.
varying vec3 mpos;
varying vec3 wpos;

void vertex() {
	mpos = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hex_distance(vec2 p) {
	// Distance from p to a hex round the origin (0 inside).
	vec2 a = abs(p);
	float e = max(a.y, dot(a, vec2(SQ3 * 0.5, 0.5))) - SQ3 * 0.5;
	return max(e, 0.0);
}
void fragment() {
	vec2 p = (mpos.xz + board_origin) / hex_size;
	vec2 wob = (vec2(fbm(p * 1.6 + TIME * 0.05), fbm(p * 1.6 + 9.0 - TIME * 0.04)) - 0.5) * 0.12;
	ivec2 h = hex_at(p);
	vec2 local = p - hex_centre(h);
	float shore = 2.0; float w_sum = 0.0; float depth = 0.0; float covered = 0.0;
	for (int k = -1; k < 6; k++) {
		ivec2 d = k < 0 ? ivec2(0) : hex_dir(k);
		vec3 c = cell(h + d);
		float w = smoothstep(1.7, 0.0, distance(local, hex_centre(d)));
		w_sum += w; depth += w * (c.r > 0.5 ? 0.0 : c.b);
		covered += w * float(c.r > 0.5 && c.r < flooded + 0.5);
		if (c.r > flooded + 0.5) { shore = min(shore, hex_distance(local + wob - hex_centre(d))); }
	}
	depth /= w_sum;
	covered /= w_sum;
	vec3 colour = mix(mid, deep, smoothstep(1.0, 6.0, depth));
	colour = mix(shallow, colour, smoothstep(0.05, 0.75, shore + depth * 0.12 - 0.1));
	// Broad swell bands, painted rather than simulated.
	float swell = fbm(vec2(p.x * 0.9 + TIME * 0.05, p.y * 2.6 + p.x * 0.8));
	colour *= 0.93 + 0.16 * smoothstep(0.45, 0.65, swell);
	float px = max(fwidth(p.x), fwidth(p.y));
	float line = 1.0 - smoothstep(0.055, 0.055 + px * 1.5, shore);
	float ring_at = 0.17 + 0.05 * sin(TIME * 0.7);
	float ring = (1.0 - smoothstep(0.012, 0.012 + px * 1.5, abs(shore - ring_at))) * smoothstep(0.35, 0.55, fbm(p * 4.0 + TIME * 0.1));
	colour = mix(colour, foam, max(line, ring * 0.55));
	if (ice > 0.0) {
		vec2 drift = vec2(sin(TIME * 0.11), cos(TIME * 0.09)) * 0.03;
		vec2 f = plates(p * 1.5 + drift + wob * 1.5);
		// Every floe near land, ever fewer of them further out.
		float reach = min(shore, 2.0) * 0.32 + max(depth - 1.0, 0.0) * 0.22;
		float there = step(reach - 0.12, ice * (0.35 + 0.65 * f.y));
		float body = there * smoothstep(0.06, 0.06 + px * 2.0, f.x - reach * 0.1);
		float rim = 1.0 - smoothstep(0.08, 0.2, f.x - reach * 0.1);
		vec3 plate = ice_color * (0.9 + 0.12 * fbm(p * 3.0) + 0.05 * f.y) + rim * 0.06;
		colour = mix(mix(colour, ice_color * 0.62, there * 0.35), plate, body);
	}
	ALBEDO = colour * clouds(wpos.xz, TIME) * (1.0 - map_blend);
	if (map_blend > 0.0) {
		// Flat, with one line following the coast.
		vec3 flat_sea = mix(map_shallow, map_sea, smoothstep(0.0, 1.0, shore));
		flat_sea = mix(flat_sea, map_shallow, 0.7 * (1.0 - smoothstep(0.02, 0.02 + px, abs(shore - 0.45))));
		EMISSION = flat_sea * map_blend;
	}
#ifdef SEE_THROUGH
	// The road and whoever wades along it still show.
	ALPHA = mix(1.0, 0.55, smoothstep(0.25, 0.65, covered) * (1.0 - map_blend));
#endif
	ROUGHNESS = 0.55; SPECULAR = 0.25 * (1.0 - map_blend);
}
