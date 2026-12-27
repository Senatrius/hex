shader_type spatial;
render_mode specular_disabled;
// Houses and all that stands in towns, under the same clouds as the ground.
// Roofs (vertex colour alpha 1) take the instance's colour. The rest takes
// `swatches`, by the number in UV.x; UV.y is how much it glows.
#include "clouds.gdshaderinc"

uniform vec3 swatches[16] : source_color;
uniform float glow = 1.4;
// Height of the shade at the foot of things, in world units, and how dark.
uniform float mesh_height = 1.2;
uniform float foot_shade : hint_range(0.0, 1.0) = 0.25;
// How much houses differ in brightness.
uniform float variation : hint_range(0.0, 0.5) = 0.1;
// Snow lying on whatever faces up (BoardStyle.snow_cap): 0 none, 1 thick.
uniform float snow_cap : hint_range(0.0, 1.0) = 0.0;
uniform vec3 snow_color : source_color = vec3(0.88, 0.92, 0.97);
// Sinks into the ground as the strategy map comes up (1: gone).
uniform float map_blend : hint_range(0.0, 1.0) = 0.0;

varying float up;
varying vec3 wpos;
varying vec3 wnormal;
varying flat vec3 own;
varying flat float light;

void vertex() {
	up = VERTEX.y / mesh_height;
	own = COLOR.a > 0.5 ? COLOR.rgb : swatches[int(UV.x + 0.5)];
	own *= 1.0 + variation * (2.0 * hash2(floor(MODEL_MATRIX[3].xz * 8.0)) - 1.0);
	light = UV.y;
	VERTEX *= 1.0 - map_blend;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	float lying = snow_cap * smoothstep(0.62, 0.8, normalize(wnormal).y + (fbm(wpos.xz * 1.3) - 0.5) * 0.3);
	vec3 colour = mix(own, snow_color, lying);
	ALBEDO = colour * mix(1.0 - foot_shade, 1.0, smoothstep(0.0, 1.0, up)) * clouds(wpos.xz, TIME);
	EMISSION = own * light * glow;
	ROUGHNESS = 1.0;
}
