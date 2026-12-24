// 每个网格交点只存一个收拢方向，顶面、侧壁和邻格沿同一段圆弧移动。
uniform bool round_corners = false;
uniform sampler2D corner_map : filter_nearest, repeat_disable;
const float CORNER_STEP = 0.70710678;
const float CORNER_RADIUS = 1.0 / 3.0;
const float CORNER_INSET = CORNER_RADIUS * (1.0 - 0.70710678) * CORNER_STEP;

vec2 corner_offset(vec2 world_xz) {
	if (!round_corners) { return vec2(0.0); }
	vec2 grid = world_xz / CORNER_STEP;
	vec2 local = abs(fract(grid) - 0.5);
	float d = max(local.x, local.y);
	if (d >= CORNER_RADIUS) { return vec2(0.0); }
	ivec2 point = ivec2(floor(grid)) + ivec2(1);
	vec2 direction = texelFetch(corner_map, point, 0).rg;
	// 在两条边上分别取 (d+t,t)、(t,d+t)，求与圆心 (r,r) 距离为 r 的 t。
	float t = CORNER_RADIUS - 0.5 * (d + sqrt(2.0 * CORNER_RADIUS * CORNER_RADIUS - d * d));
	return direction * (t * CORNER_STEP);
}
