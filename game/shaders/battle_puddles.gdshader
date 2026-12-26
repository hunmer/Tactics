shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
#include "terrain_corner.gdshaderinc"

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D basins : repeat_enable, filter_linear;
uniform float wetness;
uniform bool raining;
uniform float intensity = 1.0;
uniform float night;
uniform float flash;
uniform vec2 wind;
varying vec2 ground;

float hash_cell(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float patches(vec2 p) {
	// 复用脚步判定的格点，硬件插值代替每像素四次哈希。
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	vec2 uv = (floor(p) + f + 0.5) / vec2(textureSize(basins, 0));
	return textureLod(basins, uv, 0.0).r;
}

vec3 screen_point(vec4 clip, float far_z) {
	vec3 ndc = clip.xyz / clip.w;
	return vec3(ndc.xy * 0.5 + 0.5, (ndc.z - far_z) / (1.0 - far_z));
}

void vertex() {
	VERTEX = VERTEX.xzy;
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec2 offset = corner_offset(ground);
	VERTEX.xz += offset;
	ground += offset;
}

void fragment() {
	// 世界坐标固定水岸，积水时由低处向外扩张。
	vec2 p = floor(ground * 48.0) / 48.0;
	float detail = patches(p * 5.0);
	float basin = 0.84 * patches(p * 1.35 + 7.2) + 0.16 * detail;
	float shore = mix(0.9, 0.555, wetness);
	if (basin < shore) {
		discard;
	}
	float pool = smoothstep(shore, shore + 0.075, basin);
	float ring = 0.0;
	vec2 ripple = vec2(0.0);
	if (raining) {
		vec2 cell = ground * 2.0;
		float seed = hash_cell(floor(cell));
		// 同一小块的相邻两次落雨错开位置和时间，保留一段平静水面。
		float cycle = TIME * (0.82 + 0.52 * seed) + seed * 19.0;
		float age = min(1.0, fract(cycle) * 1.35);
		vec2 center = 0.35 + fract(vec2(seed, seed * 73.0) + floor(cycle) * vec2(0.43, 0.68)) * 0.3;
		vec2 offset = fract(cell) - center;
		float radius = length(offset);
		float d = radius - age * 0.34;
		float decay = (1.0 - smoothstep(0.1, 1.0, age)) * smoothstep(seed - 0.22, seed, intensity);
		decay *= smoothstep(0.0, 0.20, intensity);
		float crest = 1.0 - smoothstep(0.009, 0.048, abs(d));
		float wake = 1.0 - smoothstep(0.0, 0.06, abs(d + 0.082));
		ring = (crest + 0.36 * wake) * decay * pool;
		// 波峰和波谷反向推移倒影，随镜头旋转保持径向扩散。
		vec2 radial = offset / max(radius, 0.01);
		ripple = (VIEW_MATRIX * vec4(radial.x, 0.0, radial.y, 0.0)).xy * (crest - wake) * decay;
	}

	// 正交镜头中的立绘整张共用中心深度，按脚下平面镜像，避免俯角接近 45° 时倒影压成线。
	vec3 up = VIEW_MATRIX[1].xyz;
	vec3 origin = VERTEX;
	vec3 ray;
	if (PROJECTION_MATRIX[3].w != 0.0) {
		// 火把和人物的中心离地约 0.43 / 0.86。沿屏幕上行两倍脚下距离。
		origin.z += 0.64 * up.z;
		ray = vec3(0.0, 1.8, -0.9 * up.y / max(up.z, 0.1));
	} else {
		ray = reflect(normalize(VERTEX), up) * min(1.8, -0.9 * VERTEX.z);
	}
	// 只投影线段两端。UV 与深度缓冲值在屏幕空间线性变化，循环内无需逆投影。
	const int STEPS = 10;
	vec4 clip = PROJECTION_MATRIX * vec4(origin, 1.0);
	vec3 probe = screen_point(clip, CLIP_SPACE_FAR);
	vec3 end_point = screen_point(PROJECTION_MATRIX * vec4(origin + ray, 1.0), CLIP_SPACE_FAR);
	vec3 stride = (end_point - probe) / float(STEPS);
	// 原点处深度对视空间 z 的导数，把世界单位的容差换成深度缓冲单位。
	float depth_scale = abs(PROJECTION_MATRIX[2].z - PROJECTION_MATRIX[2].w * clip.z / clip.w)
		/ ((1.0 - CLIP_SPACE_FAR) * clip.w);
	float tolerance = max(abs(stride.z), 0.025 * depth_scale);
	float inverse_step = abs(stride.z) > 0.025 * depth_scale ? 1.0 / stride.z : 0.0;
	float wave = sin(dot(p, vec2(13.0, 51.0)) + TIME * 1.8);
	probe.xy += (vec2(wave * length(wind) * 0.45, 0.0) + ripple * 4.5) / VIEWPORT_SIZE;
	vec3 sky = mix(vec3(0.65, 0.77, 0.84), vec3(0.16, 0.26, 0.42), night);
	sky *= 0.81 + 0.27 * detail;
	sky += vec3(0.32, 0.39, 0.49) * flash;
	vec3 reflected = sky;
	for (int i = 1; i <= STEPS; i++) {
		probe += stride;
		if (any(lessThan(probe.xy, vec2(0.0))) || any(greaterThan(probe.xy, vec2(1.0)))) {
			break;
		}
		float surface = textureLod(scene_depth, probe.xy, 0.0).r;
		float gap = surface - probe.z;
		if (abs(gap) > tolerance) {
			continue;
		}
		// 从粗采样点向前或向后求交，并排除轮廓外的地面和遮挡物。
		float correction = gap * inverse_step;
		vec2 uv = probe.xy + stride.xy * correction;
		vec2 margin = min(uv, 1.0 - uv);
		if (min(margin.x, margin.y) <= 0.0 || abs(textureLod(scene_depth, uv, 0.0).r - surface) > 0.06 * depth_scale) {
			continue;
		}
		float visible = (1.0 - smoothstep(7.0, 10.0, float(i) + correction)) * smoothstep(0.0, 0.02, min(margin.x, margin.y));
		reflected = mix(sky, textureLod(scene_color, uv, 0.0).rgb, 0.94 * visible);
		break;
	}
	// 浅岸压暗，水越深越能看清倒影；高俯角保留更多地面纹理。
	ALBEDO = reflected * vec3(0.83, 0.93, 1.0) * (0.52 + 0.48 * pool) + sky * (0.67 * ring);
	ALPHA = wetness * (0.22 + (0.72 - 0.24 * up.z) * pool + 0.14 * ring);
}
