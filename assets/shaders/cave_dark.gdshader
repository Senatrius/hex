shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, shadows_disabled, cull_disabled;
#include "board/board.gdshaderinc"
#include "board/cover.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 dark : source_color = vec3(0.012, 0.018, 0.035);
uniform float strength : hint_range(0.0, 1.0) = 0.6;
uniform float level_height = 1.0;
uniform float black_from = 6.0;
uniform float black_to = 9.0;
uniform float map_blend : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 view = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, depth) * 2.0 - 1.0, 1.0);
#else
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
#endif
	vec3 at = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	vec2 p = (at.xz + board_origin) / hex_size;
	float rock = 0.0;
	for (int k = 0; k < 6; k++) { rock = max(rock, cell(hex_at(p + hex_centre(hex_dir(k)) * 0.05)).r); }
	p += (vec2(fbm(p * 1.3 + TIME * 0.02), fbm(p * 1.3 + 17.0 - TIME * 0.02)) - 0.5) * 0.5;
	ivec2 h = hex_at(p);
	vec2 local = p - hex_centre(h);
	float unlit = 0.0;
	float outside = 0.0;
	float sum = 0.0;
	for (int k = -1; k < 6; k++) {
		ivec2 d = k < 0 ? ivec2(0) : hex_dir(k);
		float w = smoothstep(1.75, 0.0, distance(local, hex_centre(d)));
		ivec2 t = h + d + cells_offset;
		ivec2 size = textureSize(cells, 0);
		bool out_there = t.x < 0 || t.y < 0 || t.x >= size.x || t.y >= size.y || cell(h + d).r < 0.5;
		float hidden = out_there ? 1.0 : cover_on(h + d);
		float solid = out_there ? 1.0 : step(black_to, cell(h + d).r);
		outside += w * solid * hidden;
		unlit += w * hidden;
		sum += w;
	}
	unlit = smoothstep(0.12, 0.85, unlit / sum);
	outside = smoothstep(0.1, 0.8, outside / sum);
	float high = smoothstep(black_from, black_to, at.y / level_height) * step(black_to, rock);
	ALBEDO = dark;
	ALPHA = max(max(unlit * strength, outside), high) * (1.0 - map_blend);
}
