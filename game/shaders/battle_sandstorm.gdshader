shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_never;

uniform vec2 wind;
uniform float night;
uniform float sand_amount = 0.0;
varying flat vec4 grain;

void vertex() {
	// 每格一个贴地尘团、两粒飞沙。以实际地面为起点，沿风向跃起后落下。
	vec3 pos = MODEL_MATRIX[3].xyz;
	float band = UV2.x;
	vec3 seed = fract(vec3(pos.xz, band + 1.0) * vec3(0.1031, 0.1030, 0.0973));
	seed += dot(seed, seed.yzx + 33.33);
	seed = fract((seed.xxy + seed.yzz) * seed.zyx);
	bool low = band < 0.25;
	float age = fract(seed.x + TIME * (0.95 + band * 0.65 + seed.z * 0.36));
	float life = 4.0 * age * (1.0 - age);
	pos.xz += (seed.yz - 0.5) * 0.68 + wind * (age - 0.5) * (1.1 + band * 0.6);
	pos.y += 0.055 + life * (0.11 + band * (0.28 + seed.y * 1.15));
	float gust = smoothstep(0.7, 3.35, length(wind));
	vec2 drift = (VIEW_MATRIX * vec4(wind.x, 0.0, wind.y, 0.0)).xy;
	vec2 axis = drift / max(length(drift), 0.001);
	float scale = 0.76 + seed.z * 0.48;
	vec2 size = low ? vec2(0.82 + gust * 0.53, 0.26) : vec2(0.06 + gust * 0.10, 0.026);
	VERTEX.xy = mat2(axis, vec2(-axis.y, axis.x)) * (VERTEX.xy * size * scale);
	MODELVIEW_MATRIX = mat4(1.0);
	MODELVIEW_MATRIX[3] = VIEW_MATRIX * vec4(pos, 1.0);
	vec3 tint = mix(vec3(0.60, 0.31, 0.12), vec3(1.0, 0.86, 0.54), seed.z);
	grain = vec4(tint * mix(vec3(1.0), vec3(0.51, 0.47, 0.51), night),
		life * (low ? 0.11 + 0.14 * gust : 0.56 + 0.32 * gust));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float fade = max(0.0, 1.0 - dot(p, p));
	ALBEDO = grain.rgb;
	ALPHA = min(1.0, sand_amount * grain.a * (UV2.x < 0.25 ? fade * fade : smoothstep(0.0, 0.66, fade)));
}
