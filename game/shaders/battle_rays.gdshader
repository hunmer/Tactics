shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
#include "battle_sky.gdshaderinc"
uniform vec2 wind;
uniform float night;
uniform float clear_amount = 1.0;
varying vec2 aperture;
varying flat vec3 radiance;
varying flat vec2 drift;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = fract(dot(origin.xz, vec2(0.73, 0.37)));
	drift = vec2(phase, 0.028 * sin(TIME * 0.75 + phase * 32.0) * min(1.0, length(wind)));
	vec2 right = INV_VIEW_MATRIX[0].xz;
	vec2 down = vec2(-right.y, right.x);
	float radius = INSTANCE_CUSTOM.x;
	float across = UV.x * 2.0 - 1.0;
	if (UV2.x > 0.5) {
		// 落点贴合地面，避开格外的断崖。光斑沿来光方向拉长。
		VERTEX.xz = (right * across + down * (UV.y - 0.5) * 1.06) * radius;
		VERTEX.y = 0.008;
	} else {
		// 斜光始终从画面右上方掠入，不向背景日轮汇聚。底端与光斑共用世界锚点。
		float height = (1.0 - UV.y) * (3.9 + phase * 0.65);
		float width = mix(0.70, 1.0, radius) + phase * 0.14;
		VERTEX.xz = right * (across * width + 0.79 * height);
		VERTEX.y = height;
	}
	aperture = origin.xz + sky_motion.zw * max(5.2 - origin.y, 0.0) + right * across * 0.70;
	radiance = shaft_tint() * shaft_strength(night);
}

void fragment() {
	float x = UV.x - 0.5 + (drift.x - 0.5) * 0.12 - drift.y;
	float opening = 1.0 - cloud_shade(aperture);
	float ambient = 1.0 - smoothstep(0.0, 0.50, abs(UV.x - 0.5));
	float main_ray = 1.0 - smoothstep(0.036, 0.14 + 0.07 * drift.x, abs(x));
	float rim = 1.0 - smoothstep(0.008, 0.044, abs(x - 0.14 - 0.10 * drift.x + drift.y * 1.5));
	float side = 1.0 - smoothstep(0.011, 0.071, abs(x + 0.23 + drift.y * 0.5));
	float bands = 0.115 * ambient + 0.174 * main_ray + 0.15 * rim + 0.094 * side;
	if (UV2.x > 0.5) {
		vec2 p = UV * 2.0 - 1.0;
		float edge = 1.0 - smoothstep(0.08, 1.0, dot(p, p));
		bands = (0.11 + 0.61 * bands) * edge * opening;
	} else {
		bands *= smoothstep(0.0, 0.48, UV.y) * (1.0 - 0.86 * smoothstep(0.61, 1.0, UV.y));
		bands *= mix(0.30, 1.0, opening);
	}
	ALBEDO = radiance;
	ALPHA = bands * clear_amount;
}
