shader_type spatial;
render_mode specular_disabled, cull_back;
// Leaves a stamp wherever it is seen, so marks can show through it (see
// MarkMaterial). Drawn after everything solid (render_priority).
stencil_mode write, compare_always, 1;
// A thick, puffy layer of snow on hexes (see DeepSnowMesh). How much of it is
// left where comes from a picture of the island from above (see DeepSnow).
#include "board.gdshaderinc"

// Red: how much snow is left, 0 to 1. Untouched snow is REST.
uniform sampler2D left_tex : filter_linear, repeat_disable;
// Map-space X/Z of the picture's corner, and its size.
uniform vec2 left_from;
uniform vec2 left_size;
// Of untouched snow, in world units.
uniform float depth = 1.5;
uniform vec3 snow : source_color = vec3(0.95, 0.97, 1.0);
// In hollows and where it lies thin.
uniform vec3 shade : source_color = vec3(0.62, 0.74, 0.90);
uniform float sparkle : hint_range(0.0, 1.0) = 0.5;
// Sinks into the ground as the strategy map comes up (1: gone).
uniform float map_blend : hint_range(0.0, 1.0) = 0.0;

const float REST = 0.8;

varying vec3 mpos;
varying vec3 wpos;
// How far the layer has risen from its edge (0 to 1), and its slope there.
varying float body;
varying vec2 slope;

float left_at(vec2 at) {
	return texture(left_tex, (at - left_from) / left_size).r / REST;
}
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
float height(vec2 at) {
	return left_at(at) * lumps(at) * pillow(at) * depth;
}

void vertex() {
	mpos = VERTEX;
	body = COLOR.r;
	slope = UV;
	// Averaged over about the mesh's own spacing, or steep walls look like teeth.
	float s = 0.07 * hex_size;
	float lift = 0.2 * (height(VERTEX.xz) + height(VERTEX.xz + vec2(s, s)) + height(VERTEX.xz + vec2(-s, s))
			+ height(VERTEX.xz + vec2(s, -s)) + height(VERTEX.xz - vec2(s, s)));
	VERTEX.y += lift * body * (1.0 - map_blend);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float here = left_at(mpos.xz);
	// Trodden through: the ground shows.
	if (here * body < 0.05 || map_blend > 0.95) { discard; }
	float e = 0.06 * hex_size;
	float h = height(mpos.xz);
	vec2 rise = vec2(height(mpos.xz + vec2(e, 0.0)) - height(mpos.xz - vec2(e, 0.0)),
			height(mpos.xz + vec2(0.0, e)) - height(mpos.xz - vec2(0.0, e))) / (2.0 * e);
	rise = rise * body + slope * h;
	vec3 n = normalize(vec3(-rise.x, 1.0, -rise.y));
	// Thin snow is blue, and so are the foot of every bank and every hollow.
	float full = clamp(here * body, 0.0, 1.0);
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
