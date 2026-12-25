shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// A whirlpool on a flat disc (radius 1 in model space): foam arms winding into
// a dark hole.

uniform vec4 foam : source_color = vec4(0.88, 0.97, 1.0, 1.0);
uniform vec4 water : source_color = vec4(0.1, 0.36, 0.55, 1.0);
uniform vec4 hole : source_color = vec4(0.01, 0.05, 0.12, 1.0);
// 0: still water, 1: wide open.
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float turn = 0.0;
uniform float arms = 4.0;

varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	float r = length(at);
	float angle = atan(at.y, at.x);
	// Arms wind tighter towards the middle.
	float wave = sin(angle * arms + 9.0 * log(r + 0.08) + turn * 2.0);
	float edge = 1.0 - smoothstep(0.75, 1.0, r);
	float arm = smoothstep(0.35, 0.8, wave) * smoothstep(0.1, 0.3, r);
	float open = 1.0 - smoothstep(0.12, 0.6, r / max(strength, 0.05));
	vec3 colour = mix(water.rgb, hole.rgb, open);
	colour = mix(colour, foam.rgb, arm * (1.0 - open * 0.6));
	ALBEDO = colour;
	ALPHA = clamp(edge * strength * (0.75 + arm + open), 0.0, 1.0);
}
