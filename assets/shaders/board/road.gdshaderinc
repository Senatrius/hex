#include "clouds.gdshaderinc"

uniform float hex_size = 5.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float across(vec2 uv) {
	return abs(uv.x) + (fbm(wpos.xz / hex_size * 9.0) - 0.5) * 0.35;
}
