shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "life.gdshaderinc"

uniform float speed = 4.5;
uniform float beats = 9.0;
uniform float flutter : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	vec4 its = INSTANCE_CUSTOM;
	float size = length(MODEL_MATRIX[0].xyz);
	float way = its.w > 0.5 ? 1.0 : -1.0;
	float round_at = way * TIME * speed / max(its.y, 0.5) + its.z * 6.2832;
	float effort = max(smoothstep(-0.2, 0.5, sin(TIME * 0.45 + its.x * 20.0)), 0.12);
	float beat = sin(TIME * beats * mix(0.85, 1.15, its.x) + its.x * 40.0);
	VERTEX.y += abs(VERTEX.x) * (0.12 + beat * 0.65 * effort);
	VERTEX.xy = mat2(vec2(0.94, 0.34 * way), vec2(-0.34 * way, 0.94)) * VERTEX.xy;
	float heading = -round_at + (way > 0.0 ? 3.14159 : 0.0);
	turn(VERTEX, heading);
	turn(NORMAL, heading);
	vec3 off = vec3(cos(round_at), 0.0, sin(round_at)) * its.y;
	off += vec3(sin(TIME * 3.1 + its.x * 50.0), sin(TIME * 4.3 + its.w * 50.0), cos(TIME * 2.7 + its.x * 30.0)) * flutter;
	off.y += sin(TIME * 0.6 + its.w * 30.0) * 0.5;
	VERTEX += off / size;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
