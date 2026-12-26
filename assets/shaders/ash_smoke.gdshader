shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// A blanket of billowing smoke over the island (see AshSmoke): a sheet that
// follows the lie of the land, heaped up into rolling clouds.
#include "board/clouds.gdshaderinc"

// Where it lies, 0 to 1, and how high the ground is (a part of `top`).
uniform sampler2D where_tex : filter_linear, repeat_disable;
uniform sampler2D ground_tex : filter_linear, repeat_disable;
uniform vec2 from;
uniform vec2 size;
uniform float hex_size = 5.0;
uniform float top = 12.0;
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
// How much of its edge is eaten away by the billows.
uniform float ragged : hint_range(0.0, 1.0) = 0.55;
// All of it: 0 before it has rolled in.
uniform float cover : hint_range(0.0, 1.0) = 1.0;
uniform float map_blend : hint_range(0.0, 1.0) = 0.0;

varying vec2 at;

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
float lies(vec2 p) {
	return texture(where_tex, (p - from) / size).r * cover;
}

void vertex() {
	at = from + UV * size;
	float here = lies(at);
	VERTEX.y = texture(ground_tex, (at - from) / size).r * top
			+ hex_size * (foot + heap * billow(at).x) * smoothstep(0.0, 0.8, here);
}

void fragment() {
	float here = lies(at);
	vec3 cloud_here = billow(at);
	float lift = cloud_here.x;
	float thick = here - (1.0 - lift) * ragged * (1.0 - smoothstep(0.75, 1.0, here));
	ALPHA = opacity * smoothstep(0.08, 0.42, thick) * (1.0 - map_blend);
	if (ALPHA < 0.01) { discard; }
	// Lit from one side, dark in the creases between puffs.
	float lit = clamp(0.40 + dot(cloud_here.yz, vec2(-0.24, 0.17)) + (lift - 0.6) * 0.9
			+ (fbm(at / hex_size * 3.0 + TIME * 0.05) - 0.5) * 0.35, 0.0, 1.0);
	vec3 colour = mix(dark, light, lit);
	// Fire under it, here and there.
	float fire = smoothstep(0.58, 0.75, fbm(at / hex_size * 0.22 + TIME * 0.01)) * (1.0 - lift);
	ALBEDO = colour + ember * fire * ember_strength * (0.8 + 0.2 * sin(TIME * 1.3 + at.x));
}
