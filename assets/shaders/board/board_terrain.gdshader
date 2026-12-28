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
// Lava: its crust, its glow between the plates and where it is hottest.
uniform vec3 crust : source_color = vec3(0.12, 0.08, 0.08);
uniform vec3 lava : source_color = vec3(1.0, 0.33, 0.05);
uniform vec3 lava_hot : source_color = vec3(1.0, 0.78, 0.28);
// Puddles, and the sky in them.
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform vec3 puddle_sky : source_color = vec3(0.55, 0.65, 0.76);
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
uniform vec3 map_snow : source_color;
uniform vec3 map_lava : source_color;
uniform vec3 map_line : source_color;
uniform sampler2D forest_icon : repeat_disable, filter_linear_mipmap;
// The level mountains turn white at (0: never).
uniform float snow_line = 0.0;
uniform sampler2D rock_icon : repeat_disable, filter_linear_mipmap;
group_uniforms;

// Map space.
varying vec3 mpos;
varying vec3 wpos;
varying vec3 wnormal;

// How high `level` is: 0 low, 1 high. With a snow line, that is near it.
float highness(float level) {
	return (level - 3.0) / (snow_line > 0.0 ? snow_line - 5.0 : 5.0);
}

void vertex() {
	mpos = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = NORMAL;
}

vec3 tint(vec3 colour, sampler2D tex, vec2 uv) {
	return colour * detail(tex, uv, texture_strength);
}

// Slowly drifting plates of crust with glowing cracks. `open` 1 is all molten.
void flow(vec2 p, float open, out vec3 colour, out vec3 glow) {
	vec2 at = p * 1.35 + vec2(sin(TIME * 0.05), cos(TIME * 0.04)) * 0.6;
	at += (vec2(fbm(p * 1.3 + TIME * 0.03), fbm(p * 1.3 + 20.0 - TIME * 0.025)) - 0.5) * 1.6;
	vec2 plate = plates(at);
	float pulse = 0.85 + 0.15 * sin(TIME * 0.8 + fbm(p * 0.5) * 12.0);
	float crack = smoothstep(0.34 + open, 0.02 + open * 0.6, plate.x + (fbm(p * 6.0) - 0.5) * 0.18);
	float heat = clamp(crack * pulse + open * 0.4 * fbm(p * 2.0 - TIME * 0.08), 0.0, 1.0);
	colour = crust * (0.7 + 0.6 * fbm(p * 5.0 + plate.y * 9.0));
	glow = mix(lava * heat, lava_hot * 1.25, smoothstep(0.72, 1.0, heat)) + lava * 0.10;
}

// How much of a puddle there is at p, and the light on its raindrop rings.
float puddles(vec2 p, float rough, float dry, out float rings) {
	float lies = smoothstep(0.575, 0.60, fbm(p * 1.15 + 70.0) + (rough - 0.5) * 0.10 - dry);
	rings = 0.0;
	for (int i = 0; i < 2 && lies > 0.0; i++) {
		vec2 at = p * 9.0 + float(i) * 5.3;
		vec2 drop = floor(at);
		float age = fract(TIME * 0.9 + hash2(drop) * 7.0);
		float gap = distance(fract(at), vec2(0.5)) - age * 0.45;
		rings += smoothstep(0.07, 0.0, abs(gap)) * (1.0 - age);
	}
	return lies;
}

void board(vec2 p, float down, float tall, inout vec3 colour, inout vec3 n, inout vec3 glow,
		inout vec2 puddle) {
	if (wnormal.y > 0.5) {
		ivec2 h = hex_at(p);
		vec3 me = cell(h);
		vec2 local = p - hex_centre(h);
		vec2 wob = vec2(fbm(p * 2.2), fbm(p * 2.2 + 31.0)) - 0.5;
		float rough = fbm(p * 5.0);
		// Soft weights of this hex and its neighbours: ground types blend over
		// the borders with a ragged, hand-painted outline.
		float w_sum = 0.0;
		float w_forest = 0.0; float wide_forest = 0.0; float wide_sum = 0.0; float w_rock = 0.0; float w_dirt = 0.0; float w_sand = 0.0;
		float by_lava = 0.0; bool molten = me.g == GROUND_LAVA; float bank = 9.0;
		float shade = 1.0; float light = 0.0; float line = 0.0; float beach = 0.0;
		float px = max(fwidth(p.x), fwidth(p.y));
		vec2 q = local + wob * 0.55;
		for (int k = -1; k < 6; k++) {
			ivec2 d = k < 0 ? ivec2(0) : hex_dir(k);
			vec3 c = k < 0 ? me : cell(h + d);
			vec2 centre = hex_centre(d);
			float w = smoothstep(1.55, 0.15, distance(q, centre));
			w_sum += w;
			// Further round, for how deep in the forest it is.
			float wide = smoothstep(2.2, 0.0, distance(q, centre));
			wide_sum += wide;
			wide_forest += c.g == GROUND_FOREST ? wide : 0.0;
			if (c.g == GROUND_FOREST) { w_forest += w; }
			else if (c.g == GROUND_ROCK) { w_rock += w; }
			else if (c.g == GROUND_DIRT) { w_dirt += w; }
			else if (c.g == GROUND_SAND) { w_sand += w; }
			if (k < 0) { continue; }
			vec2 dir = centre / SQ3;
			float edge = SQ3 * 0.5 - dot(local, dir);
			if (c.g == GROUND_LAVA) { by_lava = max(by_lava, smoothstep(0.95, 0.0, edge + (rough - 0.5) * 0.25)); }
			else if (molten) { bank = min(bank, edge); }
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
		w_sand /= w_sum;
		w_forest /= w_sum; w_rock /= w_sum; w_dirt /= w_sum;
		vec2 uv = mpos.xz / hex_size;
		float macro = fbm(p * 0.35);
		float patches = smoothstep(0.42, 0.58, fbm(p * 1.1 + 11.0) + (rough - 0.5) * 0.25);
		vec3 grass = mix(grass_a, grass_b, clamp(smoothstep(0.3, 0.7, macro) * 0.7 + patches * 0.3, 0.0, 1.0));
		grass = mix(grass, grass_high, clamp(highness(me.r), 0.0, 0.85));
		colour = tint(grass, grass_tex, uv * 0.55);
		// The forest's floor fades towards its edge as its trees do (see
		// HexFeature.thin_edges), but never so far that the hex can't be told.
		float deep_in = smoothstep(0.68, 1.0, wide_forest / wide_sum + (fbm(p * 1.4 + 23.0) - 0.5) * 0.3);
		colour = mix(colour, tint(forest_floor, grass_tex, uv * 0.55),
				smoothstep(0.30, 0.52, w_forest + (rough - 0.5) * 0.25) * mix(0.45, 1.0, deep_in));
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
		if (w_sand > 0.0) {
			// Sandbanks: ripples left by the tide, darker where it is still wet.
			float ripple = sin((p.x + p.y * 0.35 + fbm(p * 1.3) * 1.6) * 21.0);
			float wet = smoothstep(0.42, 0.62, fbm(p * 0.8 + 31.0));
			vec3 bank = tint(sand, dirt_tex, uv * 0.6) * (1.0 + 0.05 * ripple) * mix(1.0, 0.80, wet);
			colour = mix(colour, bank, smoothstep(0.35, 0.6, w_sand + (rough - 0.5) * 0.3));
		}
		if (snow_line > 0.0) {
			float lying = smoothstep(-1.2, 0.8, me.r - snow_line + (fbm(p * 0.9 + 7.0) - 0.5) * 5.0);
			colour = mix(colour, tint(vec3(0.70, 0.76, 0.85), grass_tex, uv * 0.4), lying);
		}
		colour *= shade;
		colour = mix(colour, colour * 1.45 + 0.03, light * edge_light * (1.0 - line * 0.5));
		// The grid fades as hexes get small on screen, so it never shimmers.
		colour *= 1.0 - line * line_strength * smoothstep(0.09, 0.02, px);
		if (wetness > 0.0 && !molten && me.g != GROUND_FIELD) {
			puddle.x = wetness * puddles(p, rough, w_forest * 0.5 + (1.0 - shade) * 0.3 + light * 0.2, puddle.y);
			// Wet round them, and a little everywhere.
			colour *= 0.92 - 0.25 * puddle.x;
		}
		if (molten) {
			// Cooler along its banks.
			flow(p, 0.16 * smoothstep(0.0, 0.7, bank) * smoothstep(5.0, 9.0, me.r), colour, glow);
			float cool = smoothstep(0.34, 0.08, bank + (rough - 0.5) * 0.3);
			glow *= 1.0 - 0.85 * cool;
		} else if (by_lava > 0.0) {
			colour *= mix(1.0, 0.55, by_lava);
			glow = lava * by_lava * by_lava * (0.20 + 0.10 * sin(TIME * 0.9 + p.x)) ;
		}
	} else {
		// Sides. UV: x along the edge, y levels below the top; UV2.x its height in levels.
		vec2 uv = vec2(dot(mpos.xz, vec2(-wnormal.z, wnormal.x)), -mpos.y) / hex_size;
		float rough = fbm(uv * vec2(9.0, 5.0));
		vec3 side = mix(tint(earth_side, dirt_tex, uv * 0.6), tint(cliff_side, rock_tex, uv * 0.8),
				smoothstep(cliff_levels - 0.6, cliff_levels - 0.4, tall));
		// Turf hanging over the top edge.
		float turf = smoothstep(0.03, -0.03, down - 0.16 - rough * 0.34);
		side = mix(side, tint(mix(grass_a, grass_high, clamp(highness(mpos.y / level_height + down), 0.0, 0.85)) * 0.9, grass_tex, uv), turf);
		// The hex it belongs to is a little way in.
		if (cell(hex_at(p - normalize(wnormal.xz) * 0.2)).g == GROUND_SAND) { side = tint(sand, dirt_tex, uv * 0.6) * mix(1.0, 0.78, smoothstep(0.0, 0.8, down)); }
		if (snow_line > 0.0) {
			// Snow hangs over the edge, and lies on ledges further down.
			float top = mpos.y / level_height + down;
			float ledges = smoothstep(0.60, 0.68, fbm(uv * vec2(1.6, 5.0) + 3.0)) * step(0.5, tall);
			float lying = max(smoothstep(0.03, -0.03, down - 0.35 - rough * 0.6), ledges * 0.8);
			side = mix(side, vec3(0.68, 0.74, 0.84), lying * smoothstep(-0.8, 0.8, top - down * 0.7 - snow_line));
		}
		side *= mix(1.0, 0.68, smoothstep(0.0, 1.0, down / max(tall, 0.5)));
		colour = side;
		// Lava pours down between lava hexes, and lights the banks over it.
		vec2 out_ = wnormal.xz * 0.05;
		bool from_lava = cell(hex_at(p - out_)).g == GROUND_LAVA;
		bool to_lava = cell(hex_at(p + out_)).g == GROUND_LAVA;
		if (from_lava) {
			float run = fbm(vec2(uv.x * 9.0, uv.y * 1.6 - TIME * 0.25));
			float heat = smoothstep(0.32, 0.62, run);
			colour = crust;
			glow = mix(lava * (0.25 + heat), lava_hot * 1.2, smoothstep(0.6, 0.72, run));
		} else if (to_lava) {
			glow = lava * 0.45 * smoothstep(0.0, 1.0, down / max(tall, 0.5));
		}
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
	vec3 colour = mix(map_low, map_high, clamp((me.r - 1.0) / (snow_line > 0.0 ? snow_line - 3.0 : 7.0), 0.0, 1.0));
	if (me.g == GROUND_FOREST) { colour = map_forest * mix(0.92, 1.1, clamp((me.r - 1.0) / (snow_line > 0.0 ? snow_line - 3.0 : 7.0), 0.0, 1.0)); }
	else if (me.g == GROUND_ROCK) { colour = mix(colour, map_rock, 0.6); }
	else if (me.g == GROUND_DIRT) { colour = map_town; }
	else if (me.g == GROUND_FIELD) {
		colour = map_field * mix(0.94, 1.0, step(0.5, fract(local.x * 3.5 + local.y * 2.0)));
	}
	else if (me.g == GROUND_SAND) {
		// Sandbanks, with waves over them.
		float wave = abs(fract(local.y * 2.2 + 0.09 * sin(local.x * 9.0)) - 0.5);
		colour = mix(vec3(0.96, 0.89, 0.68), vec3(0.45, 0.68, 0.80), 0.7 * (1.0 - smoothstep(0.07, 0.07 + px * 2.2, wave)) * smoothstep(0.12, 0.04, px));
	}
	else if (me.g == GROUND_LAVA) { return map_lava; }
	else if (me.g == GROUND_SNOW) {
		// Dotted, so it stands out on pale ground too.
		vec2 grain = fract(p * 3.2 + vec2(0.0, 0.5 * floor(p.x * 3.2))) - 0.5;
		colour = mix(map_snow, map_line, 0.45 * (1.0 - smoothstep(0.13, 0.13 + px * 3.2, length(grain))) * smoothstep(0.12, 0.04, px));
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
	vec3 glow = vec3(0.0);
	vec2 puddle = vec2(0.0);
	if (map_blend < 1.0) { board(p, UV.y, UV2.x, colour, n, glow, puddle); }
	if (puddle.x > 0.0) {
		// Flatter to look along, more of the sky in it.
		float mirror = mix(0.30, 0.85, pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 2.0));
		vec3 sky = puddle_sky * (0.75 + 0.5 * fbm(wpos.xz * 0.05 + TIME * 0.02));
		colour = mix(colour, sky, puddle.x * mirror) + puddle.y * puddle.x * 0.10;
	}
	EMISSION = glow * (1.0 - map_blend);
	ALBEDO = colour * clouds(wpos.xz, TIME) * (1.0 - map_blend);
	// Unlit, so colours mean the same everywhere.
	if (map_blend > 0.0) { EMISSION += map_colour(p, (INV_VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xz) * map_blend; }
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
