shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float wetness;
uniform bool raining;
uniform float night;
uniform vec2 wind;
varying vec2 ground;

float hash_cell(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float patches(vec2 p) {
	vec2 c = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash_cell(c), hash_cell(c + vec2(1, 0)), f.x),
		mix(hash_cell(c + vec2(0, 1)), hash_cell(c + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	VERTEX = VERTEX.xzy;
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// 世界坐标固定水岸，积水时由低处向外扩张。
	vec2 p = floor(ground * 48.0) / 48.0;
	float basin = 0.84 * patches(p * 1.35 + 7.2) + 0.16 * patches(p * 5.0);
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
		float age = fract(TIME * (0.95 + 0.65 * seed) + seed * 19.0);
		vec2 offset = fract(cell) - (0.39 + vec2(seed, fract(seed * 73.0)) * 0.22);
		float radius = length(offset);
		float d = radius - age * 0.38;
		float decay = 1.0 - smoothstep(0.1, 1.0, age);
		float crest = 1.0 - smoothstep(0.009, 0.048, abs(d));
		float wake = 1.0 - smoothstep(0.0, 0.06, abs(d + 0.082));
		ring = (crest + 0.42 * wake) * decay;
		// 波峰和波谷反向推移倒影，随镜头旋转保持径向扩散。
		vec2 radial = offset / max(radius, 0.01);
		ripple = (VIEW_MATRIX * vec4(radial.x, 0.0, radial.y, 0.0)).xy * (crest - wake) * decay;
	}

	// 在视空间沿反射线采样，兼容战棋正交镜头和演出透视镜头。
	vec3 up = VIEW_MATRIX[1].xyz;
	vec3 incident = PROJECTION_MATRIX[3].w == 0.0 ? normalize(VERTEX) : vec3(0.0, 0.0, -1.0);
	vec3 ray_step = reflect(incident, up) * 0.115;
	vec4 clip = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	vec4 clip_step = PROJECTION_MATRIX * vec4(ray_step, 0.0);
	float wave = sin(dot(p, vec2(13.0, 51.0)) + TIME * 1.8);
	vec2 distortion = (vec2(wave * length(wind) * 0.45, 0.0) + ripple * 4.5) / VIEWPORT_SIZE;
	vec3 sky = mix(vec3(0.65, 0.77, 0.84), vec3(0.16, 0.26, 0.42), night);
	vec3 reflected = sky;
	for (int i = 1; i <= 16; i++) {
		clip += clip_step;
		if (clip.w <= 0.0) {
			break;
		}
		vec2 uv = clip.xy / clip.w * 0.5 + 0.5 + distortion;
		if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
			break;
		}
		float depth = textureLod(scene_depth, uv, 0.0).r;
		float z = mix(CLIP_SPACE_FAR, 1.0, depth);
		vec2 scene_zw = INV_PROJECTION_MATRIX[2].zw * z + INV_PROJECTION_MATRIX[3].zw;
		float gap = scene_zw.x / scene_zw.y - (VERTEX.z + ray_step.z * float(i));
		if (gap >= 0.0 && gap < 0.22) {
			// 回到同一深度平面的交点，避免等步长采样把竖直贴图切成横条。
			if (ray_step.z < -0.001 && gap < -ray_step.z) {
				vec4 hit = clip + clip_step * (gap / ray_step.z);
				uv = hit.xy / hit.w * 0.5 + 0.5 + distortion;
			}
			float fade = smoothstep(12.0, 17.0, float(i));
			reflected = mix(textureLod(scene_color, uv, 0.0).rgb, sky, 0.06 + 0.94 * fade);
			break;
		}
	}
	ALBEDO = reflected * vec3(0.82, 0.92, 1.0) + sky * (0.72 * ring + 0.14 * (1.0 - pool));
	ALPHA = wetness * (0.71 * pool + 0.12 + 0.14 * ring);
}
