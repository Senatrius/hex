// Toon-like water, based on "Water Shader Toon-like (Godot 4.4)" by yogurt,
// https://godotshaders.com/shader/water-shader-toon-like-godot-4-4/ (CC0).
//
// Changes from the original:
// - Faceted waves: the surface is moved by scrolling noise and flat-shaded
//   per triangle, to match the faceted terrain (turn off `faceted` for the
//   original smooth look). The normal-map ripples stay as a detail layer.
// - Sizes are in hexes, not world units: the mesh's UV is its position in
//   hex sizes (HexWater does this), so the look keeps when hex_size changes.
// - Shore foam also comes from the mesh (UV2.x is the distance to the shore in
//   hexes), so it shows along walls and when looking straight down, where
//   depth-based foam can't. Depth-based foam is still added on top.
// - UV2.y = 1 marks the bottom of the water's side at the map's edge, which
//   the waves don't move.
// - The depth buffer is read correctly in every renderer (Compatibility
//   stores it differently).
// - Shallow water is clearer than deep water.
// - Renamed uniforms, with usable defaults.
//
// The water's node sits at the water surface: depth is measured from its
// height.
shader_type spatial;
// Both sides, so the side at the map's edge closes the water from inside too.
render_mode world_vertex_coords, cull_disabled;

group_uniforms colors;
uniform vec3 shallow_color : source_color = vec3(0.25, 0.62, 0.7);
uniform vec3 deep_color : source_color = vec3(0.06, 0.22, 0.4);
// How deep (world units) the water must be to be fully deep_color.
uniform float deep_depth : hint_range(0.05, 10.0) = 2.5;
uniform vec3 fresnel_color : source_color = vec3(0.75, 0.9, 1.0);
uniform float shallow_alpha : hint_range(0.0, 1.0) = 0.45;
uniform float deep_alpha : hint_range(0.0, 1.0) = 0.9;
uniform float roughness : hint_range(0.0, 1.0) = 0.05;

group_uniforms waves;
// Flat-shaded facets; off is the smooth original look.
uniform bool faceted = true;
// Noise for the waves and the ripples.
uniform sampler2D wave_noise : repeat_enable, filter_linear;
// Wave size in hexes.
uniform float wave_size : hint_range(0.5, 20.0) = 2.5;
// Wave height in world units.
uniform float wave_height : hint_range(0.0, 1.0) = 0.15;
uniform float wave_speed : hint_range(0.0, 2.0) = 0.15;
// Direction the waves and ripples drift in.
uniform vec2 direction = vec2(-0.2, 1.0);

group_uniforms ripples;
uniform sampler2D ripple_normal_a : hint_normal, repeat_enable, filter_linear;
uniform sampler2D ripple_normal_b : hint_normal, repeat_enable, filter_linear;
// Ripple size in hexes.
uniform float ripple_size : hint_range(0.1, 20.0) = 3.0;
uniform float ripple_speed : hint_range(0.0, 2.0) = 0.08;
// How much the ripples show.
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.15;

group_uniforms foam;
uniform vec3 foam_color : source_color = vec3(0.95, 0.98, 1.0);
// Noise that breaks the foam up.
uniform sampler2D foam_noise : repeat_enable, filter_linear;
// Foam band along the shore, in hexes (from the mesh).
uniform float shore_foam_width : hint_range(0.0, 1.0) = 0.18;
// Foam where the water is shallower than this, in world units (from depth).
uniform float depth_foam : hint_range(0.0, 2.0) = 0.08;
// Foam noise size in hexes.
uniform float foam_size : hint_range(0.1, 10.0) = 1.5;
// How much of the band the noise eats away (0: solid band).
uniform float foam_breakup : hint_range(0.0, 1.0) = 0.5;
uniform float foam_speed : hint_range(0.0, 2.0) = 0.1;

uniform sampler2D depth_texture : hint_depth_texture;

varying vec2 hex_position;
varying float shore_distance;

float wave(vec2 position) {
	vec2 drift = normalize(direction) * TIME * wave_speed;
	float a = texture(wave_noise, (position + drift) / wave_size).r;
	float b = texture(wave_noise, (position.yx - drift * 0.7) / (wave_size * 0.63)).r;
	return (a + b - 1.0) * wave_height;
}

float fresnel_schlick(vec3 view_dir, vec3 normal) {
	float f0 = 0.02;
	float cos_theta = clamp(dot(normalize(view_dir), normalize(normal)), 0.0, 1.0);
	return f0 + (1.0 - f0) * pow(1.0 - cos_theta, 5.0);
}

void vertex() {
	hex_position = UV;
	shore_distance = UV2.x;
	// Not the bottom of the side at the map's edge (UV2.y = 1).
	VERTEX.y += wave(UV) * (1.0 - UV2.y);
}

void fragment() {
	if (faceted) {
		// One flat normal per triangle. Screen derivatives' handedness differs
		// between renderers, so it is turned to face the camera.
		vec3 flat_normal = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		NORMAL = dot(flat_normal, VIEW) < 0.0 ? -flat_normal : flat_normal;
	}
	vec2 ripple_drift = normalize(direction) * TIME * ripple_speed;
	vec3 ripple_a = texture(ripple_normal_a, (hex_position + ripple_drift) / ripple_size).rgb;
	vec3 ripple_b = texture(ripple_normal_b, (hex_position - ripple_drift * 0.8) / (ripple_size * 0.7)).rgb;
	// 1 on the surface, 0 on the side at the map's edge: no ripples or foam
	// there.
	float surface = step(0.5, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
	NORMAL_MAP = mix(ripple_a, ripple_b, 0.5);
	NORMAL_MAP_DEPTH = ripple_strength * surface;

	// World position of whatever is behind the water, from the depth buffer.
	float depth_sample = texture(depth_texture, SCREEN_UV).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth_sample) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth_sample);
#endif
	vec4 behind = INV_VIEW_MATRIX * INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float water_depth = max(NODE_POSITION_WORLD.y - behind.y / behind.w, 0.0);

	float deep = pow(clamp(water_depth / deep_depth, 0.0, 1.0), 0.85);
	vec3 color = mix(shallow_color, deep_color, deep);
	color = mix(color, fresnel_color, fresnel_schlick(VIEW, NORMAL));

	// Shore foam: a band from the mesh plus wherever the water is very shallow,
	// with a hard toon edge that the noise pulls in and out.
	vec2 foam_drift = -normalize(direction) * TIME * foam_speed;
	float noise = texture(foam_noise, (hex_position + foam_drift) / foam_size).r;
	float reach = 1.0 - foam_breakup * (1.0 - noise);
	float foam = max(step(shore_distance, shore_foam_width * reach),
			step(water_depth, depth_foam * reach)) * surface;
	color = mix(color, foam_color, foam);

	ALBEDO = color;
	ALPHA = mix(mix(shallow_alpha, deep_alpha, deep), 1.0, foam);
	ROUGHNESS = mix(roughness, 0.9, foam);
}
