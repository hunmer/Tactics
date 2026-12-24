shader_type spatial;
render_mode unshaded, cull_disabled;
#include "terrain_corner.gdshaderinc"
uniform sampler2D tiles : source_color, filter_nearest;

void vertex() {
	VERTEX.xz += corner_offset((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz);
}

void fragment() {
	vec4 pixel = texture(tiles, UV) * COLOR;
	ALBEDO = pixel.rgb;
	ALPHA = pixel.a;
}
