// Shared by the painted road's two layers. UV.x runs across the road (-1 to 1
// is its full width), COLOR.a fades its open ends out.
#include "clouds.gdshaderinc"

uniform float hex_size = 5.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Ragged distance from the road's middle.
float across(vec2 uv) {
	return abs(uv.x) + (fbm(wpos.xz / hex_size * 9.0) - 0.5) * 0.35;
}
