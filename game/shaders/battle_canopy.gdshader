shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D leaves : source_color, filter_nearest, repeat_disable;
uniform vec2 wind;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(origin, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float phase = dot(NODE_POSITION_WORLD.xz, vec2(1.2, 0.72));
	float sway = sin(TIME * 1.7 - phase) + 0.32 * sin(TIME * 3.9 + phase + UV.y * 17.0);
	float tip = smoothstep(0.22, 0.9, 1.0 - UV.y);
	float drift = dot(wind, INV_VIEW_MATRIX[0].xz);
	vec2 uv = UV;
	vec2 size = vec2(textureSize(leaves, 0));
	vec2 offset = vec2(tip * (drift + length(wind) * sway) * 1.45, 0.0);
	// 相邻叶簇错相颤动，树冠下缘衰减到零，静风时停止。
	vec2 p = UV * size;
	float flutter = min(length(wind), 1.25) * smoothstep(0.30, 0.68, 1.0 - UV.y);
	offset += flutter * vec2(
		0.65 * sin(TIME * 6.2 + phase + p.x * 0.38 + p.y * 0.21),
		0.58 * sin(TIME * 5.1 - phase - p.x * 0.25 + p.y * 0.43));
	uv -= offset / size;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) { discard; }
	vec4 pixel = texture(leaves, uv) * COLOR;
	ALBEDO = pixel.rgb;
	ALPHA = pixel.a;
	ALPHA_SCISSOR_THRESHOLD = 0.1;
}
