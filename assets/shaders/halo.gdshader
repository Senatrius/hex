shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform vec3 color : source_color = vec3(0.35, 0.75, 1.0);
uniform float strength : hint_range(0.0, 2.0) = 0.55;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3])
			* mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	float near = 1.0 - smoothstep(0.0, 0.5, length(UV - 0.5));
	ALBEDO = color * near * near * strength * (0.92 + 0.08 * sin(TIME * 1.3));
}
