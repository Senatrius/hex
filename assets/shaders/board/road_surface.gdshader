shader_type spatial;
render_mode blend_mix, depth_draw_never;
#include "clouds.gdshaderinc"

/** The road lies along the picture's width, in its middle; its alpha is the road's edge. */
uniform sampler2D albedo_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D roughness_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
/** How much of the picture's height is the strip the road is drawn on. */
uniform float shown : hint_range(0.1, 1.0) = 0.46;
uniform vec3 sand : source_color = vec3(0.78, 0.67, 0.48);
uniform vec3 rut : source_color = vec3(0.68, 0.54, 0.37);
uniform float rut_strength : hint_range(0.0, 1.0) = 0.55;
uniform float strength : hint_range(0.0, 2.0) = 1.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = vec2(UV.y, 0.5 + UV.x * 0.5 * shown);
	vec4 drawing = texture(albedo_tex, at);
	vec3 around = pow(textureLod(albedo_tex, vec2(at.x, 0.5), 6.0).rgb, vec3(2.2)) + 0.002;
	float mark = dot((pow(drawing.rgb, vec3(2.2)) + 0.002) / around, vec3(0.3, 0.6, 0.1));
	float ruts = 1.0 - smoothstep(0.10, 0.22, abs(abs(UV.x) - 0.34));
	ALBEDO = mix(sand, rut, ruts * rut_strength) * pow(mark, strength) * clouds(wpos.xz, TIME);
	ALPHA = drawing.a * COLOR.a;
	NORMAL_MAP = texture(normal_tex, at).rgb;
	ROUGHNESS = texture(roughness_tex, at).r;
	SPECULAR = 0.3;
}
