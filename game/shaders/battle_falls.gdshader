shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
#include "battle_sky.gdshaderinc"

uniform sampler2D wave_map : filter_linear, repeat_enable;
uniform float night;
uniform float flash;
uniform float fall_time;

varying flat float part;
varying flat vec3 water;
varying flat float clock;
varying flat float height;
varying flat float spray;
varying vec3 world;
varying vec2 local;
varying float across;
varying float visibility;

float noise_at(vec2 pixel) {
	return textureLod(wave_map, (pixel + 0.5) / vec2(textureSize(wave_map, 0)), 0.0).r;
}

void vertex() {
	part = UV2.x;
	water = COLOR.rgb;
	height = length(MODEL_MATRIX[1].xyz);
	float width = length(MODEL_MATRIX[0].xyz);
	vec3 tangent = MODEL_MATRIX[0].xyz / width;
	vec3 normal = MODEL_MATRIX[2].xyz / width;
	vec3 lip = MODEL_MATRIX[3].xyz;
	// 同一条水帘横向连续，阶梯状的不同落差错开水线节奏。
	clock = fall_time * clamp(INSTANCE_CUSTOM.z, 0.35, 2.3) + dot(lip, normal) * 1.73 + lip.y * 0.41;
	float force = clamp(height * 0.65, 0.0, 1.0);
	spray = 1.0;
	vec3 pos = VERTEX;
	if (part == 1.0) {
		// 两个外角贴回共边。中部水帘沿抛物线向前探出，底部落入泡沫。
		float open_side = mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, step(0.5, UV.x));
		float bend = mix(open_side, 1.0, step(0.1, min(UV.x, 1.0 - UV.x)));
		pos.z *= mix(0.025, 0.82 + 0.4 * force, bend);
		pos.z += 0.006 * smoothstep(0.0, 0.04, UV.y);
	} else if (part >= 3.0) {
		// 每个水滴独立起跳，横向匀速，竖向恒定重力。落点始终在下游格内。
		float seed = dot(lip.xz, vec2(37.8, 91.6)) + part * 13.83;
		vec3 rnd = fract(sin(seed * vec3(1.0, 1.71, 3.19)) * 4375.3);
		float peak = (0.078 + rnd.y * 0.20) * (0.64 + 0.78 * force) * clamp(INSTANCE_CUSTOM.w, 0.4, 1.4);
		float duration = sqrt(8.0 * peak / 7.0);
		float age = fract(clock / (duration + 0.21) + rnd.z) * (duration + 0.21) / duration;
		spray = 1.0 - smoothstep(0.78, 1.0, age);
		age = min(age, 1.0);
		float radius = mix(0.026, 0.052, rnd.z) * spray;
		pos.x = (rnd.x - 0.5) * 0.72 + (rnd.z - 0.5) * age * 0.18;
		pos.y += 4.0 * peak * age * (1.0 - age) / height;
		pos.z = 0.22 + (0.16 + 0.49 * rnd.z) * age;
		vec3 right = INV_VIEW_MATRIX[0].xyz;
		pos.xz += vec2(dot(right, tangent), dot(right, normal)) * (UV.x - 0.5) * radius / width;
		pos.y += (0.5 - UV.y) * radius * (1.0 + 1.5 * abs(2.0 * age - 1.0)) / height;
	}
	VERTEX = pos;
	world = (MODEL_MATRIX * vec4(pos, 1.0)).xyz;
	local = vec2(-pos.y * height, pos.z * width);
	across = dot(world, tangent);
	// 透明水面不写深度。背面观察时沿视线裁掉被上层水面遮住的水帘和水花。
	vec3 eye = INV_VIEW_MATRIX[2].xyz;
	visibility = local.y * eye.y + local.x * dot(normal, eye);
}

void fragment() {
	if (part > 0.5 && visibility < -0.001) { discard; }
	float x = floor(across * 44.0) / 44.0;
	float depth = floor(local.x * 32.0) / 32.0;
	float run = floor(local.y * 44.0) / 44.0;
	float t = floor(clock * 24.0) / 24.0;
	float force = clamp(height * 0.65, 0.0, 1.0);
	vec3 light = sky_shadow(world);
	vec3 white = mix(vec3(0.77, 0.96, 1.0), shaft_tint(), 0.36 * shaft_strength(night));
	vec3 color = white;
	float opacity = spray;
	if (part == 1.0) {
		// 以自由落体时间为纵坐标，让细亮水线向下加速、拉长。
		float travel = sqrt(max(0.0, depth) * 0.28 + 0.006) - t;
		float broad = noise_at(vec2(x * 8.5, travel * 3.4));
		float streak = noise_at(vec2(x * 31.0 + 0.62 * broad, travel * 9.0));
		float glint = smoothstep(0.47, 0.88, streak + (broad - 0.5) * 0.48);
		float foot = 1.0 - smoothstep(0.0, 0.10 + streak * 0.27, height - local.x);
		float rim = 1.0 - smoothstep(0.0, 0.025 + broad * 0.08, local.x);
		float froth = 0.045 + 0.27 * broad + 0.56 * glint + 0.72 * foot + 0.46 * rim;
		color = mix(water * (0.67 + 0.54 * broad), white, min(1.0, floor(froth * 8.0) / 8.0));
		opacity = 0.97;
	} else if (part == 0.0) {
		float ripple = noise_at(vec2(x * 16.0, run * 9.0 - t * 5.0));
		color = mix(water, white, 0.33 + 0.58 * ripple);
		opacity = (1.0 - smoothstep(0.0, 0.038 + ripple * 0.11, -run)) * 0.84;
	} else if (part == 2.0) {
		float surge = noise_at(vec2(x * 8.0, run * 10.0 - t * 5.2));
		float bubbles = noise_at(vec2(x * 31.0, run * 25.0 - t * 8.0));
		float end = 0.16 + force * 0.13 + surge * 0.16;
		float foam = 1.0 - smoothstep(end - 0.12, end + 0.055, run - bubbles * 0.055);
		float ring = 1.0 - smoothstep(0.0, 0.042, abs(run - end - 0.074));
		color = mix(water, white, 0.52 + floor(bubbles * 4.0) * 0.16);
		opacity = clamp(foam * (0.52 + 0.78 * bubbles) + ring * 0.9 * bubbles, 0.0, 1.0);
	} else {
		color *= 1.27;
	}
	ALBEDO = color * (light * mix(vec3(1.0), vec3(0.17, 0.31, 0.51), night) + flash * 0.54);
	ALPHA = opacity;
}
