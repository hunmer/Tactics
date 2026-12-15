#include "battle_sky.gdshaderinc"
uniform vec3 depth_offset;
varying vec3 roof_world;
uniform sampler2D facade : source_color, filter_nearest, repeat_disable;
uniform sampler2D normals : hint_normal, filter_nearest, repeat_disable;
uniform vec4 normal_rect = vec4(0.0, 0.0, 1.0, 1.0);
// 数据纹理按线性数值读取。空矩形表示原四向素材，不启用附加材质。
uniform sampler2D relief_map : filter_linear, repeat_disable;
uniform vec4 relief_rect = vec4(0.0);
uniform float night = 0.0;
varying flat vec2 relief_slope;
uniform bool lit;
uniform float snow_cover;

void vertex() {
	roof_world = billboard_world(MODEL_MATRIX[3].xyz - depth_offset, VERTEX.xy, INV_VIEW_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	relief_slope = vec2(0.0);
	if (PROJECTION_MATRIX[3].w == 0.0) {
		// 防穿地的前移量只影响深度测试，投影尺寸和位置仍按未前移的立面计算。
		vec3 base = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz - depth_offset, 1.0)).xyz;
		if (base.z < -0.01) {
			float scale = MODELVIEW_MATRIX[3].z / base.z;
			VERTEX.xy *= scale;
			MODELVIEW_MATRIX[3] = vec4(base.xy * scale, MODELVIEW_MATRIX[3].zw);
			relief_slope = clamp(vec2(-base.x, base.y) / -base.z, vec2(-0.5), vec2(0.5)) * 0.115;
		}
	}
}

void fragment() {
	vec2 uv = UV;
	vec4 pixel = texture(facade, uv) * COLOR;
	float glow = 0.0;
	if (relief_rect.z > 0.0 && pixel.a > 0.0) {
		vec3 surface = texture(relief_map, relief_rect.xy + uv * relief_rect.zw).rgb;
		if (dot(relief_slope, relief_slope) > 0.0) {
			vec2 shifted = clamp(uv + relief_slope * (surface.r - 128.0 / 255.0), vec2(0.002), vec2(0.998));
			vec4 sample_color = texture(facade, shifted);
			// 只移动内部纹理，透明轮廓与遮挡检测仍逐像素一致。
			if (sample_color.a > 0.5) {
				pixel.rgb = sample_color.rgb * COLOR.rgb;
				uv = shifted;
				surface = texture(relief_map, relief_rect.xy + uv * relief_rect.zw).rgb;
			}
		}
		pixel.rgb *= surface.g;
		glow = surface.b * smoothstep(0.05, 0.8, night);
	}
	vec3 n = vec3(0.5, 0.5, 1.0);
	if (lit) {
		n = texture(normals, normal_rect.xy + uv * normal_rect.zw).rgb;
	}
	if (snow_cover > 0.0 && pixel.a > 0.0) {
		// 法线图的绿色通道标识朝上的瓦片、女儿墙和窗台。无图时只在上轮廓挂雪。
		float exposure = smoothstep(0.57, 0.82, n.g);
		if (!lit) {
			float above = texture(facade, UV - vec2(0.0, 0.022)).a;
			exposure = (1.0 - above) * (1.0 - smoothstep(0.42, 0.68, UV.y));
		}
		vec2 cell = floor(uv * 86.0);
		float fleck = fract(dot(fract(cell * vec2(0.1031, 0.1137)), cell.yx + 17.71));
		float cover = exposure * smoothstep(0.0, 0.32, snow_cover - 0.68 * fleck);
		float light = dot(pixel.rgb, vec3(0.28, 0.60, 0.12));
		vec3 frost = vec3(0.77, 0.89, 1.0) * (0.64 + 0.36 * light + 0.07 * fleck);
		pixel.rgb = mix(pixel.rgb, frost, cover);
	}
	pixel.rgb *= sky_shadow(roof_world);
	ALBEDO = lit ? pixel.rgb : vec3(0.0);
	EMISSION = (lit ? vec3(0.0) : pixel.rgb) + vec3(1.0, 0.62, 0.25) * glow;
	NORMAL_MAP = n;
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
	ALPHA = pixel.a;
#ifndef ROOF_FADE
	ALPHA_SCISSOR_THRESHOLD = 0.1;
#endif
}
