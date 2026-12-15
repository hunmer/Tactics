shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// 这里只处理全屏色调。雨雪由 battle_weather.gdshader 在世界空间绘制。
uniform float rain_amount : hint_range(0.0, 1.0) = 0.0;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec2 lightning; // 落雷横坐标、闪光强度

void fragment() {
	float vignette = smoothstep(0.24, 0.82, length(UV - vec2(0.5)));
	// 平滑三角波替代全屏逐像素 sin；周期与原氛围流动接近，但在
	// Compatibility 渲染器上的成本更稳定。
	float cloud_phase = fract(
		(UV.x * 5.2 + UV.y * 2.7 + TIME * 0.035) * 0.15915494
	);
	float cloud_triangle = 1.0 - abs(cloud_phase * 2.0 - 1.0);
	float slow_cloud = cloud_triangle * cloud_triangle * (3.0 - 2.0 * cloud_triangle);
	float rain_atmosphere = rain_amount * (
		0.135 + vignette * 0.085 + slow_cloud * 0.035
	);
	float squall = smoothstep(0.55, 1.0, snow_amount);
	float snow_atmosphere = snow_amount * 0.045 + squall * (0.035 + vignette * 0.12 + slow_cloud * 0.065);

	vec3 premultiplied_rgb = vec3(0.075, 0.13, 0.19) * rain_atmosphere;
	float alpha = rain_atmosphere;
	premultiplied_rgb = vec3(0.72, 0.82, 0.93) * snow_atmosphere
		+ premultiplied_rgb * (1.0 - snow_atmosphere);
	alpha = snow_atmosphere + alpha * (1.0 - snow_atmosphere);

	if (lightning.y > 0.0) {
		vec2 offset = UV - vec2(lightning.x, 0.0);
		float spill = lightning.y * (0.055 + 0.25 * max(0.0, 1.0 - dot(offset, offset) * 1.45));
		premultiplied_rgb += vec3(0.71, 0.85, 1.0) * spill;
	}
	COLOR = vec4(premultiplied_rgb, alpha);
}
