shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "battle_sky.gdshaderinc"
varying vec3 leaf_world;

uniform sampler2D leaves : source_color, filter_nearest, repeat_disable;
uniform vec2 wind;
uniform float snow_cover;
// 与 BattleEnvironment.TreeRig 同序，0 保留原有像素风动。
uniform int rig = 0;
uniform vec2 rest_size = vec2(1.0);
uniform vec3 plant_binding;

// 在等比例坐标内混合关节旋转前后的位置，权重为零时完全跟随父骨。
vec2 bend(vec2 p, float x, float y, float angle, float weight) {
	float dx = p.x - x;
	float dy = p.y - y;
	float ca = cos(angle);
	float sa = sin(angle);
	return vec2(p.x + weight * ((ca - 1.0) * dx - sa * dy),
	            p.y + weight * (sa * dx + (ca - 1.0) * dy));
}

// 以贴图内的根部为局部原点。靠近根部的一段权重为零，留住地面和水线。
vec2 plant_skin(vec2 uv, float aspect, int kind, float t, float power, float drift) {
	float x = (uv.x - plant_binding.x) * aspect;
	float y = uv.y;
	float root = plant_binding.y;
	float span = abs(x) / aspect;
	float h = (root - y) / root;
	float stem = smoothstep(0.10, 0.53, h);
	float tip = smoothstep(0.36, 0.85, h);
	float side = smoothstep(-0.14, 0.14, x);
	float edge = smoothstep(0.04, 0.37, span);
	float amount = plant_binding.z * power;
	float gust = amount * (0.76 * sin(t) + 0.24 * sin(1.82 * t)) + 0.36 * plant_binding.z * drift;
	float follow = amount * sin(t - 0.62 + 0.65 * side);
	vec2 p = vec2(x, y);
	if (kind == 14) {
		// 大龙舌兰：宽叶从叶心展开，外缘比直立叶慢半拍。
		float blade = smoothstep(0.08, 0.52, h);
		p = bend(p, 0.48 * x, 0.46, amount * sin(1.42 * t + 4.6 * x), edge * blade);
		p = bend(p, 0.0, root, mix(0.55 * gust, follow, edge), blade);
	} else if (kind == 15) {
		// 柱形仙人掌：侧臂以分叉点为轴，花冠只跟随顶端。
		p = bend(p, 0.72 * x, 0.58, 1.35 * follow, edge * stem);
		p = bend(p, 0.0, root, gust, stem);
	} else if (kind == 16) {
		// 球形仙人掌：球体稳固，只有顶花偏转。
		p = bend(p, 0.0, 0.39, 1.65 * follow, tip);
		p = bend(p, 0.0, root, 0.36 * gust, stem);
	} else if (kind == 17) {
		// 扁掌沿上下两级节片传递转动。
		p = bend(p, 0.54 * x, 0.48, 1.28 * follow, tip);
		p = bend(p, 0.0, root, gust, stem);
	} else if (kind == 18) {
		// 枯灌木：保留硬枝，外侧细梢错相。
		p = bend(p, 0.34 * x, 0.54, amount * sin(1.65 * t + 5.0 * x), tip * edge);
		p = bend(p, 0.0, root, 0.74 * gust, stem);
	} else if (kind == 19) {
		// 草束：每簇从各自的着地点起弯，叶尖滞后。
		p = bend(p, 0.75 * x, 0.43, amount * sin(1.36 * t - 0.84 + 3.1 * x), tip);
		p = bend(p, 0.70 * x, root, gust, stem);
	} else if (kind == 20) {
		// 圆草丛：只拨动外层叶片，积雪随草冠整体倾斜。
		p = bend(p, 0.0, 0.46, follow, edge * stem);
		p = bend(p, 0.0, root, gust, smoothstep(0.13, 0.67, h));
	} else if (kind == 21) {
		// 野花：花头绕花托轻点，花茎弯曲。
		p = bend(p, (side - 0.5) * 0.38 * aspect, 0.37, 0.85 * follow, tip);
		p = bend(p, 0.30 * x, root, gust, stem);
	} else if (kind == 22) {
		// 蘑菇：菌柄轻微倾斜，菌盖近似刚体。
		p = bend(p, 0.0, 0.52, 0.65 * follow, smoothstep(0.27, 0.52, h));
		p = bend(p, 0.0, root, gust, stem);
	} else if (kind == 23) {
		// 莲叶：相邻叶盘缓慢反向起伏。
		float ripple = amount * sin(0.78 * t + 2.5 * side);
		p = bend(p, 0.0, 0.51, ripple, stem);
		p = bend(p, 0.0, root, 0.60 * gust, stem);
	} else if (kind == 24) {
		// 荷花：花瓣在花托两侧轻微开合。
		p = bend(p, 0.0, 0.62, (2.0 * side - 1.0) * follow, stem * edge);
		p = bend(p, 0.0, root, gust, stem);
	} else if (kind == 25) {
		// 水草：两节沿水流方向依次弯曲。
		p = bend(p, 0.62 * x, 0.45, amount * sin(0.83 * t - 1.4 + 1.8 * x), tip);
		p = bend(p, 0.53 * x, root, amount * sin(0.83 * t), stem);
	}
	return vec2(p.x / aspect + plant_binding.x, p.y);
}

// 从末端向根部复合局部变换。权重取自静止姿态，避免弯曲时绑定点漂移。
vec2 skin(vec2 uv, float aspect, int kind, float t, float power, float drift) {
	if (kind >= 14) {
		return plant_skin(uv, aspect, kind, t, power, drift);
	}
	float x = (uv.x - 0.5) * aspect;
	float y = uv.y;
	vec2 p = vec2(x, y);
	float gust = power * (0.78 * sin(t) + 0.22 * sin(1.86 * t)) + 0.42 * drift;
	float delayed = power * sin(t - 0.55) + 0.35 * drift;
	float side = smoothstep(-0.13, 0.13, x);
	float spread = abs(uv.x - 0.5);
	float trunk = smoothstep(0.19, 0.68, 1.0 - y);
	float flex = 0.038;
	if (kind == 1) {
		// 秋枫左右侧枝在冠心交叠，枝梢滞后于主干。
		float branch = smoothstep(0.06, 0.40, spread) * smoothstep(0.28, 0.53, 1.0 - y);
		float arc = mix(sin(1.53 * t - 0.9), sin(1.53 * t + 0.5), side);
		p = bend(p, 0.0, 0.46, 0.065 * power * arc, branch);
		p = bend(p, 0.0, 0.60, 0.040 * delayed, smoothstep(0.40, 0.83, 1.0 - y));
	} else if (kind == 2) {
		// 柳条上、下两段依次摆动，避开中央树干与根部。
		float strand = smoothstep(0.025, 0.29, spread) * smoothstep(0.12, 0.27, 1.0 - y);
		float hinge = x * 0.82;
		float trail = power * sin(1.38 * t - 1.30 + 6.0 * x);
		p = bend(p, hinge, 0.47, -0.10 * trail, strand * smoothstep(0.43, 0.73, y));
		p = bend(p, hinge, 0.21, -0.075 * delayed, strand * smoothstep(0.18, 0.49, y));
	} else if (kind == 3) {
		// 棕榈扇形羽叶绕冠心旋转，外侧叶尖另有一次弯折。
		flex = 0.054;
		float fan = smoothstep(0.32, 0.62, 1.0 - y);
		float tip = smoothstep(0.17, 0.46, spread);
		float arc = power * mix(sin(1.7 * t - 0.8), sin(1.7 * t + 0.9), side);
		p = bend(p, (side - 0.5) * 0.42 * aspect, 0.25, 0.13 * arc, fan * tip);
		p = bend(p, 0.0, 0.27, 0.085 * delayed, fan);
	} else if (kind >= 4 && kind <= 6) {
		// 松树、蓝云杉、覆雪松。三层轮生枝从下往上错相，积雪压低枝尖活动幅度。
		float load = kind == 6 ? 0.38 : (kind == 5 ? 0.74 : 1.0);
		flex = 0.030 * load;
		float reach = smoothstep(0.025, mix(0.26, 0.43, y), spread);
		float lower = smoothstep(0.43, 0.65, y) * smoothstep(0.14, 0.31, 1.0 - y);
		float upper = smoothstep(0.56, 0.78, 1.0 - y);
		float middle = (1.0 - upper) * smoothstep(0.35, 0.57, 1.0 - y);
		float beat = (kind == 5 ? 1.12 : 1.35) * t + 0.55 * side;
		float angle = 0.057 * load * power;
		p = bend(p, 0.0, 0.54, angle * sin(beat), reach * lower);
		p = bend(p, 0.0, 0.34, angle * sin(beat - 0.52), reach * middle);
		p = bend(p, 0.0, 0.19, angle * sin(beat - 1.04), reach * upper);
		p = bend(p, 0.0, 0.48, 0.052 * load * delayed, upper);
	} else if (kind == 7) {
		// 樱花的左右花簇沿分叉枝轻颤，外梢延迟响应。
		float cluster = smoothstep(0.04, 0.33, spread) * smoothstep(0.30, 0.53, 1.0 - y);
		float bloom = power * sin(1.84 * t + 2.1 * side - 1.35);
		p = bend(p, (side - 0.5) * 0.39 * aspect, 0.37, 0.080 * bloom, cluster);
		p = bend(p, 0.0, 0.57, 0.048 * delayed, smoothstep(0.41, 0.79, 1.0 - y));
	} else if (kind == 8) {
		// 榕树粗干、低分叉，宽冠两端缓慢起伏，板根不动。
		flex = 0.014;
		float fan = smoothstep(0.04, 0.42, spread) * smoothstep(0.26, 0.49, 1.0 - y);
		float arc = power * sin(0.83 * t + 1.7 * side - 0.9);
		p = bend(p, (side - 0.5) * 0.20 * aspect, 0.50, 0.072 * arc, fan);
		p = bend(p, 0.0, 0.63, 0.028 * delayed, smoothstep(0.38, 0.70, 1.0 - y));
	} else if (kind == 9) {
		// 白桦主干较柔，细长树形的上段弯曲幅度更大。
		flex = 0.044;
		float slender = smoothstep(0.0, 0.50, 1.0 - aspect);
		float fringe = smoothstep(0.06, 0.36, spread) * smoothstep(0.28, 0.50, 1.0 - y);
		p = bend(p, 0.0, 0.30, 0.064 * power * sin(1.6 * t + side), fringe);
		p = bend(p, 0.0, 0.55, (0.048 + 0.026 * slender) * delayed, smoothstep(0.43, 0.81, 1.0 - y));
	} else if (kind == 10) {
		// 苹果树的下层结果枝有滞后，冠顶保持紧凑。
		flex = 0.026;
		float fruit = smoothstep(0.05, 0.36, spread) * smoothstep(0.18, 0.45, y) * smoothstep(0.28, 0.43, 1.0 - y);
		p = bend(p, 0.0, 0.36, 0.075 * power * sin(1.13 * t - 1.1 + side), fruit);
		p = bend(p, 0.0, 0.61, 0.032 * delayed, smoothstep(0.35, 0.70, 1.0 - y));
	} else if (kind == 11) {
		// 阔叶树由短主干托起圆冠，侧枝与冠顶分别响应。
		float rim = smoothstep(0.09, 0.42, spread) * smoothstep(0.32, 0.55, 1.0 - y);
		p = bend(p, 0.0, 0.39, 0.070 * power * sin(1.4 * t + 1.6 * side), rim);
		p = bend(p, 0.0, 0.55, 0.045 * delayed, smoothstep(0.47, 0.86, 1.0 - y));
	} else if (kind == 12) {
		// 枯木主干近乎刚性，只有上部细枝随阵风轻摆。
		flex = 0.005;
		float twig = smoothstep(0.46, 0.84, 1.0 - y);
		p = bend(p, (side - 0.5) * 0.26 * aspect, 0.43, 0.021 * delayed, twig);
	} else if (kind == 13) {
		// 小龙舌兰的叶丛从同一基座放射展开，中心直叶较硬，外叶末端滞后。
		flex = 0.0;
		float base_x = (plant_binding.x - 0.5) * aspect;
		float reach = abs(x - base_x);
		float blade = smoothstep(0.25, 0.55, 1.0 - y);
		float outer = smoothstep(0.06, 0.34, reach);
		float wave = power * sin(1.68 * t - 0.85 + 5.2 * x);
		p = bend(p, mix(base_x, x, 0.46), 0.44, 0.072 * wave, blade * outer);
		p = bend(p, base_x, plant_binding.y, plant_binding.z * mix(0.60 * gust, delayed, outer), blade);
	}
	p = bend(p, 0.0, 0.84, flex * gust, trunk);
	return vec2(p.x / aspect + 0.5, p.y);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	if (rig != 0) {
		float phase = dot(origin.xz, vec2(1.2, 0.72));
		// 移动脉冲可叠加阵风，限制关节极角以免网格翻折。
		vec2 breeze = wind * (1.25 / max(1.25, length(wind)));
		float drift = dot(breeze, INV_VIEW_MATRIX[0].xz);
		vec2 moved = skin(UV, rest_size.x / rest_size.y, rig, TIME * 1.7 - phase, length(breeze), drift);
		if (rig == 19 || rig == 20) {
			// 脚下叶片向两侧分开，偏离脚心的草顺着远离角色的方向倾倒。
			float blade = smoothstep(0.0, 0.72, plant_binding.y - UV.y);
			float bend = INSTANCE_CUSTOM.z * (rig == 19 ? 1.0 : 0.65);
			float away = dot(INSTANCE_CUSTOM.xy, INV_VIEW_MATRIX[0].xz);
			moved.x += blade * (0.21 * away + 0.44 * bend * (UV.x - plant_binding.x));
			moved.y += blade * 0.23 * bend;
		}
		VERTEX.xy += (moved - UV) * rest_size * vec2(1.0, -1.0);
	}
	leaf_world = billboard_world(origin, VERTEX.xy, INV_VIEW_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(origin, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

vec2 pixel_wind(vec2 uv, float phase, float drift) {
	float sway = sin(TIME * 1.7 - phase) + 0.32 * sin(TIME * 3.9 + phase + uv.y * 17.0);
	float tip = smoothstep(0.22, 0.9, 1.0 - uv.y);
	vec2 size = vec2(textureSize(leaves, 0));
	vec2 offset = vec2(tip * (drift + length(wind) * sway) * 1.45, 0.0);
	// 相邻叶簇错相颤动，树冠下缘衰减到零，静风时停止。
	vec2 p = uv * size;
	float flutter = min(length(wind), 1.25) * smoothstep(0.30, 0.68, 1.0 - uv.y);
	offset += flutter * vec2(
		0.65 * sin(TIME * 6.2 + phase + p.x * 0.38 + p.y * 0.21),
		0.58 * sin(TIME * 5.1 - phase - p.x * 0.25 + p.y * 0.43));
	return uv - offset / size;
}

void fragment() {
	vec2 uv = UV;
	if (rig == 0) {
		uv = pixel_wind(uv, dot(NODE_POSITION_WORLD.xz, vec2(1.2, 0.72)), dot(wind, INV_VIEW_MATRIX[0].xz));
	}
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) { discard; }
	vec4 pixel = texture(leaves, uv) * COLOR;
	// 仅在树冠原有的受光叶簇挂雪，保留树干、深色轮廓和原生雪松。
	if (snow_cover > 0.0 && rig <= 12 && rig != 6) {
		float light = dot(pixel.rgb, vec3(0.28, 0.60, 0.12));
		float crown = 1.0 - smoothstep(0.35, 0.82, uv.y);
		float frost = smoothstep(0.95, 1.20, light + 0.72 * snow_cover) * crown;
		pixel.rgb = mix(pixel.rgb, vec3(0.76, 0.88, 1.0) * (0.60 + 0.42 * light), frost * snow_cover);
	}
	ALBEDO = pixel.rgb * sky_shadow(leaf_world);
	ALPHA = pixel.a;
	ALPHA_SCISSOR_THRESHOLD = 0.1;
}
