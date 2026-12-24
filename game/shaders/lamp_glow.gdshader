shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color;
uniform float energy;
uniform int style;
uniform float radius;
uniform vec2 center;
uniform float lamp_time;
uniform vec2 wind;
uniform float damping;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	// 对齐图集中的发光点，向镜头略微前移，避免与灯体争深度。
	VERTEX.xy += center;
	VERTEX.y -= damping * (style == 1 ? 0.075 : 0.15);
	VERTEX.z += 0.03;
}

void fragment() {
	if (energy <= 0.0) { discard; }
	vec2 p = (UV - 0.5) * vec2(80.0,-80.0);
	float phase = dot(NODE_POSITION_WORLD.xz, vec2(3.7,9.2));
	float t = lamp_time;
	vec2 breeze = vec2(dot(wind, INV_VIEW_MATRIX[0].xz), dot(wind, INV_VIEW_MATRIX[1].xz));
	float gale = smoothstep(0.8, 3.0, length(wind));
	bool ice = style == 3;
	bool magic = style == 6 || style == 8;
	bool closed = style == 2 || style == 4 || style == 5;
	float pulse = sin(t * (1.7 + float(style) * 0.21) + phase);
	float flicker = ice || closed ? 0.0 : sin(t * 12.0 + phase) * 0.08;
	float size = radius * (1.0 + 0.18 * pulse + flicker) * (1.0 - damping * 0.44);
	float glow = pow(max(0.0, 1.0 - length(p) / size), 2.5) * (0.82 + 0.24 * pulse + flicker);
	float sparks = 0.0;
	int count = ice ? 5 : (closed || style == 1 ? 3 : (style == 7 ? 10 : 7));
	for (int i = 0; i < count; i++) {
		float seed = float(i) * 17.13 + phase;
		float age = fract(t * (magic || ice || closed ? 0.39 : 0.77) * (1.0 + 0.22 * sin(seed)) + float(i) / float(count) + phase);
		float x = sin(seed) * (3.0 + age * 9.0) + age * sin(t * 3.0 + seed) * 3.0;
		float y = age * (24.0 + 6.0 * cos(seed));
		if (ice || closed) {
			x = (sin(seed) < 0.0 ? -1.0 : 1.0) * (8.0 + 4.0 * sin(seed + t * 2.0));
			y = (age - 0.38) * 26.0;
		} else if (magic) {
			x = sin(seed + age * (style == 6 ? 5.0 : -7.0)) * (5.0 + age * 7.0);
		} else if (style == 1) {
			x *= 0.53;
			y *= 0.65;
		}
		// 风投影到镜头平面，沿风向加速；越接近边缘越淡。
		float drag = ice || closed ? 0.55 : (magic ? 0.8 : 1.0);
		vec2 offset = breeze * (34.0 / (1.0 + length(wind))) * age * drag;
		x += offset.x * (1.0 + 0.32 * sin(seed));
		y = y * (1.0 - 0.52 * gale * drag - 0.44 * damping) + offset.y;
		vec2 q = abs(floor(p) - floor(vec2(x,y)));
		float fade = sin(age * 3.14159) * (1.0 - smoothstep(32.0,39.0,max(abs(x),abs(y)))) * (1.0 - damping);
		float point = max(q.x,q.y) < 0.5 ? 1.0 : 0.0;
		if (ice || style == 9) {
			point += q.x + q.y < 1.5 ? 0.65 * pow(fade, 6.0) : 0.0;
		}
		sparks += fade * (point + 0.23 * max(0.0,1.0-length(q)/2.6));
	}
	ALBEDO = tint.rgb * glow * min(energy,3.2) * 0.29 + mix(tint.rgb,vec3(1.0),0.34) * sparks * min(energy,1.0);
	ALPHA = 1.0;
}
