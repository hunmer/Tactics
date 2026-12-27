shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "air.gdshaderinc"

void fragment() {
	float fog = mist(UV, TIME, 0.415, 0.21) * 0.41 + mist(UV, TIME * 1.6, 0.543, 0.072) * 0.31;
	float x = UV.x + 0.28 * UV.y - 0.024 * sin(TIME * 1.15);
	float glow = soft_spot(vec2(x - 0.91, UV.y - 0.31), vec2(0.085, 0.42));
	float sun = glow * (0.08 + 0.05 * sin(TIME * 1.7 + UV.y * 4.0));
	vec2 breeze = UV + vec2(0.013 * sin(TIME + UV.y * 7.0), 0.0);
	float pollen = drift(breeze, TIME, vec2(-0.091, 0.046), 6.0, vec2(0.0045, 0.003));
	pollen *= smoothstep(0.12, 0.4, UV.y) * (1.0 - smoothstep(0.59, 0.81, UV.y));
	COLOR = vec4(vec3(0.83, 0.91, 1.0) * fog + vec3(1.0, 0.82, 0.42) * (sun + pollen), fog);
}
