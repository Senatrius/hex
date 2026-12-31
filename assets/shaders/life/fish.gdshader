shader_type spatial;
render_mode cull_disabled;
#include "life.gdshaderinc"

uniform float leap = 1.6;
uniform float leap_height = 1.0;
uniform float leap_seconds = 0.9;
uniform vec3 foam : source_color = vec3(0.85, 0.95, 1.0);
varying float is_ring;

void vertex() {
	vec4 its = INSTANCE_CUSTOM;
	is_ring = UV2.x;
	float every = mix(7.0, 16.0, its.x);
	float since = mod(TIME + its.w * every, every) / leap_seconds;
	float spin = its.x * 40.0;
	if (is_ring > 0.5) {
		float age = UV2.x > 1.5 ? since - 1.0 : since;
		float grown = clamp(age / 1.4, 0.0, 1.0);
		float show = step(0.0, age) * step(age, 1.4);
		VERTEX = vec3(UV.x, 0.0, UV.y) * (0.15 + grown * 0.75 + VERTEX.y * 0.14 * (1.0 - grown)) * show;
		VERTEX.y = 0.03;
		VERTEX.z += (UV2.x > 1.5 ? 0.5 : -0.5) * leap;
	} else {
		float at = clamp(since, 0.0, 1.0);
		float pitch = (at - 0.5) * 2.2;
		VERTEX.yz = mat2(vec2(cos(pitch), -sin(pitch)), vec2(sin(pitch), cos(pitch))) * VERTEX.yz;
		VERTEX *= step(since, 1.0);
		VERTEX += vec3(0.0, sin(at * 3.14159) * leap_height - 0.15, (at - 0.5) * leap);
	}
	turn(VERTEX, spin);
}

void fragment() {
	ALBEDO = is_ring > 0.5 ? foam : COLOR.rgb;
	ROUGHNESS = 0.4;
}
