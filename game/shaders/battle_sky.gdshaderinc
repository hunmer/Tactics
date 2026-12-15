// 天空和地形共用同一个云场、飞行轨迹和振翅相位。
uniform sampler2D cloud_map : filter_linear_mipmap, repeat_enable;
uniform vec4 sky_motion; // 云层世界位移 XZ，向阳射线每单位高度的水平偏移 XZ
uniform vec4 flock; // 鸟群中心 XZ，带飞行方向的淡入淡出，直射光强度
uniform vec4 birds[6]; // 相对位置 XZ，振翅，大小

vec2 cloud_uv(vec2 world) {
	vec2 p = world - sky_motion.xy;
	return vec2(p.x - p.y, p.x + p.y) * 0.70710678 / vec2(16.0, 10.0);
}

float cloud_shade(vec2 cloud) {
	return smoothstep(0.025, 0.60, textureLod(cloud_map, cloud_uv(cloud), 2.6).r);
}

// 暮色先收光束，再熄直射光。雨雪的透光量最高约为 0.29。
float shaft_strength(float dusk) {
	return smoothstep(0.30, 0.98, flock.w) * (1.0 - smoothstep(0.06, 0.50, dusk));
}

vec3 shaft_tint() {
	float low = smoothstep(0.04, 1.24, dot(sky_motion.zw, sky_motion.zw));
	return mix(vec3(1.0, 0.94, 0.72), vec3(1.0, 0.72, 0.35), low);
}

float bird_visibility() {
	return abs(flock.z) * smoothstep(0.30, 0.72, flock.w);
}

#ifdef SKY_BACKDROP
uniform vec4 sky_view = vec4(0.0, 0.0, 0.70710678, -0.70710678);

vec3 paint_clouds(vec3 behind, vec2 world, vec2 down, float dusk, float storm) {
	vec2 uv = cloud_uv(world);
	float thickness = textureLod(cloud_map, uv, 0.0).r;
	if (thickness < 0.045) { return behind; }
	// 朝上的云缘最亮，底部叠出几级偏冷的阴面。
	vec2 up = vec2(down.x - down.y, down.x + down.y) * 0.70710678 / vec2(16.0, 10.0);
	float cap = textureLod(cloud_map, uv - up * 0.24, 0.0).r;
	float shelf = textureLod(cloud_map, uv - up * 0.67, 1.0).r;
	float light = 0.38 + 0.62 * thickness - 0.36 * cap - 0.45 * shelf;
	light = floor(clamp(light + 0.35 * (1.0 - smoothstep(0.0, 0.18, cap)), 0.0, 1.0) * 5.0) * 0.2;
	vec3 shade = mix(vec3(0.61, 0.71, 0.85), vec3(0.09, 0.14, 0.26), dusk);
	vec3 rim = mix(vec3(1.0, 0.98, 0.86), vec3(0.41, 0.53, 0.72), dusk);
	vec3 color = mix(shade, rim, light);
	color = mix(color, color * vec3(0.46, 0.52, 0.61), storm);
	return mix(behind, color, 0.88 * smoothstep(0.045, 0.14, thickness));
}

float flying_birds(vec2 world, vec2 right, vec2 down) {
	vec2 local = world - flock.xy;
	float alpha = bird_visibility();
	if (alpha <= 0.0 || dot(local, local) > 5.1) { return 0.0; }
	float facing = (right.x - right.y) * 0.70710678 * sign(flock.z);
	for (int i = 0; i < 6; i++) {
		vec2 d = local - birds[i].xy;
		vec2 p = vec2(dot(d, right), dot(d, down)) * vec2(5.4, 1.62) / birds[i].w;
		if (abs(p.x) > 1.0 || abs(p.y) > 1.1) { continue; }
		// 翼根、肘和翼尖分别弯折，滑翔时翅尖略翘。
		float x = abs(p.x);
		float wing = birds[i].z;
		float arc = -wing * x * 0.78 - 0.28 * min(x * 2.2, (1.0 - x) * 1.8);
		float feather = abs(p.y - arc) - (0.095 + 0.12 * (1.0 - x));
		float body = length(vec2((p.x - facing * 0.05) * 0.53, p.y - 0.028)) - 0.15;
		float mask = 1.0 - smoothstep(-0.035, 0.054, min(feather, body));
		if (mask > 0.0) { return alpha * mask; }
	}
	return 0.0;
}
#else
// 立绘按等距相机的 30° 仰角排版。把屏幕高度还原为竖直高度，避免树梢向远处倾倒。
vec3 billboard_world(vec3 center, vec2 local, vec3 right) {
	return center + right * local.x + vec3(0.0, local.y * 1.15470054, 0.0);
}

float bird_shadow(vec2 world) {
	vec2 local = world - flock.xy;
	float alpha = bird_visibility();
	if (alpha <= 0.0 || dot(local, local) > 4.3) { return 0.0; }
	for (int i = 0; i < 6; i++) {
		vec2 d = local - birds[i].xy;
		if (dot(d, d) > 0.18) { continue; }
		vec2 p = vec2((d.x - d.y) * sign(flock.z), d.x + d.y) * 0.70710678 / birds[i].w;
		// 俯视时下拍缩短翼展，翼尖后掠，投影边缘留半影。
		float span = abs(p.y) / (0.34 - 0.10 * abs(birds[i].z));
		float edge = abs(p.x + span * (0.18 * span - 0.105)) - 0.073 * (1.0 - span);
		float body = length(vec2(p.x * 0.32, p.y)) - 0.059;
		float shape = min(body, max(edge, (span - 1.0) * 0.19));
		if (shape < 0.06) { return alpha * (1.0 - smoothstep(-0.04, 0.06, shape)); }
	}
	return 0.0;
}

vec3 sky_shadow(vec3 world) {
	if (flock.w <= 0.001) { return vec3(1.0); }
	vec2 cloud = world.xz + sky_motion.zw * max(5.2 - world.y, 0.0);
	float shade = cloud_shade(cloud);
	vec2 flight = world.xz + sky_motion.zw * max(3.8 - world.y, 0.0);
	float bird = bird_shadow(flight);
	return (1.0 - flock.w * shade * vec3(0.30, 0.25, 0.17))
		* (1.0 - bird * vec3(0.52, 0.49, 0.42));
}
#endif
