shader_type spatial;
#include "board.gdshaderinc"

const int GRASS = 0;
const int FOREST = 1;
const int DIRT = 2;
const int ROCK = 3;
const int FIELD = 4;
const int SAND = 5;
const int CLIFF = 6;
const int EARTH = 7;
const int ROOTS = 8;
uniform sampler2DArray grounds : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray normals : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray roughness : repeat_enable, filter_linear_mipmap;
uniform sampler2DArray occlusion : repeat_enable, filter_linear_mipmap;
uniform vec4 ground_uses[9];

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
uniform float strata : hint_range(0.0, 1.0) = 0.0;
uniform vec3 crust : source_color = vec3(0.12, 0.08, 0.08);
uniform vec3 lava : source_color = vec3(1.0, 0.33, 0.05);
uniform vec3 lava_hot : source_color = vec3(1.0, 0.78, 0.28);
uniform vec3 mid : source_color;
uniform vec3 shallow : source_color;
uniform vec3 foam : source_color;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform vec3 puddle_sky : source_color = vec3(0.55, 0.65, 0.76);
group_uniforms grid;
uniform float line_width : hint_range(0.0, 0.1) = 0.018;
uniform float line_strength : hint_range(0.0, 1.0) = 0.38;
uniform float edge_light : hint_range(0.0, 1.0) = 0.3;
uniform float contact_shade : hint_range(0.0, 1.0) = 0.4;

uniform float cliff_levels = 3.0;
uniform float level_height = 1.0;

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
uniform vec3 map_shallow : source_color;
uniform sampler2D forest_icon : repeat_disable, filter_linear_mipmap;
uniform float snow_line = 0.0;
uniform sampler2D rock_icon : repeat_disable, filter_linear_mipmap;
group_uniforms;

uniform vec3 ice_deep : source_color = vec3(0.10, 0.34, 0.56);
uniform vec3 ice_pale : source_color = vec3(0.62, 0.82, 0.93);
uniform vec3 ice_snow : source_color = vec3(0.90, 0.95, 0.99);

varying vec3 mpos;
varying vec3 wpos;
varying vec3 wnormal;

float highness(float level) {
	return (level - 3.0) / (snow_line > 0.0 ? snow_line - 5.0 : 5.0);
}

void vertex() {
	mpos = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = NORMAL;
}

struct Surface {
	vec3 colour;
	vec2 bump;
	float rough;
	float open;
};

struct Spot {
	vec2 uv;
	vec2 dx;
	vec2 dy;
	float near;
};

Spot spot_at(vec2 uv) {
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	float px = max(max(abs(dx.x) + abs(dy.x), abs(dx.y) + abs(dy.y)), 0.0);
	return Spot(uv, dx, dy, mix(0.35, 1.0, smoothstep(0.04, 0.010, px)));
}

Surface drawn(vec3 colour, int ground, Spot s) {
	vec4 use = ground_uses[ground];
	vec3 at = vec3(s.uv * use.x, float(ground));
	vec2 dx = s.dx * use.x;
	vec2 dy = s.dy * use.x;
	vec3 around = pow(textureLod(grounds, at, 7.0).rgb, vec3(2.2)) + 0.002;
	vec3 mark = (pow(textureGrad(grounds, at, dx, dy).rgb, vec3(2.2)) + 0.002) / around;
	mark = mix(vec3(dot(mark, vec3(0.3, 0.6, 0.1))), mark, use.z);
	Surface made;
	made.colour = mix(colour, around, use.z) * pow(mark, vec3(use.y * s.near));
	made.bump = (textureGrad(normals, at, dx, dy).rg * 2.0 - 1.0) * use.w * s.near;
	made.rough = textureGrad(roughness, at, dx, dy).r;
	made.open = mix(1.0, textureGrad(occlusion, at, dx, dy).r, s.near);
	return made;
}

void lay(inout Surface on, vec3 colour, int ground, Spot s, float amount) {
	if (amount < 0.004) { return; }
	Surface over = drawn(colour, ground, s);
	on.colour = mix(on.colour, over.colour, amount);
	on.bump = mix(on.bump, over.bump, amount);
	on.rough = mix(on.rough, over.rough, amount);
	on.open = mix(on.open, over.open, amount);
}

struct Mix {
	float forest;
	float deep_forest;
	float rock;
	float dirt;
	float sand;
	float roots;
};

Mix mix_at(vec2 p, ivec2 h, float rough) {
	vec2 q = p - hex_centre(h) + (vec2(fbm(p * 2.2), fbm(p * 2.2 + 31.0)) - 0.5) * 0.55;
	float sum = 0.0;
	float wide_sum = 0.0;
	Mix m = Mix(0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
	for (int k = -1; k < 6; k++) {
		ivec2 d = k < 0 ? ivec2(0) : hex_dir(k);
		float ground = cell(h + d).g;
		float away = distance(q, hex_centre(d));
		float w = smoothstep(1.55, 0.15, away);
		float wide = smoothstep(2.2, 0.0, away);
		sum += w;
		wide_sum += wide;
		m.roots += w * rooted(h + d);
		if (ground == GROUND_FOREST) { m.forest += w; m.deep_forest += wide; }
		else if (ground == GROUND_ROCK) { m.rock += w; }
		else if (ground == GROUND_DIRT) { m.dirt += w; }
		else if (ground == GROUND_SAND) { m.sand += w; }
	}
	float deep_in = smoothstep(0.68, 1.0, m.deep_forest / wide_sum + (fbm(p * 1.4 + 23.0) - 0.5) * 0.3);
	m.forest = smoothstep(0.30, 0.52, m.forest / sum + (rough - 0.5) * 0.25) * mix(0.45, 1.0, deep_in);
	m.rock = smoothstep(0.5, 0.58, m.rock / sum * 0.75 + (fbm(p * 1.7 + 40.0) - 0.5) * 1.1 + (rough - 0.5) * 0.25);
	m.dirt = 0.9 * smoothstep(0.36, 0.54, m.dirt / sum + (rough - 0.5) * 0.35);
	m.sand = smoothstep(0.35, 0.6, m.sand / sum + (rough - 0.5) * 0.3);
	m.roots = smoothstep(0.35, 0.6, m.roots / sum + (rough - 0.5) * 0.3);
	return m;
}

vec3 grass_at(vec2 p, float rough, float level) {
	float patches = smoothstep(0.42, 0.58, fbm(p * 1.1 + 11.0) + (rough - 0.5) * 0.25);
	vec3 grass = mix(grass_a, grass_b, clamp(smoothstep(0.3, 0.7, fbm(p * 0.35)) * 0.7 + patches * 0.3, 0.0, 1.0));
	return mix(grass, grass_high, clamp(highness(level), 0.0, 0.85));
}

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

vec3 falling(vec2 p, float past, float left, vec2 out_way) {
	float run = past * 1.5 - TIME * 1.5;
	float across = out_way.x * out_way.x;
	float strands = mix(fbm(vec2(p.x * 9.0, run)), fbm(vec2(p.y * 9.0, run + 7.0)), across);
	float threads = mix(fbm(vec2(p.x * 26.0, run * 1.6)), fbm(vec2(p.y * 26.0, run * 1.6 + 3.0)), across);
	float white = strands * 0.65 + threads * 0.35 + 0.16 * smoothstep(-0.25, 0.35, past);
	white = smoothstep(0.52, 0.80, white + 0.30 * smoothstep(0.30, 0.0, left));
	return mix(mix(mid, shallow, 0.15 + 0.7 * strands), foam * 0.93, white * 0.8);
}

void lake(vec2 p, vec2 local, ivec2 h, vec3 me, inout Surface face) {
	vec2 wob = (vec2(fbm(p * 1.6 + TIME * 0.05), fbm(p * 1.6 + 9.0 - TIME * 0.04)) - 0.5) * 0.12;
	float shore = 2.0;
	float from = 9.0;
	float open = 1.4;
	float sum = 1.4;
	float edge_near = 9.0;
	float pull = 0.0;
	vec2 out_way = vec2(0.0);
	for (int k = 0; k < 6; k++) {
		ivec2 d = hex_dir(k);
		vec3 c = cell(h + d);
		float w = smoothstep(1.7, 0.0, distance(local, hex_centre(d)));
		sum += w;
		if (c.r < me.r) {
			float gap = hex_gap(local - hex_centre(d));
			float near = smoothstep(0.8, 0.0, gap);
			out_way += normalize(hex_centre(d) - local) * near * near;
			pull = max(pull, near);
			edge_near = min(edge_near, gap);
			open += w;
		} else if (is_lake(c)) {
			open += w;
			if (c.r > me.r) { from = min(from, hex_gap(local - hex_centre(d))); }
		} else {
			shore = min(shore, hex_gap(local + wob - hex_centre(d)));
		}
	}
	vec3 colour = mix(shallow, mid, smoothstep(0.35, 0.9, open / sum + (fbm(p * 0.8 + 5.0) - 0.5) * 0.35));
	colour = mix(shallow, colour, smoothstep(0.03, 0.5, shore));
	float swell = fbm(vec2(p.x * 0.9 + TIME * 0.05, p.y * 2.6 + p.x * 0.8));
	colour *= 0.93 + 0.16 * smoothstep(0.45, 0.65, swell);
	if (pull > 0.0) {
		colour = mix(colour, falling(p, -edge_near, 9.0, normalize(out_way + 1e-4)), smoothstep(0.1, 0.95, pull));
	}
	float px = max(fwidth(p.x), fwidth(p.y));
	float line = 1.0 - smoothstep(0.035, 0.035 + px * 1.5, shore);
	float ring_at = 0.15 + 0.04 * sin(TIME * 0.7);
	float ring = (1.0 - smoothstep(0.012, 0.012 + px * 1.5, abs(shore - ring_at))) * smoothstep(0.35, 0.55, fbm(p * 4.0 + TIME * 0.1));
	colour = mix(colour, foam, max(line * 0.8, ring * 0.45));
	if (from < 0.8) { colour = mix(colour, foam, splash(p, from)); }
	face = Surface(colour, vec2(0.0), 0.5, 1.0);
}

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

float held(vec2 local, ivec2 h, float ground, float rough) {
	float inside = 1.0;
	for (int k = 0; k < 6; k++) {
		if (cell(h + hex_dir(k)).g == ground) { continue; }
		float edge = SQ3 * 0.5 - dot(local, hex_centre(hex_dir(k)) / SQ3);
		inside = min(inside, smoothstep(0.07, 0.10, edge + (rough - 0.5) * 0.06));
	}
	return inside;
}

Surface frozen_floor(vec2 p, float rough) {
	float deep = smoothstep(0.35, 0.68, fbm(p * 0.8 + 3.0));
	float wide = plates(p * 0.9 + (rough - 0.5) * 0.25).x;
	float fine = plates(p * 2.3 + 20.0 + (rough - 0.5) * 0.3).x;
	float px = max(fwidth(p.x), fwidth(p.y));
	float crack = (1.0 - smoothstep(0.015, 0.03 + px, wide)) * 0.45 + (1.0 - smoothstep(0.012, 0.02 + px, fine)) * 0.15 * smoothstep(0.06, 0.02, px);
	vec3 colour = mix(ice_pale, ice_deep, 0.10 + 0.35 * deep);
	colour = mix(colour, ice_snow, min(crack, 0.85));
	float drifts = smoothstep(0.46, 0.68, fbm(p * 0.9 + 41.0) + (rough - 0.5) * 0.25);
	return Surface(mix(colour, ice_snow, drifts * 0.9), vec2(0.0), mix(0.16, 0.9, drifts), 1.0);
}

Surface frozen_fall(float rib, float down, float tall, out vec3 glow) {
	float grain = fbm(vec2(mpos.x + mpos.z, mpos.y * 0.25) / hex_size * 6.0);
	float pale = smoothstep(0.10, 0.75, rib * 0.9 + grain * 0.4);
	vec3 colour = mix(ice_deep, ice_pale, pale);
	float rime = smoothstep(0.35, 0.05, down) + smoothstep(0.5, 0.0, tall - down) * 0.8;
	rime += smoothstep(0.35, 0.75, wnormal.y) + smoothstep(0.60, 0.72, grain) * 0.5;
	colour = mix(colour, ice_snow, clamp(rime, 0.0, 1.0) * 0.9);
	glow = ice_deep * 0.25 * (1.0 - pale);
	return Surface(colour, vec2(0.0), mix(0.18, 0.7, clamp(rime, 0.0, 1.0)), 1.0);
}

void board(vec2 p, vec2 side, vec2 fall, inout Surface face, inout vec3 n, inout vec3 glow,
		inout vec2 puddle) {
	float down = side.y;
	float tall = fall.x;
	if (fall.y > 1.5) {
		face = frozen_fall(side.x, down, tall, glow);
	} else if (fall.y > 0.5) {
		face = Surface(falling(p, side.y, side.x, normalize(wnormal.xz + 1e-4)), vec2(0.0), 0.5, 1.0);
	} else if (wnormal.y > 0.5) {
		ivec2 h = hex_at(p);
		vec3 me = cell(h);
		vec2 local = p - hex_centre(h);
		float rough = fbm(p * 5.0);
		float by_lava = 0.0; bool molten = me.g == GROUND_LAVA; float bank = 9.0;
		float shade = 1.0; float light = 0.0; float line = 0.0; float beach = 0.0;
		float bank_wet = 0.0; float spray = 9.0;
		float px = max(fwidth(p.x), fwidth(p.y));
		for (int k = 0; k < 6; k++) {
			vec3 c = cell(h + hex_dir(k));
			vec2 dir = hex_centre(hex_dir(k)) / SQ3;
			float edge = SQ3 * 0.5 - dot(local, dir);
			if (c.g == GROUND_LAVA) { by_lava = max(by_lava, smoothstep(0.95, 0.0, edge + (rough - 0.5) * 0.25)); }
			else if (molten) { bank = min(bank, edge); }
			if (is_lake(c)) {
				if (c.r > me.r) { spray = min(spray, hex_gap(local - hex_centre(hex_dir(k)))); }
				else if (c.r == me.r) { bank_wet = max(bank_wet, smoothstep(0.24, 0.05, edge + (rough - 0.5) * 0.22)); }
			}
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
		if (is_lake(me)) {
			lake(p, local, h, me, face);
			face.colour *= mix(1.0, shade, 0.6);
			n = wnormal;
			return;
		}
		Mix m = mix_at(p, h, rough);
		Spot s = spot_at(mpos.xz / hex_size);
		vec3 grass = grass_at(p, rough, me.r);
		face = drawn(grass, GRASS, s);
		lay(face, forest_floor, FOREST, s, m.forest);
		lay(face, rock, ROCK, s, m.rock);
		lay(face, mix(grass, forest_floor, 0.25), ROOTS, s, m.roots);
		lay(face, dirt, DIRT, s, m.dirt);
		if (me.g == GROUND_FIELD) {
			float a = floor(hash2(floor(hex_centre(h) / 6.0)) * 3.0) * 1.0472;
			mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
			Spot rows = Spot(turn * s.uv, turn * s.dx, turn * s.dy, s.near);
			lay(face, field * mix(0.92, 1.08, hash2(vec2(h))), FIELD, rows, held(local, h, GROUND_FIELD, rough));
		}
		lay(face, sand, SAND, s, beach * 0.9);
		lay(face, mix(dirt, earth_side, 0.5) * 0.85, DIRT, s, bank_wet * 0.8);
		if (m.sand > 0.0) {
			float ripple = sin((p.x + p.y * 0.35 + fbm(p * 1.3) * 1.6) * 21.0);
			float wet = smoothstep(0.42, 0.62, fbm(p * 0.8 + 31.0));
			lay(face, sand * (1.0 + 0.05 * ripple) * mix(1.0, 0.80, wet), SAND, s, m.sand);
		}
		if (snow_line > 0.0) {
			float lying = smoothstep(-1.2, 0.8, me.r - snow_line + (fbm(p * 0.9 + 7.0) - 0.5) * 5.0);
			lay(face, vec3(0.70, 0.76, 0.85), GRASS, s, lying);
		}
		if (me.g == GROUND_RIVERBED) {
			vec2 wide = plates(p * 1.9 + (rough - 0.5) * 0.2);
			float fine = plates(p * 4.6 + 9.0 + (rough - 0.5) * 0.2).x;
			float crack = 1.0 - smoothstep(0.02, 0.07 + px, wide.x);
			crack = max(crack, (1.0 - smoothstep(0.02, 0.08 + px, fine)) * 0.45 * smoothstep(0.08, 0.03, px));
			vec3 mud = mix(dirt, earth_side, 0.35) * mix(0.86, 1.06, wide.y);
			lay(face, mix(mud, earth_side * 0.45, crack * 0.8), DIRT, s, held(local, h, GROUND_RIVERBED, rough));
		}
		if (me.g == GROUND_ICE) {
			Surface ice = frozen_floor(p, rough);
			float amount = held(local, h, GROUND_ICE, rough);
			face.colour = mix(face.colour, ice.colour, amount);
			face.bump *= 1.0 - amount;
			face.rough = mix(face.rough, ice.rough, amount);
			face.open = mix(face.open, 1.0, amount);
		}
		face.colour *= shade;
		face.colour = mix(face.colour, face.colour * 1.45 + 0.03, light * edge_light * (1.0 - line * 0.5));
		face.colour *= 1.0 - line * line_strength * smoothstep(0.09, 0.02, px);
		if (spray < 0.8) {
			face.colour *= mix(1.0, 0.62, smoothstep(0.8, 0.2, spray));
			face.colour = mix(face.colour, foam, splash(p, spray) * smoothstep(0.7, 0.2, spray));
		}
		if (wetness > 0.0 && !molten && me.g != GROUND_FIELD) {
			puddle.x = wetness * puddles(p, rough, m.forest * 0.5 + (1.0 - shade) * 0.3 + light * 0.2, puddle.y);
			face.colour *= 0.92 - 0.25 * puddle.x;
		}
		if (molten) {
			flow(p, 0.16 * smoothstep(0.0, 0.7, bank) * smoothstep(5.0, 9.0, me.r), face.colour, glow);
			face.bump = vec2(0.0);
			float cool = smoothstep(0.34, 0.08, bank + (rough - 0.5) * 0.3);
			glow *= 1.0 - 0.85 * cool;
		} else if (by_lava > 0.0) {
			face.colour *= mix(1.0, 0.55, by_lava);
			glow = lava * by_lava * by_lava * (0.20 + 0.10 * sin(TIME * 0.9 + p.x)) ;
		}
		n = normalize(n + vec3(face.bump.x, 0.0, -face.bump.y));
	} else {
		vec2 along = vec2(-wnormal.z, wnormal.x);
		vec2 uv = vec2(dot(mpos.xz, along), -mpos.y) / hex_size;
		Spot s = spot_at(uv);
		float rough = fbm(uv * vec2(9.0, 5.0));
		vec2 outward = normalize(wnormal.xz);
		ivec2 h = hex_at(p - outward * 0.2);
		ivec2 below = hex_at(p + outward * 0.2);
		vec3 me = cell(h);
		Mix m = mix_at(p, h, fbm(p * 5.0));
		bool sandy = me.g == GROUND_SAND;
		face = drawn(earth_side, EARTH, s);
		lay(face, cliff_side, CLIFF, s, me.g == GROUND_ROCK ? 1.0 : max(smoothstep(cliff_levels - 0.6, cliff_levels - 0.4, tall), m.rock));
		float layer = mpos.y / level_height * 0.62 + fbm(p * 0.35) * 1.4;
		float band = mix(hash2(vec2(floor(layer), 3.0)), hash2(vec2(floor(layer) + 1.0, 3.0)), smoothstep(0.75, 0.95, fract(layer)));
		face.colour *= 1.0 + strata * (band - 0.55) * 1.1;
		float hangs = smoothstep(0.03, -0.03, down - 0.16 - rough * 0.34) * (1.0 - m.rock);
		lay(face, grass_at(p, fbm(p * 5.0), me.r) * 0.9, GRASS, s, hangs);
		lay(face, forest_floor * 0.9, FOREST, s, hangs * m.forest);
		lay(face, dirt * 0.9, DIRT, s, hangs * m.dirt);
		if (cell(below).r < 0.5 && me.r < cliff_levels) { lay(face, sand * 0.9, SAND, s, hangs); }
		if (sandy) { lay(face, sand * mix(1.0, 0.78, smoothstep(0.0, 0.8, down)), SAND, s, 1.0); }
		if (snow_line > 0.0) {
			float top = mpos.y / level_height + down;
			float ledges = smoothstep(0.60, 0.68, fbm(uv * vec2(1.6, 5.0) + 3.0)) * step(0.5, tall);
			float lying = max(smoothstep(0.03, -0.03, down - 0.35 - rough * 0.6), ledges * 0.8);
			face.colour = mix(face.colour, vec3(0.68, 0.74, 0.84), lying * smoothstep(-0.8, 0.8, top - down * 0.7 - snow_line));
		}
		face.colour *= mix(1.0, 0.68, smoothstep(0.0, 1.0, down / max(tall, 0.5)));
		if (me.g == GROUND_ICE) { face.colour = mix(ice_deep, ice_pale, 0.3 + 0.6 * rough); }
		if (me.g == GROUND_LAVA) {
			float run = fbm(vec2(uv.x * 9.0, uv.y * 1.6 - TIME * 0.25));
			float heat = smoothstep(0.32, 0.62, run);
			face.colour = crust;
			glow = mix(lava * (0.25 + heat), lava_hot * 1.2, smoothstep(0.6, 0.72, run));
		} else if (cell(below).g == GROUND_LAVA) {
			glow = lava * 0.45 * smoothstep(0.0, 1.0, down / max(tall, 0.5));
		}
		n = normalize(n + vec3(along.x, 0.0, along.y) * face.bump.x + vec3(0.0, face.bump.y, 0.0));
	}
}

vec3 map_colour(vec2 p, vec2 screen_right, bool is_fall) {
	if (!is_fall && wnormal.y <= 0.5) { return map_line; }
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
	else if (me.g == GROUND_SAND || me.g == GROUND_RIVERBED) {
		float wave = abs(fract(local.y * 2.2 + 0.09 * sin(local.x * 9.0)) - 0.5);
		colour = mix(vec3(0.96, 0.89, 0.68), vec3(0.45, 0.68, 0.80), 0.7 * (1.0 - smoothstep(0.07, 0.07 + px * 2.2, wave)) * smoothstep(0.12, 0.04, px));
	}
	else if (me.g == GROUND_LAVA) { return map_lava; }
	else if (is_lake(me)) { colour = map_shallow; }
	else if (me.g == GROUND_ICE) { colour = mix(map_shallow, map_snow, 0.35); }
	else if (me.g == GROUND_SNOW) {
		vec2 grain = fract(p * 3.2 + vec2(0.0, 0.5 * floor(p.x * 3.2))) - 0.5;
		colour = mix(map_snow, map_line, 0.45 * (1.0 - smoothstep(0.13, 0.13 + px * 3.2, length(grain))) * smoothstep(0.12, 0.04, px));
	}
	float icons = smoothstep(0.16, 0.08, px);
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
		vec3 c = cell(h + d);
		bool shore = c.r < 0.5 || (is_lake(me) ? !is_lake(c) || c.r < me.r : is_lake(c) && c.r <= me.r);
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
	Surface face = Surface(vec3(0.0), vec2(0.0), 1.0, 1.0);
	vec3 n = wnormal;
	vec3 glow = vec3(0.0);
	vec2 puddle = vec2(0.0);
	if (map_blend < 1.0) { board(p, UV, UV2, face, n, glow, puddle); }
	if (puddle.x > 0.0) {
		float mirror = mix(0.30, 0.85, pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 2.0));
		vec3 sky = puddle_sky * (0.75 + 0.5 * fbm(wpos.xz * 0.05 + TIME * 0.02));
		face.colour = mix(face.colour, sky, puddle.x * mirror) + puddle.y * puddle.x * 0.10;
		n = mix(n, wnormal, puddle.x);
	}
	EMISSION = glow * (1.0 - map_blend);
	ALBEDO = face.colour * clouds(wpos.xz, TIME) * (1.0 - map_blend);
	if (map_blend > 0.0) { EMISSION += map_colour(p, (INV_VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xz, UV2.y > 0.5) * map_blend; }
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = face.rough;
	SPECULAR = 0.3 * (1.0 - map_blend);
	AO = mix(face.open, 1.0, map_blend);
}
