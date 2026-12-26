shader_type spatial;
render_mode specular_disabled;
// Trees, bushes and rocks on the board: the instance colour, darker near the
// ground so a forest reads as one mass, under the same clouds as the ground.
// Vertices with a vertex colour alpha of 0 are the second part (a trunk).
#include "clouds.gdshaderinc"

uniform vec3 second_color : source_color = vec3(0.12, 0.07, 0.04);
// Height of the mesh, in its own units, for the shading.
uniform float mesh_height = 1.0;
uniform float foot_shade : hint_range(0.0, 1.0) = 0.45;
// Snow lying on whatever faces up (BoardStyle.snow_cap): 0 none, 1 thick.
uniform float snow_cap : hint_range(0.0, 1.0) = 0.0;
uniform vec3 snow_color : source_color = vec3(0.88, 0.92, 0.97);
// Sinks into the ground as the strategy map comes up (1: gone).
uniform float map_blend : hint_range(0.0, 1.0) = 0.0;

varying float up;
varying float part;
varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	up = VERTEX.y / mesh_height;
	part = 1.0 - COLOR.a;
	VERTEX *= 1.0 - map_blend;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 colour = mix(COLOR.rgb, second_color, step(0.5, part));
	float lying = snow_cap * smoothstep(0.62, 0.8, normalize(wnormal).y + (fbm(wpos.xz * 1.3) - 0.5) * 0.3);
	colour = mix(colour, snow_color, lying);
	ALBEDO = colour * mix(1.0 - foot_shade, 1.08, smoothstep(0.0, 0.8, up)) * clouds(wpos.xz, TIME);
	ROUGHNESS = 1.0;
}
