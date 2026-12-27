shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_inverted;

// 与地面实线共用顶点。反向深度测试仅保留被场景遮住的片段。
void vertex() {
	// 填色的 UV 为零，退化为一个点，不绘制红蓝色块。
	if (UV.y < 0.5) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	// 每条格边三段，留半个间隙在两端，转角处不会连成长实线。
	if (abs(fract(UV.x * 3.0) - 0.5) > 0.31) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ALPHA = 0.85;
}
