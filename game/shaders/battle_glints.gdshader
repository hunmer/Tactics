shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never;
#include "battle_sky.gdshaderinc"
#include "terrain_corner.gdshaderinc"
uniform sampler2D wave_map : filter_linear, repeat_enable;
uniform sampler2D water_tiles : source_color, filter_nearest, repeat_disable;
uniform ivec2 course_origin = ivec2(0);
uniform sampler2D river_course : filter_linear, repeat_disable;
uniform sampler2D water_settings : filter_linear, repeat_disable;
uniform bool mix_tiles;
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
varying flat ivec2 course_cell;
varying flat int atlas_columns;

void vertex() {
	VERTEX = VERTEX.xzy;
	stream = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	int stride = 2 + 2 * SLOTS;
	int columns = max(1, textureSize(bank_sources, 0).x / stride);
	bank_cell = ivec2(INSTANCE_ID % columns * stride, INSTANCE_ID / columns);
	pitch = vec2(INV_VIEW_MATRIX[2].y, INV_VIEW_MATRIX[1].y);
	// 无岸的边给出足够大的距离，相邻水格不会各自描边。
	tile_uv = VERTEX.xz / 0.70710678 + 0.5;
	vec2 offset = corner_offset(stream.xz);
	VERTEX.xz += offset;
	stream.xz += offset;
	shore = mix(vec4(1.0), vec4(tile_uv, 1.0 - tile_uv), COLOR);
	style = INSTANCE_CUSTOM;
	course_cell = ivec2(round(MODEL_MATRIX[3].xz / 0.70710678)) - course_origin;
	atlas_columns = max(1, textureSize(water_tiles, 0).x / max(1, face_size));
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

// 两次错开半周期的采样轮流回到原点，流向变化处不会随运行时间拉长纹理。
float carried(vec2 p, vec2 shift, vec2 phase) {
	return mix(ripple(p - shift * phase.x), ripple(p - shift * phase.y), abs(phase.x) * 2.0);
}

vec3 surface_color(int frame, ivec2 pixel, float tone, float shallow) {
	if (frame == 0) {
		return mix(vec3(0.035, 0.27, 0.39), vec3(0.12, 0.53, 0.62), tone)
			+ vec3(0.08, 0.19, 0.17) * shallow;
	}
	ivec2 origin = ivec2((frame - 1) % atlas_columns, (frame - 1) / atlas_columns) * face_size;
	vec3 base = texelFetch(water_tiles, origin + pixel, 0).rgb;
	return base * (1.0 + (tone - 0.5) * 0.52 + 0.22 * shallow);
}

int nearby_frame(ivec2 offset) {
	ivec2 limit = textureSize(river_course, 0) - 1;
	return int(texelFetch(river_course, clamp(course_cell + offset, ivec2(0), limit), 0).a) - 1;
}

// 以格心为采样点，四格共用同一组权重。陆地不参与混色，两条隔岸的河也不从对角串色。
vec3 water_color(ivec2 pixel, float tone, float shallow, out float transition) {
	transition = 0.0;
	int own = int(style.x);
	vec3 base = surface_color(own, pixel, tone, shallow);
	if (!mix_tiles) { return base; }
	vec2 d = tile_uv - 0.5;
	ivec2 side = ivec2(sign(d));
	ivec3 frames = ivec3(nearby_frame(ivec2(side.x, 0)), nearby_frame(ivec2(0, side.y)), nearby_frame(side));
	if (frames.x < 0 && frames.y < 0) { return base; }
	vec2 w = smoothstep(vec2(0.04), vec2(0.96), abs(d));
	vec3 weight = vec3(w.x * (1.0 - w.y), (1.0 - w.x) * w.y, w.x * w.y);
	float total = (1.0 - w.x) * (1.0 - w.y);
	vec3 sum = base * total;
	for (int i = 0; i < 3; i++) {
		if (frames[i] < 0) { continue; }
		if (frames[i] == own) {
			sum += base * weight[i];
		} else {
			sum += surface_color(frames[i], pixel, tone, shallow) * weight[i];
			transition += weight[i];
		}
		total += weight[i];
	}
	transition = smoothstep(0.0, 0.46, transition / total);
	return sum / total;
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
	vec2 course_uv = (vec2(course_cell) + tile_uv) / vec2(textureSize(river_course, 0));
	vec3 course = textureLod(river_course, course_uv, 0.0).rgb;
	vec3 settings = style.yzw;
	if (mix_tiles) {
		vec4 local = textureLod(water_settings, course_uv, 0.0);
		settings = local.rgb / max(local.a, 0.001);
	}
	float amplitude = settings.y;
	// 流速只缩放周期内的位移。若直接缩放绝对时间，急缓交界的波纹会越来越密。
	vec2 phase = fract(vec2(0.0, 0.5) + flow.z * 0.43) - 0.5;
	vec2 current = (course.xy * 1.35 + wind * 0.12) * settings.x;
	vec2 river = grid * 0.70710678;
	vec2 drift = vec2(current.x - current.y, current.x + current.y) * 0.70710678;
	float swell = carried(river * vec2(1.8, 4.6), drift * vec2(1.8, 4.6), phase);
	float chop = carried(p.yx * vec2(6.0, 9.0), current.yx * vec2(6.0, 9.0), phase);
	float wave = sin(river.y * 29.0 + swell * 8.4 + chop * 2.4);
	float crest = smoothstep(0.74, 0.98, wave) * smoothstep(0.40, 0.80, chop) * amplitude;
	float trough = floor(smoothstep(0.18, 0.86, swell + wave * 0.16) * 5.0) * 0.2;
	vec2 distortion = vec2(0.074 * wave + 0.10 * (chop - 0.5), 0.095 * (swell - 0.5) + 0.025 * wave) * amplitude;

	float bank = min(min(shore.x, shore.y), min(shore.z, shore.w));
	if (round_corners) {
		// 同一弯道的三个水格共用圆心，避免泡沫和浅水色在格边突然截断。
		ivec2 corner = course_cell + course_origin + ivec2(step(vec2(0.5), tile_uv));
		vec2 axis = texelFetch(corner_map, corner, 0).rg;
		if (axis.x != 0.0) {
			vec2 local = stream.xz / CORNER_STEP - vec2(corner) + 0.5;
			bank = abs(length(max(vec2(CORNER_RADIUS) - local * axis, vec2(0.0))) - CORNER_RADIUS);
		}
	}
	float foam = 1.0 - smoothstep(0.012, 0.055, abs(bank - 0.036 - swell * 0.069));
	foam *= smoothstep(0.18, 0.68, chop + 0.16 * wave) * amplitude;
	float shallow = 1.0 - smoothstep(0.0, 0.30, bank);
	vec2 offset = vec2(swell - 0.5, 0.5 - chop) * vec2(0.36, 0.18);
	vec2 uv = fract(tile_uv + distortion + offset * amplitude);
	ivec2 pixel = ivec2(uv * float(face_size - 1) + 0.5);
	float transition;
	vec3 water = water_color(pixel, 0.5 + (trough - 0.5) * amplitude, shallow, transition);
	// 河心渐深，近岸保留底图亮度。叠加倒影和高光前完成深浅着色。
	float depth = smoothstep(0.02, 0.92, course.b);
	water *= mix(vec3(1.08, 1.11, 1.07), vec3(0.64, 0.65, 0.67), depth);

	// 细长波峰接住暖色逆光，镜头转动时波纹留在原地，亮带随视线移动。
	vec2 spec = vec2(dot(p, right), dot(p, vec2(-right.y, right.x)));
	float flakes = ripple(spec * vec2(4.8, 15.0) + vec2(0.62 * flow.z, 1.9 * swell - 1.1 * flow.z) + flow.xy * 0.3);
	float lane = 1.0 - smoothstep(0.12, 2.65, abs(lateral + (swell - 0.5) * 0.85 * amplitude));
	float sparkle = smoothstep(0.705, 0.845, flakes + 0.08 * wave + 0.21 * (chop - 0.5)) * amplitude;
	sparkle *= smoothstep(0.0, 0.5, settings.x);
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
	float opacity = mix(settings.z, max(settings.z, 0.91), mirror);
	// 过渡带遮住底层静态地块的硬边，格心仍使用素材原有透明度。
	opacity = mix(opacity, 1.0, transition);
	ALBEDO = (opacity * water + glint) * light + firelight(p, distortion, sparkle + 0.65 * crest);
	ALPHA = 1.0 - (1.0 - opacity) * light.g;
}
