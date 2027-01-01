shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
#include "clouds.gdshaderinc"

uniform vec3 color : source_color = vec3(0.95, 0.96, 0.95);
uniform float strength : hint_range(0.0, 1.0) = 0.6;
uniform float level = 1.0;
uniform float front = -100.0;
uniform float sunk : hint_range(0.0, 1.0) = 0.0;

varying float seen;
varying float dice;

void vertex() {
	float behind = front - INSTANCE_CUSTOM.x - INSTANCE_CUSTOM.y * 0.8;
	float age = clamp(behind / 2.6, 0.0, 1.0);
	dice = INSTANCE_CUSTOM.y;
	seen = smoothstep(0.0, 0.12, age) * smoothstep(1.0, 0.25, age) * (1.0 - sunk);
	float size = INSTANCE_CUSTOM.z * mix(0.5, 1.7, age) * step(0.001, seen);
	vec3 at = MODEL_MATRIX[3].xyz + vec3(0.0, level * (3.4 + 3.0 * age), 0.0);
	vec3 right = INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y;
	VERTEX = (VIEW_MATRIX * vec4(at + right * size, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(1.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 at = UV - 0.5;
	float soft = smoothstep(0.5, 0.05, length(at) + (fbm(UV * 5.0 + dice * 40.0 + TIME * 0.3) - 0.5) * 0.4);
	ALBEDO = color;
	ALPHA = soft * strength * seen;
}
