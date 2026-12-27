shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "air.gdshaderinc"

float arc(float x, float y, float seed) {
	float bend = air_noise(vec2(y * 24.0, seed)) * 0.059 + air_noise(vec2(y * 95.0, seed)) * 0.014;
	float d = abs(x - bend + 0.036);
	return exp(-d * 85.0) * 0.52 + 1.6 * (1.0 - smoothstep(0.0004, 0.0023, d));
}

void fragment() {
	float t = TIME;
	float cycle = floor(t / 2.85);
	float age = mod(t, 2.85);
	float seed = seed_at(vec2(cycle, 5.3));
	float bolt_x = 0.49 + 0.14 * seed;
	float x = UV.x - bolt_x + (UV.y - 0.28) * 0.17;
	float y = UV.y;
	float flash = smoothstep(0.0, 0.035, age) * exp(-age * 6.5);
	float light = soft_spot(vec2(x, y - 0.28), vec2(0.21, 0.28));
	float bolt = arc(x, y, cycle) + 0.53 * arc(x - (y - 0.24) * 0.58, y, cycle) * smoothstep(0.24, 0.28, y);
	bolt *= smoothstep(0.04, 0.16, y) * (1.0 - smoothstep(0.4, 0.56, y));
	vec3 lightning = vec3(0.5, 0.84, 1.0) * (bolt * flash * 2.1 + light * flash * 0.53);
	float smoke = mist(UV, t * 1.8, 0.41, 0.17) * (1.0 - smoothstep(0.21, 0.55, UV.x)) * 0.42;
	float ash = drift(UV, t, vec2(0.22, -0.095), 10.0, vec2(0.006, 0.0025));
	ash *= soft_spot(UV - vec2(0.18, 0.42), vec2(0.28, 0.22));
	COLOR = vec4(lightning + vec3(0.61, 0.2, 0.09) * smoke + vec3(1.0, 0.42, 0.12) * ash, smoke);
}
