shader_type spatial;
render_mode cull_disabled, specular_disabled, depth_prepass_alpha;

uniform sampler2D albedo : source_color, filter_nearest, repeat_disable;
uniform sampler2D normals : hint_normal, filter_nearest, repeat_disable;
uniform bool flipped = false;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	// Sprite3D 翻转 UV 时，法线的水平分量也要反向。
	TANGENT = vec3(flipped ? -1.0 : 1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 pixel = texture(albedo, UV) * COLOR;
	ALBEDO = pixel.rgb;
	ALPHA = pixel.a;
	NORMAL_MAP = texture(normals, UV).rgb;
}
