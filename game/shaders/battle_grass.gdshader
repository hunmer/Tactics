shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "battle_sky.gdshaderinc"
varying flat vec3 daylight;
uniform vec2 wind;
uniform vec3 pulse;
uniform float snow_cover;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	daylight = sky_shadow(base);
	float phase = dot(base.xz, vec2(1.8, 0.85));
	float gust = 0.6 + 0.42 * sin(TIME * 2.4 - phase) + 0.2 * sin(TIME * 4.0 - phase * 3.1);
	VERTEX.y = (1.0 - UV.y) * (0.14 + 0.055 * sin(phase * 8.0));
	VERTEX.x += dot(wind, INV_VIEW_MATRIX[0].xz) * gust * VERTEX.y * 0.5;
	float bend = INSTANCE_CUSTOM.z;
	float away = dot(INSTANCE_CUSTOM.xy, INV_VIEW_MATRIX[0].xz);
	VERTEX.x += (away * 0.78 + (UV.x - 0.5) * bend * 0.85) * VERTEX.y;
	vec2 radial = base.xz - pulse.xy;
	float ring = pulse.z * (1.0 - smoothstep(0.0, 0.52, abs(length(radial) - 2.4 * (1.0 - pulse.z))));
	VERTEX.x += sign(dot(radial, INV_VIEW_MATRIX[0].xz)) * ring * VERTEX.y;
	VERTEX.y *= 1.0 - (bend + ring - max(bend, 0.0) * ring) * 0.52;
	VERTEX.y *= 1.0 - snow_cover * 0.45;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], vec4(0.,1.,0.,0.), INV_VIEW_MATRIX[2], vec4(base, 1.0));
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec2 p = floor(UV * vec2(8., 6.));
	// 三片不同高度的折线叶，底边留出负空间。
	bool left = p.y >= 2. && p.x == 1. + floor((p.y - 2.) * 0.55);
	bool middle = p.x == 4. - step(3., p.y);
	bool right = p.y >= 1. && p.x == 7. - floor(p.y * 0.6);
	if (!left && !middle && !right && !(p.y == 5. && p.x == 4.)) { discard; }
	ALBEDO = mix(vec3(0.55,0.72,0.21), vec3(0.23,0.43,0.09), p.y / 5.0);
	ALBEDO = mix(ALBEDO, vec3(0.78, 0.87, 0.98), smoothstep(0.28, 1.0, snow_cover) * (1.0 - p.y * 0.08));
	ALBEDO *= daylight;
}
