shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "air.gdshaderinc"

void fragment() {
	// 两处冷焰从各自的火盆向上生长，照亮近处地表。
	bool left = UV.x < 0.5;
	float t = TIME + (left ? 0.0 : 7.1);
	vec2 p = (UV - vec2(left ? 0.361 : 0.654, 0.52)) * ASPECT;
	float pulse = 0.73 + 0.15 * sin(t * 9.2) + 0.12 * sin(t * 14.7);
	float height = max(-p.y, 0.0);
	float curl = air_noise(vec2(p.x * 36.0, p.y * 19.0 + t * 2.9));
	float flame = (1.0 - smoothstep(0.04, 0.096, height + abs(p.x + height * (curl - 0.5) * 0.72) * 2.2 - curl * 0.066))
		* (1.0 - smoothstep(-0.018, 0.004, p.y));
	float smoke = mist(vec2(UV.y, p.x + height * 0.18), -t, 0.0, 0.06 + height * 0.18);
	smoke *= smoothstep(0.05, 0.15, height) * (1.0 - smoothstep(0.17, 0.46, height)) * 0.34;
	float sparks = drift(UV, t, vec2(-0.024, -0.155), 23.0, vec2(0.0028, 0.004));
	sparks *= soft_spot(p + vec2(0.01, 0.13), vec2(0.071, 0.155)) * 1.8;
	float halo = soft_spot(p, vec2(0.135, 0.118)) + soft_spot(p - vec2(0.0, 0.036), vec2(0.184, 0.032));
	vec3 light = vec3(0.45, 0.88, 0.9) * (0.29 * pulse * halo + flame * 0.62 + sparks);
	COLOR = vec4(light + vec3(0.77, 0.88, 0.92) * smoke, smoke);
}
