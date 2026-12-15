shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled;

void fragment() {
	// 鞋尖朝 UV 上方，前掌与鞋跟之间留一道空隙。
	vec2 cell = floor(UV * vec2(5.0, 9.0));
	float edge = abs(cell.x - 2.0);
	if (cell.y == 5.0 || (edge > 1.0 && (cell.y == 0.0 || cell.y >= 4.0))) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * (cell.y == 4.0 ? 0.65 : 1.0);
}
