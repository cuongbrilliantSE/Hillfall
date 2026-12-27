// Dữ liệu mặt đất và cách chia cỏ, đất trọc, đá: mặt đất và bụi cỏ cùng dùng để khớp nhau.

uniform sampler2D heights : filter_nearest, repeat_disable;
// Độ cao lúc đầu trận.
uniform sampler2D old_heights : filter_nearest, repeat_disable;
uniform sampler2D looseness : filter_linear, repeat_disable;
// Kênh đỏ: 1 ở giữa đường mòn; kênh xanh lá: 1 ở sân làng; 0 ở ngoài.
uniform sampler2D paths : filter_linear, repeat_disable;
// Mỗi điểm ảnh ứng với FOREST_STEP mét. Kênh đỏ: tán rừng che kín tới đâu; kênh xanh lá: 1 ở bãi quanh máy.
uniform sampler2D forest : filter_linear, repeat_disable;
// Nhiễu ở kênh đỏ.
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float grass_until_deg;
uniform float rock_from_deg;
// Nhiễu loang rộng, vừa, nhỏ xê dịch độ dốc thêm mấy độ.
uniform vec3 rock_noise;

// Bề rộng một lần lặp của nhiễu là 1 / WIDE, 1 / MIDDLE mét.
const float WIDE = 0.006;
const float MIDDLE = 0.05;
const float FOREST_STEP = 4.0;

// Ngoài mép lấy giá trị ở mép, giống TerrainField.height_at.
float height_of(ivec2 p) {
	return texelFetch(heights, clamp(p, ivec2(0), textureSize(heights, 0) - 1), 0).r;
}

// Chỗ của điểm (x, z) trên các ảnh có một điểm ảnh mỗi điểm lưới.
vec2 grid_uv(vec2 at) {
	return (at + 0.5) / vec2(textureSize(paths, 0));
}

vec2 forest_at(vec2 at) {
	return textureLod(forest, (at / FOREST_STEP + 0.5) / vec2(textureSize(forest, 0)), 0.0).rg;
}

// 1 là đất trọc, chỗ mảng loang và mô đất cùng trũng.
float bareness(float wide, float middle, float fine) {
	return smoothstep(0.05, 0.22, -wide - middle * 0.8 - fine * 0.25 - 0.02);
}

// 1 là đá lộ ra, theo độ dốc có xê dịch cho mép lởm chởm.
float stoniness(float slope_deg, float wide, float middle, float fine) {
	return smoothstep(grass_until_deg, rock_from_deg, slope_deg + dot(rock_noise, vec3(wide, middle, fine)));
}

// Đất ở `at` đã bị đào, đắp hay trượt mấy mét so với đầu trận. Đất chỉ long ra mà nằm yên thì là 0.
float moved_at(vec2 at) {
	ivec2 cell = ivec2(floor(at));
	vec2 part = fract(at);
	ivec2 last = textureSize(heights, 0) - 1;
	vec4 change;
	for (int i = 0; i < 4; i++) {
		ivec2 p = clamp(cell + ivec2(i & 1, i >> 1), ivec2(0), last);
		change[i] = abs(texelFetch(heights, p, 0).r - texelFetch(old_heights, p, 0).r);
	}
	return mix(mix(change.x, change.y, part.x), mix(change.z, change.w, part.x), part.y);
}

// 1 là đất mới lộ ra. Chỉ đất đã tơi và đã dời chỗ mới lộ; cỏ còn nguyên ở chỗ bị rung hay lún nhẹ.
float freshness(vec2 at, float noise) {
	if (textureLod(looseness, grid_uv(at), 0.0).r < 0.3) {
		return 0.0;
	}
	// Giữa lòng hố và vành có một vòng cao đúng bằng lúc đầu, nên xét cả hai bên.
	float moved = max(moved_at(at), max(moved_at(at + 0.9), moved_at(at - 0.9)));
	return smoothstep(0.12, 0.42, moved + noise);
}

// Cây cỏ mọc sát đất ở `at` còn được mấy phần: mất trên đường mòn, sân làng, đá, đất trọc, đất tơi.
float growth(vec2 at, vec2 slope, float wide, float middle) {
	vec2 worn = textureLod(paths, grid_uv(at), 0.0).rg;
	float gone = max(freshness(at, 0.0) * 1.6, max(worn.r, worn.g) * 1.6);
	gone = max(gone, max(stoniness(degrees(atan(length(slope))), wide, middle, 0.0) * 1.5, bareness(wide, middle, 0.0) * 0.8));
	return clamp(1.0 - gone, 0.0, 1.0);
}

// Độ cao (x) và độ dốc theo x, z (yz) của mặt đất ở `at`.
vec3 ground_under(vec2 at) {
	ivec2 cell = ivec2(floor(at));
	vec2 part = fract(at);
	float a = height_of(cell);
	float b = height_of(cell + ivec2(1, 0));
	float c = height_of(cell + ivec2(0, 1));
	float d = height_of(cell + ivec2(1, 1));
	return vec3(mix(mix(a, b, part.x), mix(c, d, part.x), part.y), mix(b - a, d - c, part.y), mix(c - a, d - b, part.x));
}
