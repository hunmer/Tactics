shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
#include "battle_sky.gdshaderinc"
uniform vec2 wind;
uniform float night;
uniform float clear_amount = 1.0;
varying flat vec4 glimmer;

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	float a = dot(pos.xz, vec2(7.34, 13.54)) + TIME * 0.67;
	pos.y += 0.63 + 0.39 * sin(a * 0.64);
	pos.xz += vec2(sin(a), cos(a * 0.71)) * 0.28 + wind * sin(0.42 * a) * 0.3;
	float beam = shaft_strength(night) * (1.0 - cloud_shade(pos.xz + sky_motion.zw * max(5.2 - pos.y, 0.0)));
	glimmer = vec4(shaft_tint(), (0.26 + 0.24 * cos(a * 1.62)) * mix(0.26, 1.36, beam));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(pos,1.));
}

void fragment() {
	ALBEDO = glimmer.rgb;
	ALPHA = glimmer.a * clear_amount;
	ALBEDO *= mix(vec3(1.), vec3(0.), night);
}
