shader_type spatial;

// The hex terrain (see HexTerrain and HexTerraces). Vertex colours carry each
// level's colour (linear). UV.x is what the vertex belongs to: 0 ground,
// 1 step wall, 2 cliff. UV.y marks, on ground, the top edge of a cliff (1)
// for the rim, and on cliffs how far up the face a point is (0 foot, 1 top).
// Textures are projected in world space and multiplied by the colour, so the
// colours act as a tint; without textures the plain colours show.
//
// Readability: cliffs get rock strata and a darker foot, and the ground along
// a cliff's top gets a light rim, so drops read at a glance from any angle.

uniform sampler2D ground_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D beach_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// Repeats per world unit.
uniform float texture_scale = 0.25;
// 0: plain colours, 1: full texture.
uniform float texture_strength : hint_range(0.0, 1.0) = 1.0;

group_uniforms cliff_rim;
uniform vec3 rim_color : source_color = vec3(0.95, 0.92, 0.8);
// How much of the outer ring of a cliff-top hex the rim covers (0 to 1).
uniform float rim_width : hint_range(0.0, 1.0) = 0.25;
// How strongly the rim replaces the ground colour.
uniform float rim_strength : hint_range(0.0, 1.0) = 0.6;

group_uniforms cliff_rock;
// Rock bands per world unit of height. 0 turns them off.
uniform float strata_frequency = 1.5;
// How much darker the dark bands are.
uniform float strata_strength : hint_range(0.0, 1.0) = 0.25;
// How much the bands wander up and down along the cliff.
uniform float strata_wander : hint_range(0.0, 2.0) = 0.6;
// How much darker the foot of a cliff is than its top.
uniform float foot_shade : hint_range(0.0, 1.0) = 0.45;
// A lighter lip along the very top of each cliff face.
uniform float lip_strength : hint_range(0.0, 1.0) = 0.3;

varying vec3 world_position;
varying vec3 world_normal;
varying float kind;
varying float mark;

// Smooth value noise, for the strata's wander.
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	kind = UV.x;
	mark = UV.y;
}

void fragment() {
	vec3 detail;
	vec3 color = COLOR.rgb;
	if (kind < 0.5) {
		detail = texture(ground_texture, world_position.xz * texture_scale).rgb;
		// Hard-edged rim: only the part of the outer ring nearest the drop.
		float rim = step(1.0 - rim_width, mark) * step(0.001, rim_width);
		color = mix(color, rim_color, rim * rim_strength);
	} else if (kind < 1.5) {
		// Walls: project along whichever horizontal axis they face most.
		vec2 uv = abs(world_normal.x) > abs(world_normal.z) ? world_position.zy : world_position.xy;
		uv *= texture_scale;
		detail = texture(wall_texture, uv).rgb;
	} else if (kind < 2.5) {
		// Cliffs: rock bands and a darker foot.
		vec2 uv = abs(world_normal.x) > abs(world_normal.z) ? world_position.zy : world_position.xy;
		uv *= texture_scale;
		detail = texture(cliff_texture, uv).rgb;
		float wander = (value_noise(world_position.xz * 0.35) - 0.5) * strata_wander;
		float band = step(0.5, fract(world_position.y * strata_frequency + wander));
		color *= 1.0 - band * strata_strength * step(0.001, strata_frequency);
		color *= mix(1.0 - foot_shade, 1.0, mark);
		color = mix(color, rim_color, smoothstep(0.92, 1.0, mark) * lip_strength);
	} else {
		// Beach: world-space projection, tinted by the coastal vertex colours.
		detail = texture(beach_texture, world_position.xz * texture_scale).rgb;
	}
	ALBEDO = color * mix(vec3(1.0), detail, texture_strength);
	ROUGHNESS = 0.9;
}
