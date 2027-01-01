shader_type spatial;
render_mode cull_disabled, shadows_disabled;
#include "clouds.gdshaderinc"

uniform vec3 mid : source_color;
uniform vec3 shallow : source_color;
uniform vec3 foam : source_color;
uniform vec3 dirt : source_color;
uniform float level = 1.0;
uniform float hex_size = 5.0;
uniform float front = -100.0;
uniform float sunk : hint_range(0.0, 1.0) = 0.0;
uniform float depth = 0.72;
uniform float crest = 4.5;

varying vec2 mark;
varying vec2 spot;
varying float end;
varying float hump;

void vertex() {
	mark = UV;
	spot = VERTEX.xz / hex_size;
	end = UV2.y;
	float behind = front - mark.x + (fbm(spot * 1.5) - 0.5) * 1.2;
	hump = exp(-pow((behind - 0.9) / (behind < 0.9 ? 0.55 : 1.1), 2.0));
	float filled = smoothstep(0.0, 1.0, behind);
	float rough = (fbm(spot * 2.0 - TIME * 0.5) - 0.5) * (0.25 + hump * 1.6);
	float high = (filled * depth + hump * crest * mix(0.45, 1.0, mark.y) + rough * filled) * (1.0 - sunk);
	VERTEX.y += (high - 0.06 - sunk * 0.3) * level * (1.0 - UV2.x);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float behind = front - mark.x + (fbm(spot * 1.5) - 0.5) * 1.2 + (fbm(spot * 9.0 + TIME) - 0.5) * 0.35;
	if (behind < 0.05) { discard; }
	float across = fbm(spot * 0.45) * 5.0;
	float streams = fbm(vec2(mark.x * 1.3 - TIME * 3.2, across + spot.x * 1.1 + spot.y * 1.1));
	float fine = fbm(vec2(mark.x * 3.5 - TIME * 6.0, across * 2.0 + (spot.x + spot.y) * 3.5));
	float settled = smoothstep(1.5, 11.0, behind);
	vec3 water = mix(mix(dirt * 0.9, mid, 0.12), mix(mix(mid, shallow, 0.4), dirt, 0.14), settled);
	vec3 colour = water * (0.82 + 0.36 * smoothstep(0.35, 0.7, streams));
	float white = smoothstep(0.60, 0.74, fine * 0.6 + streams * 0.4 + 0.20 * (1.0 - settled));
	white = max(white * 0.55, smoothstep(0.35, 0.95, hump) * smoothstep(0.42, 0.62, fine * 0.5 + streams * 0.5 + hump * 0.10));
	white = max(white, smoothstep(0.16, 0.05, mark.y + (fine - 0.5) * 0.12) * 0.8);
	white = max(white, smoothstep(0.30, 0.08, behind) * 0.9);
	float face = smoothstep(0.95, 0.15, behind);
	colour *= 1.0 - 0.45 * face;
	white = max(white, end * smoothstep(0.42, 0.6, fine));
	vec3 froth = foam * mix(0.72, 1.0, smoothstep(0.35, 0.65, fine)) * (1.0 - 0.25 * face);
	ALBEDO = mix(colour, froth, clamp(white, 0.0, 1.0)) * clouds((MODEL_MATRIX * vec4(spot.x * hex_size, 0.0, spot.y * hex_size, 1.0)).xz, TIME);
	ROUGHNESS = 0.45;
	SPECULAR = 0.3;
}
