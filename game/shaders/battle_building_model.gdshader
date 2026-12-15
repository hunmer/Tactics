shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "battle_sky.gdshaderinc"

uniform sampler2D facade : source_color, filter_nearest, repeat_enable;
uniform vec2 pixel_grid;
uniform bool shingles;
uniform bool panel;
uniform bool edge;
uniform bool roof;
uniform bool window_pane;
uniform float night;
uniform float snow_cover;
uniform float opacity = 1.0;
uniform int cutaway_count = 0;
uniform vec4 cutaways[8];
varying vec3 world_position;
varying float up;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = (MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	// 同一屏幕像素贯穿所有表面，避免多层透明屋瓦叠加后仍遮住单位。
	if (opacity < 1.0) {
		float noise = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		float coverage = opacity;
		if (cutaway_count > 0) {
			coverage = 1.0;
			for (int i = 0; i < cutaway_count; i++) {
				vec4 hole = cutaways[i];
				float d = length((SCREEN_UV - hole.xy) / hole.zw);
				coverage = min(coverage, mix(opacity, 1.0, smoothstep(0.87, 1.36, d)));
			}
		}
		if (noise >= coverage) { discard; }
	}
	// 像素格固定在各个面的 UV 上，旋转或缩放镜头时纹理跟随建筑。
	vec2 cell_uv = floor(UV * pixel_grid);
	vec2 uv = (cell_uv + 0.5) / pixel_grid;
	if (shingles) {
		// 将原画六行瓦的亮面分别贴到七排实体瓦，避免把暗缝画在瓦面中央。
		float row = mod(floor(cell_uv.y / 6.0), 6.0);
		uv.y = (row + 0.21 + mod(cell_uv.y, 6.0) * 0.107) / 6.0;
	}
	vec3 paint = texture(facade, uv).rgb * COLOR.rgb;
	if (shingles) {
		paint *= 1.07;
		if (cell_uv.x == 0.0 || cell_uv.x >= pixel_grid.x - 1.0) {
			paint *= 0.4;
		}
	} else if (edge) {
		paint *= 0.55;
	} else if (panel) {
		vec2 border = min(cell_uv, pixel_grid - 1.0 - cell_uv);
		paint *= min(border.x, border.y) < 1.0 ? 0.42 : 1.08;
	}
	if (roof && snow_cover > 0.0) {
		vec2 cell = floor(world_position.xz * 48.0);
		float fleck = fract(dot(fract(cell * vec2(0.1031, 0.1137)), cell.yx + 17.71));
		float cover = smoothstep(0.2, 0.7, up) * smoothstep(0.0, 0.32, snow_cover - 0.68 * fleck);
		paint = mix(paint, vec3(0.77, 0.89, 1.0) * (0.68 + 0.32 * paint.r + 0.07 * fleck), cover);
	}
	ALBEDO = paint * sky_shadow(world_position);
	ROUGHNESS = 1.0;
	if (window_pane) {
		EMISSION = vec3(1.0, 0.62, 0.25) * smoothstep(0.12, 0.8, night) * smoothstep(0.06, 0.55, paint.r);
	}
}
