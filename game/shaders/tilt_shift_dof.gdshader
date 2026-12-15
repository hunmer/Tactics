shader_type canvas_item;
render_mode unshaded;

// 清晰区域只取原图。前后景共用已有的屏幕 mipmap，HUD 在后续画布层绘制。
uniform sampler2D screen_sharp : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_blurred : hint_screen_texture, repeat_disable, filter_linear_mipmap;

uniform float focus_y : hint_range(0.0, 1.0) = 0.5;
uniform float focus_half_height : hint_range(0.02, 0.4) = 0.13;
uniform float focus_feather : hint_range(0.02, 0.5) = 0.27;
uniform float max_blur_lod : hint_range(0.0, 5.0) = 2.6;
uniform float far_strength : hint_range(0.0, 1.5) = 0.78;
uniform float near_lod : hint_range(0.0, 5.0) = 2.4;
uniform float near_edge[64];
uniform float vignette_strength : hint_range(0.0, 0.25) = 0.05;

void fragment() {
	vec2 screen_uv = SCREEN_UV;
	float amount = 0.0;
	float lod = max_blur_lod;
	if (screen_uv.y > 0.64) {
		float x = screen_uv.x * 63.0;
		int col = min(int(x), 62);
		float edge = mix(near_edge[col], near_edge[col + 1], fract(x));
		float feather = clamp(1.0 - edge, 0.13, 0.31);
		amount = smoothstep(max(0.65, edge), max(0.65, edge) + feather, screen_uv.y);
		lod = near_lod;
	} else {
		amount = smoothstep(focus_half_height, focus_half_height + focus_feather, focus_y - screen_uv.y) * far_strength;
	}
	vec4 result = textureLod(screen_sharp, screen_uv, 0.0);
	if (amount > 0.001) {
		vec4 blurred = textureLod(screen_blurred, screen_uv, lod * amount);
		result = mix(result, blurred, amount);
	}

	// 极轻的镜头暗角只作用于远离焦区的内容，避免覆盖昼夜系统的色彩设计。
	vec2 centered = screen_uv - vec2(0.5);
	float vignette = smoothstep(0.34, 0.72, length(centered));
	result.rgb *= 1.0 - vignette * vignette_strength * amount;
	COLOR = result;
}
