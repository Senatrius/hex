shader_type spatial;
render_mode specular_disabled, cull_back;
// Leaves a stamp wherever it is seen, so marks can show through it (see
// MarkMaterial). Drawn after everything solid (render_priority).
stencil_mode write, compare_always, 1;
// A thick, puffy layer of snow over whole hexes (see DeepSnow, HexCover).
#include "board.gdshaderinc"
#include "cover.gdshaderinc"

// Of the snow, in world units.
uniform float depth = 1.5;
uniform vec3 snow : source_color = vec3(0.95, 0.97, 1.0);
// In hollows and at the foot of its edges.
uniform vec3 shade : source_color = vec3(0.62, 0.74, 0.90);
uniform float sparkle : hint_range(0.0, 1.0) = 0.5;
// Sinks into the ground as the strategy map comes up (1: gone).
uniform float map_blend : hint_range(0.0, 1.0) = 0.0;

// How far in from a bare hex it is at full height, in hex sizes.
uniform float rounding = 0.42;

varying vec3 mpos;
varying vec3 wpos;
varying flat vec2 owner;

float lumps(vec2 at) {
	return 0.82 + 0.36 * fbm(at / hex_size * 1.7) + 0.10 * fbm(at / hex_size * 5.0 + 7.0);
}
// Every hex is a pillow, so the grid shows through the snow.
float pillow(vec2 at) {
	vec2 p = (at + board_origin) / hex_size;
	vec2 local = abs(p - hex_centre(hex_at(p)));
	float edge = SQ3 * 0.5 - max(local.y, dot(local, vec2(SQ3 * 0.5, 0.5)));
	return mix(0.72, 1.0, smoothstep(0.0, 0.30, edge));
}
// How far it has risen off the ground, 0 to 1.
float body(vec2 at, ivec2 own, float here, float gaps[6], bool ends) {
	return here * (ends ? cover_rise((at + board_origin) / hex_size, own, gaps, rounding) : 1.0);
}
float height(vec2 at, ivec2 own, float here, float gaps[6], bool ends) {
	return body(at, own, here, gaps, ends) * lumps(at) * pillow(at) * depth;
}

void vertex() {
	mpos = VERTEX;
	owner = UV;
	ivec2 own = ivec2(round(UV));
	float gaps[6]; bool ends;
	cover_gaps(own, true, gaps, ends);
	VERTEX.y += height(VERTEX.xz, own, cover_on(own), gaps, ends) * (1.0 - map_blend);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ivec2 own = ivec2(round(owner));
	float here = cover_on(own);
	if (here <= 0.0 || map_blend > 0.95) { discard; }
	float gaps[6]; bool ends;
	cover_gaps(own, true, gaps, ends);
	float full = body(mpos.xz, own, here, gaps, ends);
	if (full < 0.05) { discard; }
	float e = 0.05 * hex_size;
	vec2 rise = vec2(height(mpos.xz + vec2(e, 0.0), own, here, gaps, ends)
			- height(mpos.xz - vec2(e, 0.0), own, here, gaps, ends),
			height(mpos.xz + vec2(0.0, e), own, here, gaps, ends)
			- height(mpos.xz - vec2(0.0, e), own, here, gaps, ends)) / (2.0 * e);
	vec3 n = normalize(vec3(-rise.x, 1.0, -rise.y));
	// Blue at the foot of every edge and in every hollow.
	vec3 colour = mix(shade, snow, smoothstep(0.15, 0.85, full) * (0.55 + 0.45 * smoothstep(0.35, 0.95, n.y)));
	colour *= 0.95 + 0.1 * fbm(mpos.xz / hex_size * 0.6);
	vec2 grain = floor(mpos.xz * 9.0);
	float glint = step(0.996, hash2(grain)) * step(0.6, sin(TIME * 1.5 + hash2(grain + 3.0) * 40.0));
	ALBEDO = colour * clouds(wpos.xz, TIME);
	EMISSION = vec3(glint * sparkle * full * 0.6);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	// Light seeps into snow: its shaded sides are never dark.
	BACKLIGHT = vec3(0.10, 0.13, 0.19);
	ROUGHNESS = 1.0;
}
