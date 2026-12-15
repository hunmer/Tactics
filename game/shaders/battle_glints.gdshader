shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never;
#include "battle_sky.gdshaderinc"
uniform sampler2D wave_map : filter_linear, repeat_enable;
uniform vec3 flow; // 风场累计位移 XZ、战场时间
uniform vec2 wind;
uniform float night;
uniform float flash;
varying vec3 stream;
varying vec4 shore;
varying float lateral;
varying flat vec2 right;
varying flat vec3 sunlight;

void vertex() {
	VERTEX = VERTEX.xzy;
	stream = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// 无岸的边给出足够大的距离，相邻水格不会各自描边。
	vec2 cell = VERTEX.xz / 0.70710678 + 0.5;
	shore = mix(vec4(1.0), vec4(cell, 1.0 - cell), INSTANCE_CUSTOM);
	right = INV_VIEW_MATRIX[0].xz;
	vec2 toward = vec2(-right.y, right.x);
	// 正交镜头下视线平行，用横向距离收束反光带。迎着低太阳看时最亮。
	float back = smoothstep(-0.12, 0.94, -dot(sky_motion.zw, toward));
	float side = dot(sky_motion.zw, right);
	lateral = dot(stream.xz - CAMERA_POSITION_WORLD.xz, right) - side * 2.8;
	vec3 glow = mix(shaft_tint(), vec3(1.0, 0.65, 0.26), back * 0.65);
	sunlight = glow * shaft_strength(night) * (0.27 + 0.88 * back);
}

float ripple(vec2 p) {
	return textureLod(wave_map, (p + 0.5) / vec2(textureSize(wave_map, 0)), 0.0).r;
}

void fragment() {
	// 以世界像素采样两层错速波列。长波搬运颜色，细波打碎天空反光。
	vec2 grid = floor(vec2(stream.x - stream.z, stream.x + stream.z) * 32.0) / 32.0;
	vec2 p = vec2(grid.x + grid.y, grid.y - grid.x) * 0.5;
	vec2 river = (grid - vec2(flow.x - flow.y, flow.x + flow.y) * 0.38) * 0.70710678;
	float swell = ripple(river * vec2(1.8, 4.6) - vec2(0.22, 0.36) * flow.z);
	float chop = ripple((p - flow.xy * 0.18).yx * vec2(6.0, 9.0) + vec2(0.83, -0.65) * flow.z);
	float wave = sin(river.y * 29.0 - flow.z * 2.3 + swell * 6.8 + chop * 2.2);
	float crest = smoothstep(0.74, 0.98, wave) * smoothstep(0.40, 0.80, chop);
	float trough = smoothstep(0.18, 0.86, swell + wave * 0.16);
	vec3 water = mix(vec3(0.035, 0.27, 0.39), vec3(0.12, 0.53, 0.62), floor(trough * 5.0) * 0.2);

	float bank = min(min(shore.x, shore.y), min(shore.z, shore.w));
	float foam = 1.0 - smoothstep(0.012, 0.055, abs(bank - 0.036 - swell * 0.069));
	foam *= smoothstep(0.18, 0.68, chop + 0.16 * wave);
	water += vec3(0.08, 0.19, 0.17) * (1.0 - smoothstep(0.0, 0.30, bank));

	// 细长波峰接住暖色逆光，镜头转动时波纹留在原地，亮带随视线移动。
	vec2 spec = vec2(dot(p, right), dot(p, vec2(-right.y, right.x)));
	float flakes = ripple(spec * vec2(4.8, 15.0) + vec2(0.62 * flow.z, 1.9 * swell - 1.1 * flow.z));
	float lane = 1.0 - smoothstep(0.12, 2.65, abs(lateral + (swell - 0.5) * 0.85));
	float sparkle = smoothstep(0.705, 0.845, flakes + 0.08 * wave + 0.21 * (chop - 0.5));
	vec3 light = sky_shadow(stream);
	float exposed = smoothstep(0.69, 1.0, light.g);
	vec3 sun = sunlight * (0.27 + 0.73 * lane) * exposed;
	float wind_chop = 0.75 + 0.25 * min(length(wind), 1.7);
	vec3 sky = mix(vec3(0.66, 0.93, 1.0), vec3(0.33, 0.57, 0.88), night);
	vec3 glint = sky * (0.145 * crest + 0.40 * foam + 0.16 * sparkle) * wind_chop;
	glint += sun * (0.050 + 0.116 * lane + 1.02 * sparkle + 0.29 * crest + 0.48 * foam);
	glint += vec3(0.56, 0.72, 1.0) * flash * (0.15 + 0.66 * sparkle);

	// 保留湖床、脚步涟漪和投影的层次。
	water *= mix(vec3(1.0), vec3(0.28, 0.39, 0.59), night);
	ALBEDO = (0.56 * water + glint) * light;
	ALPHA = 1.0 - 0.44 * light.g;
}
