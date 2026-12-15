#include "battle_sky.gdshaderinc"
uniform vec3 depth_offset;
varying vec3 roof_world;
uniform sampler2D facade : source_color, filter_nearest, repeat_disable;
uniform sampler2D normals : hint_normal, filter_nearest, repeat_disable;
uniform vec4 normal_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform bool lit;
uniform float snow_cover;

void vertex() {
	roof_world = billboard_world(MODEL_MATRIX[3].xyz - depth_offset, VERTEX.xy, INV_VIEW_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec4 pixel = texture(facade, UV) * COLOR;
	vec3 n = vec3(0.5, 0.5, 1.0);
	if (lit) {
		n = texture(normals, normal_rect.xy + UV * normal_rect.zw).rgb;
	}
	if (snow_cover > 0.0 && pixel.a > 0.0) {
		// 法线图的绿色通道标识朝上的瓦片、女儿墙和窗台。无图时只在上轮廓挂雪。
		float exposure = smoothstep(0.57, 0.82, n.g);
		if (!lit) {
			float above = texture(facade, UV - vec2(0.0, 0.022)).a;
			exposure = (1.0 - above) * (1.0 - smoothstep(0.42, 0.68, UV.y));
		}
		vec2 cell = floor(UV * 86.0);
		float fleck = fract(dot(fract(cell * vec2(0.1031, 0.1137)), cell.yx + 17.71));
		float cover = exposure * smoothstep(0.0, 0.32, snow_cover - 0.68 * fleck);
		float light = dot(pixel.rgb, vec3(0.28, 0.60, 0.12));
		vec3 frost = vec3(0.77, 0.89, 1.0) * (0.64 + 0.36 * light + 0.07 * fleck);
		pixel.rgb = mix(pixel.rgb, frost, cover);
	}
	pixel.rgb *= sky_shadow(roof_world);
	ALBEDO = lit ? pixel.rgb : vec3(0.0);
	EMISSION = lit ? vec3(0.0) : pixel.rgb;
	NORMAL_MAP = n;
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
	ALPHA = pixel.a;
#ifndef ROOF_FADE
	ALPHA_SCISSOR_THRESHOLD = 0.1;
#endif
}
