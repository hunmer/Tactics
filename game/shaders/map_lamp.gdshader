shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;
uniform int style;
uniform vec2 wind;
uniform float night;
uniform float lamp_time;
uniform float damping;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = floor(UV * 64.0) + 0.5;
	vec4 tex = texture(sheet, vec2((float(style) * 64.0 + p.x) / 640.0, p.y / 64.0));
	float phase = dot(NODE_POSITION_WORLD.xz, vec2(3.7, 9.2));
	float t = floor(lamp_time * 14.0) / 14.0;
	float pulse = sin(t * (1.7 + float(style) * 0.21) + phase);
	float flutter = sin(t * 12.0 + phase) * 0.6 + sin(t * 19.0 - phase) * 0.4;
	float x = p.x - 32.0;
	if (style == 1 || style >= 6) {
		// 从烛芯、杯沿或火盆上沿生长，保留底座和金属边框。
		bool tiny = style == 1;
		bool blue = style == 6;
		bool green = style == 8;
		bool beacon = style == 9;
		float base = tiny ? 24.0 : (blue ? 28.0 : (green ? 28.0 : (beacon ? 16.0 : 22.0)));
		float height = tiny ? 6.5 : (green ? 17.0 : (blue ? 15.5 : 13.5));
		float width = tiny ? 2.6 : (green ? 5.1 : (blue ? 5.8 : (beacon ? 5.2 : 7.1)));
		height *= 1.0 - damping;
		width *= 1.0 - 0.36 * damping;
		float y = base - p.y;
		bool fire = blue ? tex.b > tex.r * 1.6 : (green ? tex.g > tex.r * 1.6 : tex.r > tex.b * 2.0);
		if (y > 0.0 && (y > 5.0 || fire || tex.a < 0.1)) {
			tex.a = 0.0;
			float h = y / (height * (1.0 + 0.12 * pulse + 0.12 * flutter));
			float drift = clamp(dot(wind, INV_VIEW_MATRIX[0].xz), -3.2, 3.2);
			float sway = sin(t * (green ? 4.0 : 8.0) + phase - h * 4.0);
			float bend = h * (drift * 0.44 + sway * (blue ? 0.65 : 0.34));
			float u = x / width - bend;
			float edge = abs(u) + pow(h, 1.55) - 0.17 * sin(h * 5.5);
			if (!tiny) {
				// 两侧的焰舌独立升降，中心保留明亮焰心。
				float side = abs(abs(u) - 0.68) * 2.7 + h * 1.65 + 0.19 * sin(t * 10.0 + x + phase);
				edge = min(edge, side + 0.18);
			}
			if (edge < 1.0) {
				vec3 rim = blue ? vec3(0.03,0.18,0.94) : (green ? vec3(0.04,0.68,0.21) : vec3(1.0,0.29,0.045));
				vec3 body = blue ? vec3(0.10,0.73,1.0) : (green ? vec3(0.22,1.0,0.44) : vec3(1.0,0.68,0.09));
				vec3 core = blue || green ? vec3(0.78,1.0,1.0) : vec3(1.0,0.96,0.57);
				tex.rgb = edge > 0.78 ? rim : (edge + h * 0.38 < 0.51 ? core : body);
				tex.a = 1.0;
			}
		}
		if (beacon && abs(x) < 2.5 && abs(p.y - 28.0) < 3.0) {
			tex.rgb *= 1.0 + 0.45 * pulse;
		}
	} else if (style == 3) {
		float band = fract(t * 0.46 + phase + (p.y + x * 0.45) / 32.0);
		if (tex.b > tex.r * 1.3) {
			tex.rgb *= 0.91 + 0.18 * pulse;
			tex.rgb += vec3(0.56,0.86,1.0) * (1.0 - smoothstep(0.0,0.095,abs(band - 0.5)));
		}
	} else {
		// 油灯的灯芯、纸灯笼的透光面、街灯的玻璃分别调制。
		vec2 center = style == 2 ? vec2(31.5,38.0) : (style == 4 ? vec2(34.0,24.0) : vec2(32.0,22.0));
		vec2 q = p - center;
		float wick = style == 2 ? flutter : (style == 4 ? pulse : pulse * 0.5 + flutter * 0.25);
		float d = length((q - vec2(wick,0.0)) / vec2(1.0,1.45));
		if (tex.r > 0.45 && d < (style == 4 ? 6.0 : 4.0)) {
			tex.rgb *= 0.9 + 0.24 * wick;
			tex.rgb += vec3(1.0,0.76,0.29) * max(0.0, 1.0 - d / (2.4 + wick));
		}
	}
	ALBEDO = tex.rgb * COLOR.rgb * mix(1.0, 0.78 + 0.22 * max(tex.r, max(tex.g,tex.b)), night);
	ALPHA = tex.a * COLOR.a;
	ALPHA_SCISSOR_THRESHOLD = 0.1;
}
