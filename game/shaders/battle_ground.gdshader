shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D tiles : source_color, filter_nearest;
#include "battle_sky.gdshaderinc"
#include "terrain_corner.gdshaderinc"
uniform bool meadow = false;
uniform int drift = 0;
uniform bool blend_edges = false;
uniform sampler2D blend_cells : filter_nearest, repeat_disable;
uniform sampler2D blend_tiles : source_color, filter_nearest, repeat_disable;
uniform float snow_cover;
uniform sampler2D snow_cells : filter_linear, repeat_enable;
uniform sampler2D basins : filter_linear, repeat_enable;
varying vec2 ground_xz;
varying float ground_y;
varying float face_up;

float hash_cell(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float patches(vec2 p) {
	vec2 c = floor(p);
	vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash_cell(c), hash_cell(c+vec2(1,0)), f.x),
		mix(hash_cell(c+vec2(0,1)), hash_cell(c+vec2(1,1)), f.x), f.y);
}

float snow_field(vec2 p) {
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return textureLod(basins, (floor(p) + f + 0.5) / vec2(textureSize(basins, 0)), 0.0).r;
}

// 世界像素采样。大块明暗、破碎的泥土边缘和成簇野花共用同一坐标。
vec3 meadow_color(vec2 world) {
	vec2 px = floor(world * 32.0);
	vec2 p = px / 32.0;
	float grain = hash_cell(px);
	float field = patches(p * 0.82) * 0.66 + patches(p * 3.3) * 0.26 + grain * 0.08;
	float tone = floor(field * 8.) / 7.;
	vec3 grass = mix(vec3(0.18,0.39,0.21), vec3(0.78,0.83,0.33), tone);
	if (field < 0.24) {
		grass = mix(vec3(0.46,0.35,0.20), vec3(0.73,0.59,0.31), floor(grain*4.) / 4.);
	} else {
		vec2 tuft = floor(px / 5.);
		vec2 pos = mod(px,5.);
		float seed = hash_cell(tuft + 62.);
		if (seed > 0.74 && pos.x == 2. && pos.y >= 2.) {
			grass *= vec3(0.70,0.79,0.68);
		}
		if (seed > 0.90 && field > 0.48 && abs(pos.x-2.) + abs(pos.y-1.) <= 1.) {
			grass = seed > 0.96 ? vec3(1.,0.73,0.21) : vec3(1.,0.94,0.75);
		}
	}
	return grass;
}

void vertex() {
	face_up = NORMAL.y;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	ground_xz = world.xz;
	ground_y = world.y;
	vec2 offset = corner_offset(world.xz);
	VERTEX.xz += offset;
	bool outline = COLOR.a == 0.0;
	COLOR.a = 1.0;
	if (dot(offset, offset) > 0.0) {
		if (face_up < 0.1) {
			// 弧面法线在角平分线汇合，隐藏原来的直角竖描边。
			vec2 diagonal = sign(offset) * sign(dot(offset, NORMAL.xz));
			NORMAL.xz = normalize(mix(NORMAL.xz, diagonal, sqrt(clamp(abs(offset.x) / CORNER_INSET, 0.0, 1.0))));
			if (outline) { COLOR.a = 0.0; }
		} else if (outline) {
			// 两段描边的内端在角平分线上相接，凹岸不留缺口。
			vec2 delta = fract(world.xz / CORNER_STEP) - 0.5;
			if (length(delta) < 0.05) {
				float inset = sign(dot(delta, offset)) * length(delta) * 0.70710678;
				VERTEX.xz += sign(offset) * (CORNER_INSET + inset * CORNER_STEP) - offset - delta * CORNER_STEP;
			}
		}
	}
}

vec3 surface_color(vec3 base, int style) {
	if (style == 3) {
		return meadow_color(ground_xz);
	}
	if (style > 0) {
		vec2 pos = floor(ground_xz * 32.) / 32.;
		float bank = patches(pos * 1.45);
		float t = floor(bank * 6.) / 6.;
		if (style == 1) {
			float ripple = sin(pos.y * 26. + pos.x * 9. + bank * 8.);
			t += 0.13 * step(0.77,ripple);
			base *= mix(vec3(0.80,0.57,0.39),vec3(1.,0.91,0.74),t);
		} else {
			base *= mix(vec3(0.63,0.76,0.90),vec3(0.99,1.,1.),t);
		}
	}
	return base;
}

// b 为顶面世界高度 + 1，空格、水、楼梯和不同高度的地块不参与过渡。
vec4 blend_source(ivec2 cell) {
	if (any(lessThan(cell, ivec2(0))) || any(greaterThanEqual(cell, textureSize(blend_cells, 0)))) {
		return vec4(0.0);
	}
	vec4 source = texelFetch(blend_cells, cell, 0);
	return abs(source.b - (ground_y + 1.0)) < 0.001 ? source : vec4(0.0);
}

vec4 sample_top(vec4 source, vec2 local_uv, float weight) {
	if (source.b == 0.0 || weight <= 0.0) { return vec4(0.0); }
	// 沿接缝镜像延伸两侧纹理，向内避开素材自带的边框。
	vec2 uv = clamp(1.0 - abs(1.0 - abs(local_uv)), vec2(0.09), vec2(0.91));
	vec2 texel = source.a < 0.0 ? 0.5 + uv * 15.0 :
		vec2(16.0 + (uv.x - uv.y) * 16.0, 6.0 + (uv.x + uv.y) * 8.0);
	vec3 base = texelFetch(blend_tiles, ivec2(source.rg + texel), 0).rgb;
	return vec4(surface_color(base, int(source.a)), 1.0) * weight;
}

vec4 blend_top() {
	vec2 grid = ground_xz / 0.70710678;
	ivec2 cell = ivec2(floor(grid + 0.5));
	vec2 local = grid - vec2(cell);
	vec2 dist = 0.5 - abs(local);
	if (min(dist.x, dist.y) >= 0.25) { return vec4(0.0); }
	vec4 own = blend_source(cell);
	if (own.b == 0.0) { return vec4(0.0); }

	// 用固定世界像素扰动过渡带，两侧共享同一个权重场，镜头转动时保持稳定。
	vec2 p = floor(grid * 24.0);
	vec2 jitter = (vec2(patches(p * 0.19), patches(p * 0.19 + 47.0)) - 0.5) * 0.16;
	vec2 weight = 1.0 - smoothstep(vec2(-0.17), vec2(0.17), dist + sign(local) * jitter);
	ivec2 dx = ivec2(int(sign(local.x)), 0);
	ivec2 dy = ivec2(0, int(sign(local.y)));
	vec2 uv = local + 0.5;
	vec4 result = vec4(0.0);
	if (weight.x > 0.0) {
		result += sample_top(blend_source(cell + dx), uv - vec2(dx), weight.x * (1.0 - weight.y));
	}
	if (weight.y > 0.0) {
		result += sample_top(blend_source(cell + dy), uv - vec2(dy), weight.y * (1.0 - weight.x));
	}
	// 至少有一条共边才取斜角，避免隔着空格串色。
	if (result.a == 0.0) { return vec4(0.0); }
	if (weight.x * weight.y > 0.0) {
		result += sample_top(blend_source(cell + dx + dy), uv - vec2(dx + dy), weight.x * weight.y);
	}
	result += sample_top(own, uv, (1.0 - weight.x) * (1.0 - weight.y));
	return vec4(result.rgb / result.a, 1.0);
}

void fragment() {
	vec4 pixel = texture(tiles, UV);
	if (face_up > 0.9) {
		vec4 blended = blend_edges ? blend_top() : vec4(0.0);
		if (blended.a > 0.0) {
			pixel = blended;
		} else {
			pixel.rgb = surface_color(pixel.rgb, meadow ? 3 : drift);
		}
	}
	pixel *= COLOR;
	if (snow_cover > 0.0 && face_up > 0.9) {
		// 以世界坐标对齐格心，雪线不随镜头或天气重建漂移。
		vec2 grid = ground_xz / 0.70710678;
		ivec2 cell = ivec2(floor(grid + 0.5));
		vec2 surface = texelFetch(snow_cells, clamp(cell, ivec2(0), textureSize(snow_cells, 0) - 1), 0).rg;
		vec2 pos = floor(ground_xz * 32.0) / 32.0;
		float detail = snow_field(pos * 5.8);
		float bank = 0.72 * snow_field(pos * 1.3) + 0.28 * detail;
		vec2 local = grid - vec2(cell);
		float lee = surface.g * (1.0 - smoothstep(0.04, 0.25, dot(local, local)));
		float snow_line = (1.0 - bank) * (1.0 - 0.24 * lee);
		float cover = surface.r * smoothstep(0.0, 0.14, snow_cover - snow_line);
		float tone = floor((0.65 * bank + 0.35 * detail) * 7.0) / 7.0;
		vec3 frost = mix(vec3(0.47, 0.60, 0.74), vec3(0.90, 0.96, 1.0), tone);
		pixel.rgb = mix(pixel.rgb, frost * COLOR.rgb, cover);
	}
	ALBEDO = pixel.rgb * sky_shadow(vec3(ground_xz.x, ground_y, ground_xz.y));
	ALPHA = pixel.a;
	ALPHA_SCISSOR_THRESHOLD = 0.1;
}
