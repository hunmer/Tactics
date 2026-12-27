shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "air.gdshaderinc"

void fragment() {
	float t = TIME;
	// 穹顶裂口是光束的共同起点，向两侧廊柱和地面铺开。
	float fan = (UV.x - 0.5) / (0.13 + UV.y);
	float sweep = fan + 0.082 * sin(t * 0.84);
	float rays = air_noise(vec2(sweep * 13.0, t * 0.4)) * 0.62 + air_noise(vec2(sweep * 39.0, t * 0.24)) * 0.38;
	float beam = smoothstep(0.28, 0.83, rays) * (1.0 - smoothstep(0.24, 0.69, abs(fan)));
	beam *= 1.0 - smoothstep(0.52, 0.8, UV.y);
	vec2 uv = UV + vec2(0.012 * sin(6.0 * UV.y + t), 0.0);
	float specks = drift(uv, t, vec2(0.018, -0.048), 12.0, vec2(0.0038));
	float near_dust = drift(uv, t, vec2(-0.038, 0.066), 5.0, vec2(0.007));
	float dust = (specks + near_dust) * (0.6 + beam) * (1.0 - smoothstep(0.56, 0.86, UV.y));
	float pool = soft_spot(vec2(UV.x - 0.5 + 0.11 * sin(t), UV.y - 0.63), vec2(0.19, 0.053));
	vec3 light = vec3(1.0, 0.88, 0.61) * (0.33 * beam + dust + 0.17 * pool);
	COLOR = vec4(light, 0.14 * beam);
}
