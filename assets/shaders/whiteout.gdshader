shader_type canvas_item;
// Weather blowing across the screen, thickest round its edges: snow (Blizzard)
// or dark sheets of rain (Thunderstorm).
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec3 color : source_color = vec3(0.93, 0.96, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 1.0;
// How much it hides at the edges and in the middle, at most.
uniform float at_edges : hint_range(0.0, 1.0) = 0.88;
uniform float in_middle : hint_range(0.0, 1.0) = 0.22;
// Where it starts to thicken, from the middle (0) to the corners (1).
uniform float clear_to : hint_range(0.0, 1.0) = 0.22;
// Screen heights per second.
uniform float wind = 0.9;
// Which way it blows on the screen.
uniform vec2 direction = vec2(0.94, 0.34);
// How much the streaks in it show.
uniform float streaky = 0.5;

void fragment() {
	vec2 p = UV - 0.5;
	float edge = smoothstep(clear_to, 1.0, length(p) * 1.4142);
	p.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	// Along the wind and across it.
	vec2 w = vec2(dot(p, direction), dot(p, vec2(-direction.y, direction.x)));
	float gusts = texture(noise_tex, vec2(w.x * 0.5 - TIME * wind * 0.35, w.y * 0.7)).r;
	float streaks = texture(noise_tex, vec2(w.x * 0.45 - TIME * wind, w.y * 4.0)).r
			* texture(noise_tex, vec2(w.x * 0.8 - TIME * wind * 1.7, w.y * 7.0 + 0.4)).r;
	float thick = mix(in_middle, at_edges, edge) * (0.65 + 0.7 * gusts) + (streaks - 0.25) * streaky;
	COLOR = vec4(color, clamp(thick, 0.0, 0.95) * strength);
}
