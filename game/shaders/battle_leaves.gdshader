shader_type spatial;
render_mode cull_disabled, unshaded;
uniform vec2 wind;
uniform float night;
uniform bool maple = false;
varying flat float seed;

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	seed = fract(sin(dot(pos.xz, vec2(45.8, 9.21))) * 423.7);
	// 同株三片枫叶从树冠两侧与中央依次飘落。
	float lane = maple ? float(INSTANCE_ID % 3) : 0.0;
	float t = fract(TIME * (0.105 + 0.042 * seed) + seed + lane / 3.0);
	if (maple) {
		pos += INV_VIEW_MATRIX[0].xyz * ((lane - 1.0) * 0.58);
		seed = fract(seed + lane * 0.37);
	}
	float a = t * 12.0 + seed * 6.28;
	pos.xz += wind * t * 0.58 + vec2(sin(a),cos(a)) * 0.16;
	pos.y -= t * (maple ? 1.64 : 0.95);
	float fade = maple ? smoothstep(0.80, 0.97, t) : smoothstep(0.67, 0.9, t);
	VERTEX.xy *= smoothstep(0., 0.09, t) * (1. - fade);
	VERTEX.x *= maple ? 0.45 + 0.55 * abs(cos(2.0 * a)) : cos(2.0 * a);
	VERTEX.xy = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(pos,1.));
}

void fragment() {
	if (maple) {
		// 5×5 像素剪影，中央叶尖、两侧裂片和叶柄。
		vec2 cell = floor(UV * 5.0);
		float x = abs(cell.x - 2.0);
		if ((cell.y == 0.0 || cell.y == 4.0) && x > 0.0) { discard; }
		if ((cell.y == 1.0 && x == 1.0) || (cell.y == 3.0 && x == 2.0)) { discard; }
		ALBEDO = mix(vec3(0.83, 0.035, 0.008), vec3(1.0, 0.42, 0.025), seed);
		if (cell.y >= 3.0) { ALBEDO *= 0.68; }
	} else {
		if (abs(UV.x - 0.5) + abs(UV.y - 0.5) > 0.72) { discard; }
		ALBEDO = seed > 0.72 ? vec3(1.,0.56,0.56) : mix(vec3(0.45,0.63,0.12), vec3(0.95,0.58,0.15),seed);
	}
	ALBEDO *= mix(vec3(1.), vec3(0.18,0.24,0.34), night);
}
