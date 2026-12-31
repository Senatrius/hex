shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "life.gdshaderinc"

uniform float speed = 0.45;

void vertex() {
	vec4 its = INSTANCE_CUSTOM;
	float size = length(MODEL_MATRIX[0].xyz);
	float round_at = TIME * speed / max(its.y, 0.5) + its.z * 6.2832;
	float roll = sin(TIME * 1.1 + its.x * 30.0) * 0.07;
	VERTEX.xy = mat2(vec2(cos(roll), sin(roll)), vec2(-sin(roll), cos(roll))) * VERTEX.xy;
	VERTEX.y += sin(TIME * 0.9 + its.w * 30.0) * 0.04;
	turn(VERTEX, 3.14159 - round_at);
	turn(NORMAL, 3.14159 - round_at);
	VERTEX += vec3(cos(round_at), 0.0, sin(round_at)) * its.y / size;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
