shader_type spatial;
render_mode blend_add, cull_disabled, depth_draw_never, unshaded;

uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;
uniform vec4 frame_rect;
uniform vec3 to_moon;
uniform vec4 moonlight : source_color;
varying vec3 moon_view;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	moon_view = mat3(VIEW_MATRIX) * to_moon;
}

// 只在当前帧内找朝向月亮的轮廓，不让图集相邻动作遮掉高光。
float exposed(vec2 point, vec2 size) {
	vec2 local = point - frame_rect.xy;
	if (any(lessThan(local, vec2(0.0))) || any(greaterThanEqual(local, frame_rect.zw))) {
		return 1.0;
	}
	return 1.0 - texture(sheet, point / size).a;
}

void fragment() {
	vec2 size = vec2(textureSize(sheet, 0));
	vec2 p = floor(UV * size) + 0.5;
	// 镜像动作只翻转取样方向，月光仍来自世界坐标的同一侧。
	vec2 ray = vec2(moon_view.x * sign(dFdx(UV.x)), -max(moon_view.y, 0.15));
	ray /= max(abs(ray.x), abs(ray.y));
	vec4 pixel = texture(sheet, UV);
	if (pixel.a < 0.1) { discard; }
	float width = max(1.0, frame_rect.w / 64.0);
	float edge = 0.60 * exposed(p + ray * width, size) + 0.28 * exposed(p + ray * width * 2.5, size);
	ALBEDO = (pixel.rgb * 0.95 + vec3(edge)) * COLOR.rgb * moonlight.rgb;
	ALPHA = pixel.a * COLOR.a * moonlight.a;
}
