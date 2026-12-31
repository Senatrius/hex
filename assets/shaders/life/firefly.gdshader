shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

varying float lit;

void vertex() {
	vec4 its = INSTANCE_CUSTOM;
	float size = length(MODEL_MATRIX[0].xyz);
	float t = TIME * 0.35 + its.x * 100.0;
	vec3 at = MODEL_MATRIX[3].xyz + vec3(sin(t) + 0.6 * sin(t * 2.1), 0.5 * sin(t * 1.7 + its.w * 9.0), cos(t * 0.9) + 0.6 * cos(t * 1.7)) * its.y;
	lit = smoothstep(-0.1, 0.8, sin(TIME * mix(0.7, 1.4, its.w) + its.x * 60.0));
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(VERTEX.xy * size, 0.0);
	MODELVIEW_MATRIX = mat4(1.0);
}

void fragment() {
	float near = 1.0 - smoothstep(0.0, 0.5, length(UV - 0.5));
	ALBEDO = (COLOR.rgb * near * near + vec3(smoothstep(0.75, 0.95, near))) * lit;
}
