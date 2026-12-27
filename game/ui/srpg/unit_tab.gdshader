shader_type canvas_item;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	// 紫晶的蓝通道保留花纹层次。透明边界沿用原图，白色字形和普通菱形沿用主题色。
	vec4 texel = texture(TEXTURE, UV);
	if (texel.r != texel.g || texel.g != texel.b) {
		COLOR = vec4(tint.rgb, COLOR.a * texel.b);
	}
}
