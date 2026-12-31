shader_type spatial;
render_mode specular_disabled;
#include "clouds.gdshaderinc"

uniform vec3 second_color : source_color = vec3(0.12, 0.07, 0.04);
uniform float mesh_height = 1.0;
uniform float foot_shade : hint_range(0.0, 1.0) = 0.45;
uniform float snow_cap : hint_range(0.0, 1.0) = 0.0;
uniform vec3 snow_color : source_color = vec3(0.88, 0.92, 0.97);
uniform float sway : hint_range(0.0, 0.3) = 0.0;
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
	if (sway > 0.0) {
		vec3 foot = MODEL_MATRIX[3].xyz;
		float gust = 0.45 + fbm(foot.xz * 0.12 + TIME * vec2(0.35, 0.2));
		float bend = sway * gust * up * up * mesh_height;
		vec3 push = vec3(sin(TIME * 1.5 + foot.x * 0.4 + foot.z * 0.3) + 0.5, 0.0, 0.5 * cos(TIME * 1.1 + foot.z * 0.5)) * bend * length(MODEL_MATRIX[0].xyz);
		VERTEX += (vec4(push, 0.0) * MODEL_MATRIX).xyz / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	}
	wnormal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 colour = mix(COLOR.rgb, second_color, step(0.5, part));
	float lying = snow_cap * smoothstep(0.62, 0.8, normalize(wnormal).y + (fbm(wpos.xz * 1.3) - 0.5) * 0.3);
	colour = mix(colour, snow_color, lying);
	ALBEDO = colour * mix(1.0 - foot_shade, 1.08, smoothstep(0.0, 0.8, up)) * clouds(wpos.xz, TIME);
	ROUGHNESS = 1.0;
}
