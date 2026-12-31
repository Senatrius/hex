shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "life.gdshaderinc"

void vertex() {
	vec4 its = INSTANCE_CUSTOM;
	float size = length(MODEL_MATRIX[0].xyz);
	float beat = 0.35 + 0.95 * abs(sin(TIME * 7.0 + its.x * 60.0));
	VERTEX.xy = vec2(VERTEX.x * cos(beat), abs(VERTEX.x) * sin(beat));
	float t = TIME * 0.55 + its.x * 100.0;
	vec3 off = vec3(sin(t) + 0.5 * sin(t * 2.3 + 1.0), 0.0, cos(t * 0.8) + 0.5 * cos(t * 1.9)) * its.y;
	vec2 way = vec2(cos(t) + 1.15 * cos(t * 2.3 + 1.0), -0.8 * sin(t * 0.8) - 0.95 * sin(t * 1.9));
	off.y = 0.35 * sin(TIME * 2.1 + its.w * 40.0) + 0.12 * sin(TIME * 9.0 + its.w * 20.0);
	turn(VERTEX, atan(way.x, way.y));
	VERTEX += off / size;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
