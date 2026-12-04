shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// UV.x runs along the ribbon from the feeder (0) to the tower it feeds (1),
// UV.y across it.

uniform vec4 color : source_color = vec4(0.45, 0.8, 1.0, 1.0);
// How visible the ribbon is between pulses.
uniform float base_alpha : hint_range(0.0, 1.0) = 0.3;
// Where a pulse is along the ribbon, 0 to 1. Negative means no pulse.
uniform float pulse = -1.0;
// Length of the pulse's glow, as a part of the ribbon.
uniform float pulse_width : hint_range(0.01, 1.0) = 0.12;
// Speed of the faint flow towards the tower that shows which way it feeds.
uniform float flow_speed = 0.6;

void fragment() {
	float across = abs(UV.y - 0.5) * 2.0;
	float edge = 1.0 - smoothstep(0.4, 1.0, across);
	float flow = 0.5 + 0.5 * sin((UV.x - TIME * flow_speed) * 18.0);
	float glow = 0.0;
	if (pulse >= 0.0) {
		float d = (UV.x - pulse) / pulse_width;
		glow = exp(-d * d);
	}
	ALBEDO = mix(color.rgb, vec3(1.0), glow * 0.6);
	ALPHA = clamp((base_alpha * (0.7 + 0.3 * flow) + glow) * edge, 0.0, 1.0);
}
