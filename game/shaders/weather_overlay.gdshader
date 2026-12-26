shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// 雨雪粒子由 battle_weather.gdshader 在世界空间绘制。
uniform float rain_amount : hint_range(0.0, 1.0) = 0.0;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec2 lightning; // 落雷横坐标、闪光强度
uniform float fog_amount = 0.0;
uniform float sand_amount = 0.0;
uniform vec2 sand_origin;
uniform vec2 sand_wind;
uniform vec4 fog_color : source_color;
uniform vec4 sand_color : source_color;
uniform vec4 fog_view = vec4(0.0, 0.0, 0.707107, -0.707107); // 风场与镜头的相对位移、镜头右向 XZ
uniform sampler2D cloud_map : filter_linear_mipmap, repeat_enable;

vec2 haze_plane(vec2 uv, float aspect) {
	vec2 right = fog_view.zw;
	vec2 down = vec2(-right.y, right.x);
	return right * (uv.x - 0.5) * aspect
		+ down * (uv.y - 0.5) * 2.2;
}

vec4 blowing_sand(vec2 uv, vec2 p, float vignette) {
	// 转到顺风坐标。宽沙墙后面掠过速度更快的窄尘带，镜头转向时风向仍跟随地图。
	float speed = length(sand_wind);
	vec2 along = speed > 0.001 ? sand_wind / speed : vec2(1.0, 0.0);
	vec2 across = vec2(-along.y, along.x);
	vec2 local = vec2(dot(p, along), dot(p, across));
	vec2 flow = vec2(dot(sand_origin, along), dot(sand_origin, across));
	vec2 bank_uv = (local + flow) * vec2(0.68, 1.25);
	float bank = textureLod(cloud_map, bank_uv, 2.8).r;
	vec2 trail_uv = (local + flow * 1.7) * vec2(0.83, 3.9) + vec2(0.32, bank * 0.13);
	float trail = textureLod(cloud_map, trail_uv, 2.1).r;
	float streak = textureLod(cloud_map, (local + flow * 2.6) * vec2(1.35, 11.0), 1.8).r;
	float gust = smoothstep(1.0, 3.5, speed);
	float dust = bank * 0.32 + trail * 0.22 + streak * (0.05 + gust * 0.09);
	float distance_fade = 1.0 - smoothstep(0.03, 0.50, uv.y);
	float alpha = 0.105 + 0.24 * distance_fade + 0.14 * vignette + 0.05 * gust
		+ dust * (0.4 + 0.45 * vignette + 0.28 * distance_fade);
	vec3 tint = sand_color.rgb * mix(vec3(0.76, 0.58, 0.42), vec3(1.14, 1.14, 1.18), 0.50 + trail * 0.5 - bank * 0.35);
	return vec4(tint, 1.0) * min(alpha, 0.76);
}

vec4 drifting_fog(vec2 uv, vec2 p, float vignette) {
	// 复用云图的低分辨率层，拉成两层交错的薄雾，棋盘中心保持通透。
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
	vec4 haze = vec4(0.0);
	if (fog_amount > 0.0 || sand_amount > 0.0) {
		vec2 p = haze_plane(UV, SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x);
		if (fog_amount > 0.0) {
			haze += drifting_fog(UV, p, vignette) * fog_amount;
		}
		if (sand_amount > 0.0) {
			haze += blowing_sand(UV, p, vignette) * sand_amount;
		}
		// 预乘透明度和颜色一起限制，最浓时仍保留地图轮廓。
		haze *= min(1.0, 0.86 / max(haze.a, 0.001));
	}
	if (rain_amount > 0.0 || snow_amount > 0.0) {
		haze += storm_tint(UV, vignette) * (1.0 - haze.a);
	}
	COLOR = haze;
}
