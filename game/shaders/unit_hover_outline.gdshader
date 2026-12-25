shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D sheet : filter_nearest, repeat_disable;
uniform vec4 frame_uv;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

// 图集相邻帧的像素不能参与当前轮廓。
float coverage(vec2 uv) {
	if (any(lessThan(uv, frame_uv.xy)) || any(greaterThanEqual(uv, frame_uv.zw))) {
		return 0.0;
	}
	return textureLod(sheet, uv, 0.0).a;
}

void fragment() {
	vec2 radius = 2.0 * fwidth(UV);
	if (coverage(UV) >= 0.1) {
		discard;
	}
	float edge = 0.0;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * TAU / 8.0;
		edge = max(edge, coverage(UV + radius * vec2(cos(angle), sin(angle))));
	}
	if (edge < 0.1) {
		discard;
	}
	ALBEDO = vec3(1.0, 0.83, 0.22);
}
