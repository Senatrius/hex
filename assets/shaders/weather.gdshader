shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 color : source_color = vec3(1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.9;
uniform vec3 middle;
uniform float box = 60.0;
uniform float size = 0.0022;
uniform vec3 drift = vec3(0.03, -0.09, 0.015);
uniform float sway = 0.012;
uniform float streak = 1.0;
uniform float clock = 0.0;

varying float fade;

void vertex() {
	vec3 seed = MODEL_MATRIX[3].xyz;
	vec3 at = seed + drift * clock * (0.7 + 0.6 * seed.x);
	at.xz += sin(TIME * (0.6 + seed.y) + seed.zx * 40.0) * sway;
	at = fract(at - middle / box) - 0.5;
	fade = 1.0 - smoothstep(0.35, 0.5, max(abs(at.x), max(abs(at.y), abs(at.z))));
	vec3 view = (VIEW_MATRIX * vec4(middle + at * box, 1.0)).xyz;
	vec2 along = (VIEW_MATRIX * vec4(drift, 0.0)).xy;
	along = streak > 1.0 && length(along) > 0.0 ? normalize(along) : vec2(0.0, 1.0);
	view.xy += (vec2(along.y, -along.x) * VERTEX.x + along * VERTEX.y * streak) * box * size * (0.6 + 0.8 * seed.z);
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
}

void fragment() {
	ALBEDO = color;
	ALPHA = opacity * fade * smoothstep(0.5, 0.2, distance(UV, vec2(0.5)));
}
