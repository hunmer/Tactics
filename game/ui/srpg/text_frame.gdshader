shader_type canvas_item;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	// 黑底亮度低于羽毛阴影。仅在黑色边缘恢复覆盖率，保留暗部层次。
	vec3 rgb = texture(TEXTURE, UV).rgb;
	float peak = max(max(rgb.r, rgb.g), rgb.b);
	float coverage = smoothstep(0.025, 0.12, peak);
	COLOR = tint * vec4(rgb / max(coverage, 0.3), coverage);
}
