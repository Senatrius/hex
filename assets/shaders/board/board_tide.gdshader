// The sea while it covers low ground (see MapGenerator.set_tide()).
shader_type spatial;
render_mode specular_schlick_ggx, depth_draw_always;
#define SEE_THROUGH
#include "board_water.gdshaderinc"
