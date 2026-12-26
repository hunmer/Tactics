shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// 雨雪粒子由 battle_weather.gdshader 在世界空间绘制。
uniform float rain_amount : hint_range(0.0, 1.0) = 0.0;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec2 lightning; // 落雷横坐标、闪光强度
uniform bool fog_enabled = false;
uniform vec4 fog_color : source_color;
uniform vec4 fog_view = vec4(0.0, 0.0, 0.707107, -0.707107); // 风场与镜头的相对位移、镜头右向 XZ
uniform sampler2D cloud_map : filter_linear_mipmap, repeat_enable;

vec4 drifting_fog(vec2 uv, float vignette, float aspect) {
	// 复用云图的低分辨率层，拉成两层交错的薄雾，棋盘中心保持通透。
	vec2 right = fog_view.zw;
	vec2 down = vec2(-right.y, right.x);
	vec2 p = right * (uv.x - 0.5) * aspect
		+ down * (uv.y - 0.5) * 2.2;
	float bank = textureLod(cloud_map, p * 0.58 + fog_view.xy, 3.0).r;
	float wisp = textureLod(cloud_map, p + fog_view.xy * 2.2 + vec2(0.43, 0.71), 2.4).r;
	float far_haze = 1.0 - smoothstep(0.02, 0.48, uv.y);
	float alpha = 0.055 + far_haze * 0.17 + vignette * 0.12
		+ (0.13 * bank + 0.09 * wisp) * (0.55 + vignette + 0.45 * far_haze);
	return vec4(fog_color.rgb * alpha, alpha);
}

vec4 storm_tint(vec2 uv, float vignette) {
	// 平滑三角波替代全屏逐像素 sin；周期与原氛围流动接近，但在
	// Compatibility 渲染器上的成本更稳定。
	float cloud_phase = fract(
		(uv.x * 5.2 + uv.y * 2.7 + TIME * 0.035) * 0.15915494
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
		vec2 offset = uv - vec2(lightning.x, 0.0);
		float spill = lightning.y * (0.055 + 0.25 * max(0.0, 1.0 - dot(offset, offset) * 1.45));
		premultiplied_rgb += vec3(0.71, 0.85, 1.0) * spill;
	}
	return vec4(premultiplied_rgb, alpha);
}

void fragment() {
	float vignette = smoothstep(0.24, 0.82, length(UV - vec2(0.5)));
	if (fog_enabled) {
		COLOR = drifting_fog(UV, vignette, SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x);
	} else {
		COLOR = storm_tint(UV, vignette);
	}
}
