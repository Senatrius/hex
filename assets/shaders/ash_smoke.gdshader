shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Leaves a stamp wherever it is seen, so marks can show through it (see
// MarkMaterial).
stencil_mode write, compare_always, 1;
// A blanket of billowing smoke over whole hexes (see AshSmoke, HexCover): a
// sheet that follows the lie of the land, heaped up into rolling clouds, and
// rolls down to the ground along the border of every bare hex, or leans on it
// where that is higher.
#include "board/board.gdshaderinc"
#include "board/cover.gdshaderinc"

// Of one level of ground, and of the sea.
uniform float level_height = 1.0;
uniform float sea_height = 0.0;
// Over the ground, in hex sizes: its foot, and how far it heaps up.
uniform float foot = 0.35;
uniform float heap = 1.1;
// Of a cloud, in hex sizes.
uniform float cloud = 3.2;
uniform float speed = 0.05;
uniform vec3 dark : source_color = vec3(0.24, 0.21, 0.22);
uniform vec3 light : source_color = vec3(0.60, 0.55, 0.53);
uniform vec3 ember : source_color = vec3(0.75, 0.24, 0.08);
uniform float ember_strength : hint_range(0.0, 1.0) = 0.25;
uniform float opacity : hint_range(0.0, 1.0) = 0.98;
// How far in from a bare hex it is at full height, in hex sizes.
uniform float rounding = 0.6;
// How much of its edge is eaten away by the billows.
uniform float ragged : hint_range(0.0, 1.0) = 0.15;
uniform float map_blend : hint_range(0.0, 1.0) = 0.0;

// How far from a higher neighbour the sheet starts to climb it, in hex sizes.
// Less than from there to the next hex but one, or borders wouldn't meet.
const float CLIMB = 0.8;

// Map-space X/Z, and the hex it belongs to.
varying vec2 at;
varying flat vec2 owner;

// Round puffs, slowly churning. x how high, 0 to 1; yz which way it rises.
vec3 puffs(vec2 p, float churn) {
	vec2 at_cell = floor(p);
	// Puffs melt into each other: a soft minimum over the nearest few.
	float sum = 0.0001; vec2 from_middle = vec2(0.0);
	for (int i = -1; i <= 1; i++) {
		for (int j = -1; j <= 1; j++) {
			vec2 c = at_cell + vec2(float(i), float(j));
			float a = hash2(c) * 6.2832 + churn;
			vec2 d = p - (c + 0.5 + 0.32 * vec2(cos(a), sin(a * 0.8 + hash2(c + 7.0) * 6.0)));
			// Some are bigger than others.
			float far = dot(d, d) * mix(0.8, 1.5, hash2(c + 21.0));
			float w = exp(-9.0 * far);
			sum += w; from_middle += d * w;
		}
	}
	return vec3(clamp(1.0 + log(sum) / 9.0 * 1.35, 0.0, 1.0), -2.5 * from_middle / sum);
}
vec3 billow(vec2 p) {
	p /= cloud * hex_size;
	vec2 wind = vec2(TIME, TIME * 0.6) * speed;
	p += (vec2(fbm(p * 1.5 + wind), fbm(p * 1.5 + 40.0)) - 0.5) * 0.7;
	vec3 big = puffs(p + wind, TIME * 0.10);
	vec3 small = puffs(p * 2.7 + wind * 3.0 + 5.0, TIME * 0.22);
	return big * vec3(0.66, 0.66, 0.66) + small * vec3(0.34, 0.40, 0.40);
}
float ground_on(ivec2 h) {
	float level = cell(h).r;
	return level < 0.5 ? sea_height : level * level_height;
}
// The ground under the sheet at p, climbing towards higher smoky neighbours so
// that it goes on over steps.
float lie_at(vec2 p, ivec2 own) {
	float low = ground_on(own);
	float y = low;
	vec2 local = p - hex_centre(own);
	for (int k = 0; k < 6; k++) {
		ivec2 other = own + hex_dir(k);
		float next = ground_on(other);
		float there = cover_on(other);
		if (there > 0.0 && next > low) {
			float away = smoothstep(0.0, CLIMB, max(hex_distance(local - hex_centre(hex_dir(k))), 0.0));
			y = max(y, mix(low, next, there * (1.0 - away)));
		}
	}
	return y;
}

void vertex() {
	at = VERTEX.xz;
	owner = UV;
	ivec2 own = ivec2(round(UV));
	float here = cover_on(own);
	if (here <= 0.0) {
		// All of the hex in one point: nothing to draw.
		VERTEX = vec3(0.0);
	} else {
		vec2 p = (at + board_origin) / hex_size;
		vec2 local = p - hex_centre(own);
		float low = ground_on(own);
		float full = lie_at(p, own) + hex_size * (foot + heap * billow(at).x) * here;
		float y = full;
		for (int k = 0; k < 6; k++) {
			ivec2 other = own + hex_dir(k);
			float bare = 1.0 - cover_on(other);
			if (bare > 0.0) {
				float edge = min(full, max(low, ground_on(other)));
				float rise = round_off(hex_distance(local - hex_centre(hex_dir(k))), rounding);
				y = min(y, mix(full, mix(edge, full, rise), bare));
			}
		}
		VERTEX.y = y + 0.01 * hex_size;
	}
}

void fragment() {
	ivec2 own = ivec2(round(owner));
	float here = cover_on(own);
	vec2 p = (at + board_origin) / hex_size;
	float gaps[6]; bool ends;
	cover_gaps(own, false, gaps, ends);
	// It doesn't end where it leans on higher ground.
	for (int k = 0; k < 6 && ends; k++) {
		gaps[k] *= 1.0 - clamp((ground_on(own + hex_dir(k)) - ground_on(own)) / (0.4 * heap * hex_size), 0.0, 1.0);
	}
	vec3 cloud_here = billow(at);
	float lift = cloud_here.x;
	float rise = 1.0;
	vec2 slope = vec2(0.0);
	if (ends) {
		rise = cover_rise(p, own, gaps, rounding);
		float e = 0.05;
		slope = vec2(cover_rise(p + vec2(e, 0.0), own, gaps, rounding) - rise,
				cover_rise(p + vec2(0.0, e), own, gaps, rounding) - rise) / e * (foot + heap * lift);
		slope /= sqrt(1.0 + dot(slope, slope));
	}
	float thick = rise * here;
	thick -= (1.0 - lift) * ragged * (1.0 - smoothstep(0.5, 1.0, thick));
	ALPHA = opacity * smoothstep(0.0, 0.3, thick) * (1.0 - map_blend);
	if (ALPHA < 0.01) { discard; }
	// Lit from one side, dark in the creases between puffs.
	float lit = clamp(0.40 + dot(cloud_here.yz, vec2(-0.24, 0.17)) + (lift - 0.6) * 0.9
			+ (fbm(at / hex_size * 3.0 + TIME * 0.05) - 0.5) * 0.35
			// Its edges turn away from the light, and are dark at the foot.
			+ dot(slope, vec2(-0.24, 0.17)) * 0.8 - (1.0 - rise) * 0.3, 0.0, 1.0);
	vec3 colour = mix(dark, light, lit);
	// Fire under it, here and there.
	float fire = smoothstep(0.58, 0.75, fbm(at / hex_size * 0.22 + TIME * 0.01)) * (1.0 - lift);
	ALBEDO = colour + ember * fire * ember_strength * (0.8 + 0.2 * sin(TIME * 1.3 + at.x));
}
