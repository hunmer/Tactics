shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "air.gdshaderinc"

void fragment() {
	float t = TIME;
	float gust = sin(t * 1.37);
	vec2 uv = UV + vec2(0.027 * gust + 0.012 * sin(t * 1.9 + UV.y * 6.0), 0.0);
	float far_flakes = drift(uv, t, vec2(-0.077, 0.087), 19.0, vec2(0.0031));
	float flakes = drift(uv, t, vec2(-0.162, 0.149), 11.0, vec2(0.0057, 0.0048));
	float near_flakes = drift(uv, t, vec2(-0.31, 0.236), 5.0, vec2(0.011));
	float snow = far_flakes * 0.74 + flakes + near_flakes * 0.84;
	float powder = mist(UV, -t * 2.58, 0.582, 0.086) * (0.37 + 0.12 * gust);
	float alpha = min(1.0, snow + powder);
	COLOR = vec4(vec3(0.93, 0.97, 1.0) * alpha, alpha);
}
