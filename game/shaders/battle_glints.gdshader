shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never;
#include "battle_sky.gdshaderinc"
uniform sampler2D wave_map : filter_linear, repeat_enable;
uniform sampler2D water_tiles : source_color, filter_nearest, repeat_disable;
uniform int face_size;
uniform sampler2D bank_atlas : source_color, filter_linear, repeat_disable;
uniform sampler2D bank_sources : filter_nearest, repeat_disable;
const int SLOTS = 4; // 与 river_reflections.gd 一致
uniform vec3 flow; // 风场累计位移 XZ、战场时间
uniform vec2 wind;
uniform float night;
uniform float flash;
varying vec3 stream;
varying vec4 shore;
varying float lateral;
varying flat vec2 right;
varying flat vec3 sunlight;
varying flat ivec2 bank_cell;
varying flat vec2 pitch;
varying vec2 tile_uv;
varying flat vec4 style;
varying flat ivec2 tile_origin;

void vertex() {
	VERTEX = VERTEX.xzy;
	stream = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	int stride = 2 + 2 * SLOTS;
	int columns = max(1, textureSize(bank_sources, 0).x / stride);
	bank_cell = ivec2(INSTANCE_ID % columns * stride, INSTANCE_ID / columns);
	pitch = vec2(INV_VIEW_MATRIX[2].y, INV_VIEW_MATRIX[1].y);
	// 无岸的边给出足够大的距离，相邻水格不会各自描边。
	tile_uv = VERTEX.xz / 0.70710678 + 0.5;
	shore = mix(vec4(1.0), vec4(tile_uv, 1.0 - tile_uv), COLOR);
	style = INSTANCE_CUSTOM;
	tile_origin = ivec2(0);
	if (style.x > 0.5) {
		int index = int(style.x) - 1;
		int width = textureSize(water_tiles, 0).x / face_size;
		tile_origin = ivec2(index % width, index / width) * face_size;
	}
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

// 沿水面法线镜像直立贴图。只在水格内取样，不要求树冠或屋顶出现在屏幕上。
vec4 bank_reflection(vec2 p, vec2 distortion) {
	vec2 down = vec2(-right.y, right.x);
	vec4 result = vec4(0.0);
	float nearest = 100.0;
	float columns = float(textureSize(bank_atlas, 0).x) / 64.0;
	for (int i = 0; i < SLOTS; i++) {
		ivec2 key = bank_cell + ivec2(2 + i * 2, 0);
		vec4 item = texelFetch(bank_sources, key, 0);
		if (item.w < 0.5) { break; }
		vec2 delta = p - item.xy;
		float distance_out = dot(delta, down);
		if (distance_out < 0.0 || distance_out >= nearest) { continue; }
		vec2 size = texelFetch(bank_sources, key + ivec2(1, 0), 0).xy;
		vec2 local = vec2(dot(delta, right), (item.z - stream.y) * pitch.y - distance_out * pitch.x);
		float break_up = 0.23 + 0.80 * smoothstep(0.4, 4.6, distance_out);
		vec2 uv = 0.5 + (local + distortion * break_up) / size;
		if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) { continue; }
		vec2 frame = vec2(mod(item.w - 1.0, columns), floor((item.w - 1.0) / columns));
		vec4 color = textureLod(bank_atlas, (frame + clamp(uv, 0.008, 0.992)) / columns, 0.0);
		if (color.a < 0.18) { continue; }
		nearest = distance_out;
		result = vec4(color.rgb, color.a * (1.0 - smoothstep(2.6, 6.2, nearest)));
	}
	return result;
}

vec3 firelight(vec2 p, vec2 distortion, float crest) {
	if (night <= 0.001) { return vec3(0.0); }
	vec4 flame = texelFetch(bank_sources, bank_cell, 0);
	if (flame.w <= 0.0) { return vec3(0.0); }
	vec4 lamp = texelFetch(bank_sources, bank_cell + ivec2(1, 0), 0);
	vec2 delta = p - flame.xy;
	float reach = 1.0 - smoothstep(0.0, flame.w, length(delta));
	float depth = dot(delta, vec2(-right.y, right.x));
	float across = dot(delta, right) + distortion.x * 1.7;
	float along = depth * pitch.x - (flame.z - stream.y) * pitch.y + distortion.y;
	float halo = 1.0 / (1.0 + 9.0 * across * across + 3.5 * along * along);
	float streak = 1.0 - smoothstep(0.025, 0.28, abs(across));
	streak *= (1.0 - smoothstep(0.05, 0.84, abs(along))) * (0.26 + 1.6 * crest);
	float t = floor(TIME * 10.0) * 0.1 + dot(flame.xy, vec2(3.7, 9.2));
	return lamp.rgb * min(lamp.a, 3.0) * night * reach * (0.9 + 0.1 * sin(t * 9.0))
		* (0.07 + 0.42 * halo + streak);
}

void fragment() {
	// 以世界像素采样两层错速波列。长波搬运颜色，细波打碎天空反光。
	vec2 grid = floor(vec2(stream.x - stream.z, stream.x + stream.z) * 32.0) / 32.0;
	vec2 p = vec2(grid.x + grid.y, grid.y - grid.x) * 0.5;
	vec3 travel = flow * style.y;
	float amplitude = style.z;
	vec2 river = (grid - vec2(travel.x - travel.y, travel.x + travel.y) * 0.38) * 0.70710678;
	float swell = ripple(river * vec2(1.8, 4.6) - vec2(0.22, 0.36) * travel.z);
	float chop = ripple((p - travel.xy * 0.18).yx * vec2(6.0, 9.0) + vec2(0.83, -0.65) * travel.z);
	float wave = sin(river.y * 29.0 - travel.z * 2.3 + swell * 6.8 + chop * 2.2);
	float crest = smoothstep(0.74, 0.98, wave) * smoothstep(0.40, 0.80, chop) * amplitude;
	float trough = floor(smoothstep(0.18, 0.86, swell + wave * 0.16) * 5.0) * 0.2;
	vec2 distortion = vec2(0.074 * wave + 0.10 * (chop - 0.5), 0.095 * (swell - 0.5) + 0.025 * wave) * amplitude;

	float bank = min(min(shore.x, shore.y), min(shore.z, shore.w));
	float foam = 1.0 - smoothstep(0.012, 0.055, abs(bank - 0.036 - swell * 0.069));
	foam *= smoothstep(0.18, 0.68, chop + 0.16 * wave) * amplitude;
	float shallow = 1.0 - smoothstep(0.0, 0.30, bank);
	vec3 water;
	if (style.x > 0.5) {
		// 同一波场扰动顶面与倒影。仅在本帧内平铺，避免采到侧壁或相邻素材。
		// 缓慢变化的长波错开相邻格的手绘纹理，保留小波峰的高频起伏。
		vec2 drift = vec2(swell - 0.5, 0.5 - chop) * vec2(0.36, 0.18);
		vec2 uv = fract(tile_uv + distortion + drift * amplitude);
		ivec2 pixel = ivec2(uv * float(face_size - 1) + 0.5);
		vec3 base = texelFetch(water_tiles, tile_origin + pixel, 0).rgb;
		water = base * (1.0 + (trough - 0.5) * 0.52 * amplitude + 0.22 * shallow);
	} else {
		water = mix(vec3(0.035, 0.27, 0.39), vec3(0.12, 0.53, 0.62), trough);
		water += vec3(0.08, 0.19, 0.17) * shallow;
	}

	// 细长波峰接住暖色逆光，镜头转动时波纹留在原地，亮带随视线移动。
	vec2 spec = vec2(dot(p, right), dot(p, vec2(-right.y, right.x)));
	float flakes = ripple(spec * vec2(4.8, 15.0) + vec2(0.62 * travel.z, 1.9 * swell - 1.1 * travel.z));
	float lane = 1.0 - smoothstep(0.12, 2.65, abs(lateral + (swell - 0.5) * 0.85 * amplitude));
	float sparkle = smoothstep(0.705, 0.845, flakes + 0.08 * wave + 0.21 * (chop - 0.5)) * amplitude;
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
	vec4 image = bank_reflection(p, distortion);
	float mirror = image.a * (0.77 - 0.18 * (chop - 0.5) * amplitude);
	vec3 tint = mix(vec3(0.78, 0.88, 0.98), vec3(0.10, 0.18, 0.32), night);
	water = mix(water, image.rgb * tint, mirror);
	glint *= 1.0 - 0.55 * mirror;
	float opacity = mix(style.a, max(style.a, 0.91), mirror);
	ALBEDO = (opacity * water + glint) * light + firelight(p, distortion, sparkle + 0.65 * crest);
	ALPHA = 1.0 - (1.0 - opacity) * light.g;
}
