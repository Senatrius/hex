shader_type spatial;
render_mode specular_disabled;
// The board: flat hexes whose grid lines, shores, edges and ground types are
// worked out per pixel from the cell texture (see BoardCells, BoardStyle).
#include "board.gdshaderinc"

uniform sampler2D grass_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D field_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float texture_strength : hint_range(0.0, 1.0) = 0.75;

group_uniforms colours;
uniform vec3 grass_a : source_color;
uniform vec3 grass_b : source_color;
uniform vec3 grass_high : source_color;
uniform vec3 forest_floor : source_color;
uniform vec3 dirt : source_color;
uniform vec3 rock : source_color;
uniform vec3 field : source_color;
uniform vec3 sand : source_color;
uniform vec3 earth_side : source_color;
uniform vec3 cliff_side : source_color;
group_uniforms grid;
uniform float line_width : hint_range(0.0, 0.1) = 0.018;
uniform float line_strength : hint_range(0.0, 1.0) = 0.38;
uniform float edge_light : hint_range(0.0, 1.0) = 0.3;
uniform float contact_shade : hint_range(0.0, 1.0) = 0.4;

// Sides this many levels tall or taller are rock.
uniform float cliff_levels = 3.0;
uniform float level_height = 1.0;

// The strategy map's flat look: 0 the board, 1 the map.
group_uniforms map;
uniform float map_blend : hint_range(0.0, 1.0) = 0.0;
uniform vec3 map_low : source_color;
uniform vec3 map_high : source_color;
uniform vec3 map_forest : source_color;
uniform vec3 map_rock : source_color;
uniform vec3 map_town : source_color;
uniform vec3 map_field : source_color;
uniform vec3 map_line : source_color;
uniform sampler2D forest_icon : repeat_disable, filter_linear_mipmap;
uniform sampler2D rock_icon : repeat_disable, filter_linear_mipmap;
group_uniforms;

// Map space.
varying vec3 mpos;
varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	mpos = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = NORMAL;
}

vec3 tint(vec3 colour, sampler2D tex, vec2 uv) {
	return colour * detail(tex, uv, texture_strength);
}

void board(vec2 p, float down, float tall, inout vec3 colour, inout vec3 n) {
	if (wnormal.y > 0.5) {
		ivec2 h = hex_at(p);
		vec3 me = cell(h);
		vec2 local = p - hex_centre(h);
		vec2 wob = vec2(fbm(p * 2.2), fbm(p * 2.2 + 31.0)) - 0.5;
		float rough = fbm(p * 5.0);
		// Soft weights of this hex and its neighbours: ground types blend over
		// the borders with a ragged, hand-painted outline.
		float w_sum = 0.0;
		float w_forest = 0.0; float w_rock = 0.0; float w_dirt = 0.0;
		float shade = 1.0; float light = 0.0; float line = 0.0; float beach = 0.0;
		float px = max(fwidth(p.x), fwidth(p.y));
		vec2 q = local + wob * 0.55;
		for (int k = -1; k < 6; k++) {
			ivec2 d = k < 0 ? ivec2(0) : hex_dir(k);
			vec3 c = k < 0 ? me : cell(h + d);
			vec2 centre = hex_centre(d);
			float w = smoothstep(1.55, 0.15, distance(q, centre));
			w_sum += w;
			if (c.g == GROUND_FOREST) { w_forest += w; }
			else if (c.g == GROUND_ROCK) { w_rock += w; }
			else if (c.g == GROUND_DIRT) { w_dirt += w; }
			if (k < 0) { continue; }
			vec2 dir = centre / SQ3;
			float edge = SQ3 * 0.5 - dot(local, dir);
			if (c.r > me.r) {
				float rise = min(c.r - me.r, 4.0);
				shade = min(shade, 1.0 - contact_shade * smoothstep(0.10 + 0.07 * rise, 0.0, edge));
			} else if (c.r < me.r) {
				light = max(light, smoothstep(0.035 + px, 0.02, edge));
				n = normalize(n + vec3(dir.x, 0.0, dir.y) * smoothstep(0.05, 0.0, edge) * 0.7);
			}
			if (c.r < 0.5 && me.r < cliff_levels) { beach = max(beach, smoothstep(0.30, 0.16, edge + (rough - 0.5) * 0.3)); }
			line = max(line, 1.0 - smoothstep(line_width, line_width + max(px * 1.2, 0.006), edge));
		}
		w_forest /= w_sum; w_rock /= w_sum; w_dirt /= w_sum;
		vec2 uv = mpos.xz / hex_size;
		float macro = fbm(p * 0.35);
		float patches = smoothstep(0.42, 0.58, fbm(p * 1.1 + 11.0) + (rough - 0.5) * 0.25);
		vec3 grass = mix(grass_a, grass_b, clamp(smoothstep(0.3, 0.7, macro) * 0.7 + patches * 0.3, 0.0, 1.0));
		grass = mix(grass, grass_high, clamp((me.r - 3.0) / 5.0, 0.0, 0.85));
		colour = tint(grass, grass_tex, uv * 0.55);
		colour = mix(colour, tint(forest_floor, grass_tex, uv * 0.55), smoothstep(0.30, 0.52, w_forest + (rough - 0.5) * 0.25));
		colour = mix(colour, rock * detail(rock_tex, uv * 0.4, texture_strength * 0.4), smoothstep(0.5, 0.58, w_rock * 0.75 + (fbm(p * 1.7 + 40.0) - 0.5) * 1.1 + (rough - 0.5) * 0.25));
		colour = mix(colour, tint(dirt, dirt_tex, uv * 0.6), 0.9 * smoothstep(0.36, 0.54, w_dirt + (rough - 0.5) * 0.35));
		if (me.g == GROUND_FIELD) {
			// Fields fill their hex, rows turned per patch of map.
			float a = floor(hash2(floor(hex_centre(h) / 6.0)) * 3.0) * 1.0472;
			mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
			float r2 = 1.0;
			for (int k = 0; k < 6; k++) {
				float same = cell(h + hex_dir(k)).g == GROUND_FIELD ? 1.0 : 0.0;
				float e = SQ3 * 0.5 - dot(local, hex_centre(hex_dir(k)) / SQ3);
				if (same < 0.5) { r2 = min(r2, smoothstep(0.07, 0.10, e + (rough - 0.5) * 0.06)); }
			}
			colour = mix(colour, tint(field * mix(0.92, 1.08, hash2(vec2(h))), field_tex, turn * uv * 0.7), r2);
		}
		colour = mix(colour, tint(sand, dirt_tex, uv * 0.6), beach * 0.9);
		colour *= shade;
		colour = mix(colour, colour * 1.45 + 0.03, light * edge_light * (1.0 - line * 0.5));
		// The grid fades as hexes get small on screen, so it never shimmers.
		colour *= 1.0 - line * line_strength * smoothstep(0.09, 0.02, px);
	} else {
		// Sides. UV: x along the edge, y levels below the top; UV2.x its height in levels.
		vec2 uv = vec2(dot(mpos.xz, vec2(-wnormal.z, wnormal.x)), -mpos.y) / hex_size;
		float rough = fbm(uv * vec2(9.0, 5.0));
		vec3 side = mix(tint(earth_side, dirt_tex, uv * 0.6), tint(cliff_side, rock_tex, uv * 0.8),
				smoothstep(cliff_levels - 0.6, cliff_levels - 0.4, tall));
		// Turf hanging over the top edge.
		float turf = smoothstep(0.03, -0.03, down - 0.16 - rough * 0.34);
		side = mix(side, tint(mix(grass_a, grass_high, clamp((mpos.y / level_height + down - 3.0) / 5.0, 0.0, 0.85)) * 0.9, grass_tex, uv), turf);
		side *= mix(1.0, 0.68, smoothstep(0.0, 1.0, down / max(tall, 0.5)));
		colour = side;
	}
}

// The strategy map: each hex one flat colour by ground and height, an icon on
// forest and rock, bold cliff edges with ticks pointing downhill.
vec3 map_colour(vec2 p, vec2 screen_right) {
	if (wnormal.y <= 0.5) { return map_line; }
	ivec2 h = hex_at(p);
	vec3 me = cell(h);
	vec2 local = p - hex_centre(h);
	float px = max(fwidth(p.x), fwidth(p.y));
	vec3 colour = mix(map_low, map_high, clamp((me.r - 1.0) / 7.0, 0.0, 1.0));
	if (me.g == GROUND_FOREST) { colour = map_forest * mix(0.92, 1.1, clamp((me.r - 1.0) / 7.0, 0.0, 1.0)); }
	else if (me.g == GROUND_ROCK) { colour = mix(colour, map_rock, 0.6); }
	else if (me.g == GROUND_DIRT) { colour = map_town; }
	else if (me.g == GROUND_FIELD) {
		colour = map_field * mix(0.94, 1.0, step(0.5, fract(local.x * 3.5 + local.y * 2.0)));
	}
	// Icons fade once a hex is only a few pixels across.
	float icons = smoothstep(0.16, 0.08, px);
	// Upright on screen, whichever way the map is turned.
	vec2 right = normalize(screen_right);
	vec2 at = vec2(dot(local, right), dot(local, vec2(-right.y, right.x))) / 1.15 + 0.5;
	if (at.x > 0.0 && at.x < 1.0 && at.y > 0.0 && at.y < 1.0) {
		if (me.g == GROUND_FOREST) { colour = mix(colour, colour * 0.55, texture(forest_icon, at).a * icons); }
		else if (me.g == GROUND_ROCK) { colour = mix(colour, colour * 0.6, texture(rock_icon, at).a * icons); }
	}
	float line = 0.0; float cliff = 0.0;
	for (int k = 0; k < 6; k++) {
		ivec2 d = hex_dir(k);
		vec2 dir = hex_centre(d) / SQ3;
		float edge = SQ3 * 0.5 - dot(local, dir);
		float drop = me.r - cell(h + d).r;
		bool shore = cell(h + d).r < 0.5;
		line = max(line, 1.0 - smoothstep(0.012, 0.012 + px, edge));
		if (shore) { cliff = max(cliff, 1.0 - smoothstep(0.05, 0.05 + px, edge)); }
		else if (drop >= cliff_levels) {
			cliff = max(cliff, 1.0 - smoothstep(0.07, 0.07 + px, edge));
			float along = dot(local, vec2(-dir.y, dir.x)) * 5.0;
			float tick = 1.0 - smoothstep(0.14, 0.14 + px * 5.0, abs(fract(along) - 0.5));
			cliff = max(cliff, tick * (1.0 - smoothstep(0.22, 0.22 + px, edge)));
		} else if (drop > 0.0) { line = max(line, 1.8 * (1.0 - smoothstep(0.03, 0.03 + px, edge))); }
	}
	colour = mix(colour, map_line, clamp(line * 0.22 * smoothstep(0.35, 0.1, px), 0.0, 1.0));
	return mix(colour, map_line, cliff);
}

void fragment() {
	vec2 p = (mpos.xz + board_origin) / hex_size;
	vec3 colour = vec3(0.0);
	vec3 n = wnormal;
	if (map_blend < 1.0) { board(p, UV.y, UV2.x, colour, n); }
	ALBEDO = colour * clouds(wpos.xz, TIME) * (1.0 - map_blend);
	// Unlit, so colours mean the same everywhere.
	if (map_blend > 0.0) { EMISSION = map_colour(p, (INV_VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xz) * map_blend; }
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
