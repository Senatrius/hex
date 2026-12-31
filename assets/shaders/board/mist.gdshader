shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
#include "clouds.gdshaderinc"

uniform vec3 color : source_color = vec3(0.93, 0.97, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.5;
uniform float rise = 0.8;
uniform float drift = 0.9;
uniform float haste = 1.0;
uniform float map_blend : hint_range(0.0, 1.0) = 0.0;
varying float age;
varying float dice;

void vertex() {
	dice = INSTANCE_CUSTOM.x;
	age = fract(TIME * haste * mix(0.22, 0.38, dice) + dice * 17.0);
	float grown = mix(0.45, 1.25, sqrt(age)) * INSTANCE_CUSTOM.y;
	vec3 at = MODEL_MATRIX[3].xyz + MODEL_MATRIX[2].xyz * age * drift
			+ vec3(0.0, INSTANCE_CUSTOM.y * rise * age, 0.0);
	vec3 right = INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y;
	VERTEX = (VIEW_MATRIX * vec4(at + right * grown, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(1.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 at = UV - 0.5;
	float soft = smoothstep(0.5, 0.05, length(at) + (fbm(UV * 5.0 + dice * 40.0 + TIME * 0.15) - 0.5) * 0.35);
	ALBEDO = color;
	ALPHA = soft * strength * smoothstep(0.0, 0.2, age) * smoothstep(1.0, 0.45, age) * (1.0 - map_blend);
}
