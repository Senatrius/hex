shader_type spatial;
render_mode unshaded, cull_disabled;

// Water with the hex grid drawn on it, for the painter's preview. Works in map
// space: the mesh's vertices are map-space positions.

uniform float hex_size = 1.0;
// HexGrid.origin, X and Z.
uniform vec2 grid_origin = vec2(0.0);
uniform vec4 water_color : source_color = vec4(0.16, 0.36, 0.52, 1.0);
uniform vec4 line_color : source_color = vec4(0.7, 0.85, 0.95, 0.6);
// Line width as a part of hex_size.
uniform float line_width = 0.04;

varying vec2 map_xz;

const float SQRT3 = 1.7320508;

void vertex() {
	map_xz = VERTEX.xz;
}

void fragment() {
	// The same maths as HexGrid.world_to_axial() and _round_axial().
	vec2 p = map_xz + grid_origin;
	float r = p.x / (1.5 * hex_size);
	float q = p.y / (SQRT3 * hex_size) - r * 0.5;
	float s = -q - r;
	vec3 rounded = round(vec3(q, r, s));
	vec3 moved = abs(rounded - vec3(q, r, s));
	if (moved.x > moved.y && moved.x > moved.z) {
		rounded.x = -rounded.y - rounded.z;
	} else if (moved.y > moved.z) {
		rounded.y = -rounded.x - rounded.z;
	}
	vec2 centre = vec2(1.5 * hex_size * rounded.y, SQRT3 * hex_size * (rounded.x + rounded.y * 0.5));
	vec2 d = p - centre;
	// Hexes have corners along X, so their sides face Z and +-30 degrees from it.
	float to_side = max(abs(d.y), max(abs(dot(d, vec2(0.8660254, 0.5))),
			abs(dot(d, vec2(0.8660254, -0.5)))));
	float from_edge = hex_size * SQRT3 * 0.5 - to_side;
	float blur = fwidth(from_edge);
	float line = 1.0 - smoothstep(line_width * hex_size, line_width * hex_size + blur, from_edge);
	ALBEDO = mix(water_color.rgb, line_color.rgb, line * line_color.a);
}
