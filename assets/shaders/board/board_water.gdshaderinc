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
const int SIDE_STEPS = 12;
// How far floes stick out of the water, in hex sizes. Only up close: from
// further away it couldn't be seen, and they are flat.
uniform float ice_height : hint_range(0.0, 0.3) = 0.09;
// Which way the sun is: how far along X and Z for one up.
uniform vec2 ice_sun = vec2(-0.71, 0.55);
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
// How far p is inside a floe, below 0 outside. `floes`: the middle of each one
// round about, how much smaller it is, and whether it is there.
float inside_floe(vec2 p, vec4[9] floes) {
	float near = 8.0; float next = 8.0; vec4 mine = vec4(0.0);
	for (int i = 0; i < 9; i++) {
		float d = distance(p, floes[i].xy);
		if (d < near) { next = near; near = d; mine = floes[i]; } else { next = min(next, d); }
	}
	return mix(-1.0, next - near - mine.z, mine.w);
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
	if (ice > 0.0 && depth < 4.5) {
		vec2 drift = vec2(sin(TIME * 0.11), cos(TIME * 0.09)) * 0.03;
		vec2 moved = drift + wob * 1.5;
		float tall = ice_height * smoothstep(0.03, 0.012, px);
		// Down along the line of sight: what it meets first is a floe's top,
		// then its side, and in the end the water.
		vec3 up = transpose(mat3(MODEL_MATRIX)) * (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		vec2 slant = up.xz / max(up.y, 0.15) * tall * 1.5;
		vec2 at = p * 1.5 + moved;
		vec4 floes[9];
		vec2 corner = floor(at + slant * 0.5) - 1.0;
		for (int i = 0; i < 9; i++) {
			vec2 c = corner + vec2(float(i % 3), float(i / 3));
			vec2 middle = c + 0.5 + (vec2(hash2(c), hash2(c + 57.0)) - 0.5) * 0.8;
			// Every floe next to land, ever fewer of them further out.
			// By where it rests, so the drift never makes one come and go.
			vec3 on = cell(hex_at(middle / 1.5));
			float reach = on.r > 0.5 ? 0.0 : on.b * 0.42 - 0.12;
			floes[i] = vec4(middle, 0.06 + max(reach, 0.0) * 0.12, step(reach, ice * (0.35 + 0.65 * hash2(c + 13.0))));
		}
		float top = inside_floe(at + slant, floes);
		float body = smoothstep(0.0, px * 2.0, top);
		if (tall > 0.0 && body < 1.0) {
			float side = 0.0;
			for (int i = SIDE_STEPS - 1; i >= 0 && side == 0.0; i--) {
				float up_to = float(i) / float(SIDE_STEPS);
				if (inside_floe(at + slant * up_to, floes) > 0.0) { side = 0.35 + 0.65 * up_to; }
			}
			// The floe's shadow on the water, and its side: bluer further down.
			colour *= 1.0 - 0.38 * smoothstep(-0.01, 0.03, inside_floe(at + ice_sun * tall * 1.5, floes));
			colour = side > 0.0 ? mix(ice_color * vec3(0.30, 0.52, 0.66), ice_color * vec3(0.66, 0.82, 0.90), side) : colour;
		} else if (tall == 0.0) {
			colour = mix(colour, ice_color * 0.62, 0.35 * step(-0.5, top));
		}
		float rim = 1.0 - smoothstep(0.02, 0.14, top);
		vec3 plate = ice_color * (0.92 + 0.12 * fbm((at + slant) * 2.0)) + rim * 0.06;
		colour = mix(colour, plate, body);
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
