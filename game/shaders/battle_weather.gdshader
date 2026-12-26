shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_never;

uniform float snow_fraction = 0.0;
uniform vec2 wind;
uniform float night;
uniform float intensity = 0.0;
uniform vec2 fall_time;
varying flat float snow_mix;
varying flat float opacity;
varying flat float impact;
varying flat float drift;

vec3 random3(vec3 p) {
	vec3 v = fract(p * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yxz + 33.33);
	return fract((v.xxy + v.yxx) * v.zyx);
}

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	float band = UV2.x;
	vec3 seed = random3(vec3(pos.xz, 7.0 + band * 13.0));
	// 雨雪共用同一批面片。按独立于密度的种子逐片换形，换形瞬间透明。
	snow_mix = snow_fraction - (0.06 + 0.88 * seed.y);
	bool snow = snow_mix > 0.0;
	float clock = snow ? fall_time.y : fall_time.x;
	bool drip = !snow && ((INSTANCE_CUSTOM.w > 0.0 && band < 0.75)
		|| (INSTANCE_CUSTOM.w < 0.0 && band < 0.25));
	bool blowing = band < 0.25 && !drip && seed.z > (snow ? 0.56 : 0.75);
	float speed = snow ? 0.16 + 0.10 * seed.y : 1.55 + 0.48 * seed.y;
	if (blowing || drip) {
		speed = (blowing ? 0.34 : 1.03) + 0.29 * seed.y;
	}
	float cycle = clock * speed + seed.x;
	float age = fract(cycle);
	// 每次落点都变，始终限制在当前格顶面内。
	vec3 drop = random3(vec3(pos.xz, floor(cycle) + band * 31.0 + 1.0));
	pos.xz += (drop.xy - 0.5) * 0.61;
	float size = (0.8 + 0.40 * drop.z) * (1.0 + 0.65 * max(0.0, intensity - 1.0));
	float height = 2.0 + 1.8 * band;
	// 远景缩放时给细线保留约一个屏幕像素。
	float w = PROJECTION_MATRIX[3].w + PROJECTION_MATRIX[2].w * (VIEW_MATRIX * vec4(pos, 1.0)).z;
	float pixel = 2.0 * w / (abs(PROJECTION_MATRIX[1].y) * VIEWPORT_SIZE.y);
	vec2 breeze = wind * (2.1 / (0.85 + length(wind)));
	float surge = smoothstep(0.5, 1.0, intensity);
	impact = 0.0;
	drift = 0.0;
	if (blowing) {
		// 强风把远层的一部分小颗粒卷成贴地雪粉；低洼处积聚较厚的雨雾。
		float life = 4.0 * age * (1.0 - age);
		float gust = 0.5 + 0.5 * sin(clock * 2.3 - dot(pos.xz, vec2(1.3, 0.83)));
		float low = 1.0 - smoothstep(0.35, 1.75, pos.y);
		float side = dot(breeze, INV_VIEW_MATRIX[0].xz);
		pos.xz += breeze * (age - 0.5) * (snow ? 0.58 : 0.20);
		pos.y += 0.045 + life * (0.04 + 0.08 * gust);
		VERTEX.xy *= vec2(0.59 + 0.68 * abs(side), 0.15 + 0.10 * gust) * size * surge;
		VERTEX.y += VERTEX.x * side * (0.5 - age) * 0.18;
		opacity = life * surge * (snow ? 0.20 + 0.24 * gust : 0.06 + 0.15 * low);
		drift = 1.0;
	} else if (drip) {
		// 两侧屋檐各占一层，树叶只占远层。凝结后加速下落，末段溅开。
		float radius = abs(INSTANCE_CUSTOM.w);
		float side = INSTANCE_CUSTOM.w > 0.0 ? (band < 0.25 ? -1.0 : 1.0) : sign(drop.x - 0.5);
		float x = radius * side * (0.88 + 0.12 * drop.y);
		vec3 source = INSTANCE_CUSTOM.xyz + INV_VIEW_MATRIX[0].xyz * x;
		float fall = clamp((age - 0.13) / 0.72, 0.0, 1.0);
		float distance = max(0.1, source.y - MODEL_MATRIX[3].y) * fall * fall;
		pos = source + vec3(breeze.x, 0.0, breeze.y) * (distance * 0.048);
		pos.y -= distance;
		// 避免水珠落入立绘平面背后。
		pos += INV_VIEW_MATRIX[2].xyz * (0.04 + distance * INV_VIEW_MATRIX[2].y);
		opacity = (0.66 + 0.28 * intensity) * smoothstep(0.0, 0.12, age);
		if (age < 0.85) {
			VERTEX.xy *= vec2(max(0.046 * size, pixel * 2.0), 0.049 + 0.13 * fall);
			impact = -1.0;
		} else {
			impact = max(0.001, (age - 0.85) / 0.15);
			pos.y += 0.33 * impact * (1.0 - impact);
			VERTEX.xy *= vec2(0.09 + 0.25 * impact, 0.076) * size;
			opacity *= 1.0 - impact * impact;
		}
	} else if (snow) {
		float angle = age * (7.0 + 4.0 * seed.z) + drop.z * 6.28;
		vec2 sway = vec2(sin(angle), cos(1.35 * angle)) * (0.11 + 0.15 * band);
		pos.xz += sway * sin(age * PI) - breeze * (0.85 + 0.8 * band + 1.1 * surge) * (1.0 - age);
		pos.y += (height + 0.06 * sin(angle * 1.5)) * (1.0 - age);
		float spin = angle * (seed.x - 0.5);
		vec2 axis = vec2(cos(spin), sin(spin));
		VERTEX.x *= 0.63 + 0.37 * abs(cos(angle));
		VERTEX.xy = mat2(axis, vec2(-axis.y, axis.x)) * VERTEX.xy;
		VERTEX.x += VERTEX.y * dot(breeze, INV_VIEW_MATRIX[0].xz) * surge * 0.55;
		VERTEX.xy *= max((0.037 + 0.065 * band) * size, pixel * (1.6 + band));
		opacity = (0.63 + 0.33 * band) * smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.93, 1.0, age));
	} else if (age < 0.83) {
		float fall = age / 0.83;
		vec3 travel = vec3(breeze.x, 0.0, breeze.y) * (0.74 + seed.z * 0.24 + 0.68 * surge);
		travel.y = -height;
		pos -= travel * (1.0 - fall);
		// 雨线尖端沿真实下降方向移动，投影随镜头转向和俯角变化。
		vec2 delta = (VIEW_MATRIX * vec4(travel, 0.0)).xy;
		vec2 dir = delta / max(length(delta), 0.001);
		float width = max((0.014 + 0.012 * band) * size, pixel * 1.2);
		float streak = (0.16 + 0.20 * band) * size * (0.78 + 0.46 * surge);
		VERTEX.xy = vec2(-dir.y, dir.x) * VERTEX.x * width - dir * (1.0 - UV.y) * streak;
		opacity = (0.49 + 0.34 * band) * smoothstep(0.0, 0.055, fall);
	} else {
		// 用雨线余下的生命周期画一对弹起的水珠，落地无需逐滴创建节点。
		impact = max(0.001, (age - 0.83) / 0.17);
		pos.y += 0.014 + 0.20 * impact * (1.0 - impact) * size;
		VERTEX.xy *= vec2(0.075 + impact * 0.14, 0.064) * size;
		VERTEX.y += VERTEX.x * (seed.z - 0.5) * 0.58;
		opacity = (0.55 + 0.3 * band) * (1.0 - impact * impact);
	}
	// 让每一组粒子错开淡入，阵雨和暴雪仍用同一个绘制批次。
	opacity *= smoothstep(seed.z - 0.24, seed.z, intensity) * smoothstep(0.0, 0.20, intensity);
	opacity *= smoothstep(0.0, 0.06, abs(snow_mix));
	MODELVIEW_MATRIX = mat4(1.0);
	MODELVIEW_MATRIX[3] = VIEW_MATRIX * vec4(pos, 1.0);
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	bool snow = snow_mix > 0.0;
	float alpha = opacity;
	vec3 tint;
	if (drift > 0.0) {
		vec2 q = UV * 2.0 - 1.0;
		q.y += 0.24 * (q.x * q.x - 0.5);
		float cloud = max(0.0, 1.0 - dot(q, q));
		alpha *= cloud * cloud;
		tint = snow ? vec3(0.94, 0.99, 1.0) : vec3(0.65, 0.80, 0.93);
	} else if (impact < 0.0) {
		p.x *= 1.46 - UV.y * 0.82;
		alpha *= 1.0 - smoothstep(0.24, 1.0, dot(p, p));
		tint = mix(vec3(0.48, 0.74, 0.95), vec3(1.0), UV.y);
	} else if (snow) {
		// 细雪柔边，近处的晶片保留六个亮角和冷色轮廓。
		float r2 = dot(p, p);
		float arm = min(p.x, abs(0.5 * p.x - 0.866 * p.y));
		float crystal = 1.0 - smoothstep(0.08, 0.26, arm);
		float core = 1.0 - smoothstep(0.13, 0.57, r2);
		float shape = mix(1.0 - 0.36 * r2, max(core, crystal), UV2.x);
		alpha *= (1.0 - smoothstep(0.68, 1.0, r2)) * (0.32 + 0.68 * shape);
		tint = mix(vec3(0.40, 0.61, 0.81), vec3(1.0), max(core, crystal * 0.93));
	} else if (impact > 0.0) {
		vec2 d = vec2((p.x - 0.56) * (1.25 + 2.0 * impact), p.y);
		alpha *= 1.0 - smoothstep(0.18, 0.95, dot(d, d));
		tint = vec3(0.83, 0.95, 1.0);
	} else {
		alpha *= (1.0 - smoothstep(0.28, 1.0, p.x)) * UV.y;
		tint = mix(vec3(0.42, 0.64, 0.86), vec3(0.86, 0.95, 1.0), UV.y);
	}
	ALBEDO = tint * mix(vec3(1.0), vec3(0.56, 0.72, 0.93), night);
	ALPHA = alpha;
}
