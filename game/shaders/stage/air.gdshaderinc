// 坐标跟随 16:9 空景。预乘透明度允许在同一层叠加散射雾和发光粒子。
const vec2 ASPECT = vec2(1.777778, 1.0);

float seed_at(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float air_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 k = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(seed_at(cell), seed_at(cell + vec2(1, 0)), k.x),
		mix(seed_at(cell + vec2(0, 1)), seed_at(cell + 1.0), k.x), k.y);
}

float soft_spot(vec2 offset, vec2 size) {
	vec2 d = offset / size;
	return exp(-dot(d, d));
}

// 粒子随整片气流平移，在各自的格内摇摆，避免跨格时跳动。
float drift(vec2 uv, float t, vec2 velocity, float density, vec2 radius) {
	vec2 grid = (uv * ASPECT - velocity * t) * density;
	vec2 id = floor(grid);
	float seed = seed_at(id);
	vec2 center = vec2(seed, seed_at(id + 17.2)) * 0.54 + 0.23;
	center += 0.12 * sin(vec2(1.8, 1.25) * t + seed * vec2(51.0, 36.0));
	float d = length((fract(grid) - center) / (radius * density * (0.65 + seed * 0.7)));
	return (1.0 - smoothstep(0.18, 1.0, d)) * (0.7 + 0.3 * sin(seed * 91.0 + t * 2.3));
}

float mist(vec2 uv, float t, float altitude, float spread) {
	vec2 p = uv * vec2(5.0, 18.0) - vec2(t * 0.39, 0.0);
	float cloud = air_noise(p) * 0.68 + air_noise(p * 2.1 + vec2(t * 0.23, t * 0.17)) * 0.32;
	float height = uv.y - altitude + 0.026 * sin(uv.x * 10.0 - t * 1.3);
	return smoothstep(0.23, 0.85, cloud) * (1.0 - smoothstep(0.0, spread, abs(height)));
}
