shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 ink : source_color;
uniform vec4 accent : source_color;

void fragment() {
	// 由下向上揭开节点原本的亮色底板，窄光带沿液面移动。
	float radius = distance(UV, vec2(0.5));
	float mask = 1.0 - smoothstep(0.485, 0.505, radius);
	float edge = mix(1.08, -0.08, progress) - UV.y;
	float rim = 1.0 - smoothstep(0.0, 0.07, abs(edge));
	vec3 tint = mix(ink.rgb, accent.rgb, rim);
	COLOR = vec4(tint, COLOR.a * mask * smoothstep(-0.035, 0.0, edge));
}
