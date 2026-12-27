shader_type canvas_item;

varying vec4 ink;

void vertex() {
	ink = COLOR;
}

void fragment() {
	// 原图白纸不参与着色，浅灰墨迹按明度转为覆盖率。
	vec3 paper = texture(TEXTURE, UV).rgb;
	float coverage = 1.0 - dot(paper, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(ink.rgb, ink.a * clamp(coverage * 2.0, 0.0, 1.0));
}
