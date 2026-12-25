shader_type canvas_item;
render_mode unshaded;

uniform float cover : hint_range(0.0, 1.0);
uniform int style;
uniform bool opening;

void fragment() {
	float alpha = cover;
	if (style == 0) {
		vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
		float radius = length((UV - 0.5) * aspect) / length(0.5 * aspect);
		float edge = mix(1.025, -0.025, cover);
		alpha = smoothstep(edge - 0.02, edge + 0.02, radius);
	} else if (style == 1) {
		float band = floor(UV.y * 14.0);
		float delay = 0.15 * (0.5 + 0.5 * sin(band * 2.4));
		float x = opening ? 1.0 - UV.x : UV.x;
		float edge = cover * 1.18 - delay - 0.015;
		alpha = 1.0 - smoothstep(edge - 0.012, edge + 0.012, x);
	}
	COLOR = vec4(0.035, 0.032, 0.055, alpha);
}
