shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "air.gdshaderinc"

void fragment() {
	float t = TIME;
	float gust = sin(t * 1.8);
	vec2 p = UV - vec2(UV.x < 0.68 ? 0.562 : 0.812, 0.389);
	float heat = soft_spot(p, vec2(0.029, 0.087)) * (0.18 + 0.066 * sin(8.2 * t + UV.x * 10.0));
	// 两道炉口释放的热流随高度向左散开，城门前另有贴地烟尘。
	float rise = -p.y;
	float plume = soft_spot(vec2(p.x + rise * 0.39, rise - 0.055), vec2(0.048, 0.115));
	vec2 wind = vec2(0.31 * t + 0.062 * gust, 0.117 * t);
	vec2 uv = UV + wind / ASPECT;
	uv.y -= UV.x * 0.67;
	float embers = drift(uv, t, vec2(0.0), 18.0, vec2(0.009, 0.0026)) * plume * 2.1;
	float cinders = drift(uv, t, vec2(-0.19, -0.03), 8.0, vec2(0.012, 0.003));
	cinders *= soft_spot(UV - vec2(0.59, 0.41), vec2(0.52, 0.24)) * (1.0 + 0.65 * gust);
	float dust = mist(UV, -t * 2.1, 0.541, 0.095) * 0.33;
	vec3 glow = vec3(1.0, 0.36, 0.055) * (embers + heat + cinders);
	COLOR = vec4(glow + vec3(0.66, 0.59, 0.55) * dust, dust);
}
