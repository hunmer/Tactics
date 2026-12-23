shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform float fade_amount = 0.0;
void fragment() {
	vec4 source = texture(screen_texture, SCREEN_UV);
	float grey = dot(source.rgb, vec3(0.299, 0.587, 0.114));
	vec3 faded = mix(source.rgb, vec3(grey) * 0.55, fade_amount);
	COLOR = vec4(faded, fade_amount);
}
