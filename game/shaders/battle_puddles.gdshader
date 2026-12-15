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
	float basin = 0.72 * patches(p * 1.85 + 7.2) + 0.28 * patches(p * 6.7);
	float shore = mix(0.9, 0.59, wetness);
	if (basin < shore) {
		discard;
	}
	float pool = smoothstep(shore, shore + 0.055, basin);
	float ring = 0.0;
	if (raining) {
		vec2 cell = ground * 2.6;
		float seed = hash_cell(floor(cell));
		float age = fract(TIME * 1.45 + seed * 19.0);
		vec2 center = 0.35 + vec2(seed, fract(seed * 73.0)) * 0.3;
		float d = abs(length(fract(cell) - center) - age * 0.34);
		ring = (1.0 - smoothstep(0.012, 0.055, d)) * (1.0 - age);
	}

	// 在视空间沿反射线采样，兼容战棋正交镜头和演出透视镜头。
	vec3 up = VIEW_MATRIX[1].xyz;
	vec3 incident = PROJECTION_MATRIX[3].w == 0.0 ? normalize(VERTEX) : vec3(0.0, 0.0, -1.0);
	vec3 ray_step = reflect(incident, up) * 0.085;
	vec4 clip = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	vec4 clip_step = PROJECTION_MATRIX * vec4(ray_step, 0.0);
	float wave = sin(dot(p, vec2(13.0, 51.0)) + TIME * length(wind));
	vec2 distortion = vec2(wave * 0.35, ring * 1.6) / VIEWPORT_SIZE;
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
		if (gap >= 0.0 && gap < 0.18) {
			float fade = smoothstep(12.0, 17.0, float(i));
			reflected = mix(textureLod(scene_color, uv, 0.0).rgb, sky, 0.12 + 0.88 * fade);
			break;
		}
	}
	ALBEDO = reflected * vec3(0.83, 0.93, 1.0) + sky * (0.55 * ring + 0.14 * (1.0 - pool));
	ALPHA = wetness * (0.56 * pool + 0.12 + 0.19 * ring);
}
