shader_type spatial;

// The hex terrain (see HexTerrain). Vertex colours carry each level's colour
// (linear) and UV.x what the vertex belongs to: 0 ground, 1 step wall,
// 2 cliff. Textures are projected in world space and multiplied by the colour,
// so the colours act as a tint; without textures the plain colours show.

uniform sampler2D ground_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// Repeats per world unit.
uniform float texture_scale = 0.25;
// 0: plain colours, 1: full texture.
uniform float texture_strength : hint_range(0.0, 1.0) = 1.0;

varying vec3 world_position;
varying vec3 world_normal;
varying float kind;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	kind = UV.x;
}

void fragment() {
	vec3 detail;
	if (kind < 0.5) {
		detail = texture(ground_texture, world_position.xz * texture_scale).rgb;
	} else {
		// Walls: project along whichever horizontal axis they face most.
		vec2 uv = abs(world_normal.x) > abs(world_normal.z) ? world_position.zy : world_position.xy;
		uv *= texture_scale;
		detail = kind < 1.5 ? texture(wall_texture, uv).rgb : texture(cliff_texture, uv).rgb;
	}
	ALBEDO = COLOR.rgb * mix(vec3(1.0), detail, texture_strength);
	ROUGHNESS = 0.9;
}
