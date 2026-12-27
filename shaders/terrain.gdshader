shader_type spatial;
render_mode specular_disabled;
// Lưới phẳng được nâng theo ảnh độ cao. Màu tính theo điểm ảnh, chi tiết lấy từ các ảnh lặp.

#include "res://shaders/ground.gdshaderinc"

// Mặt lồi lõm của ảnh nhiễu.
uniform sampler2D bumps : filter_linear_mipmap, repeat_enable;
// Cỏ ngắn nhìn từ trên, ảnh xám quanh 0,5.
uniform sampler2D turf : filter_linear_mipmap, repeat_enable;
// Vách đá, ảnh xám quanh CRAG_LEVEL, và mặt nổi của nó.
uniform sampler2D crag : filter_linear_mipmap, repeat_enable;
uniform sampler2D crag_bumps : filter_linear_mipmap, repeat_enable;
uniform vec3 grass : source_color;
uniform vec3 dry_grass : source_color;
uniform vec3 moss : source_color;
uniform vec3 forest_floor : source_color;
// Lá rụng trên nền rừng, ảnh xám quanh 0,5.
uniform sampler2D litter : filter_linear_mipmap, repeat_enable;
uniform vec3 mud : source_color;
uniform vec3 rock : source_color;
uniform vec3 dirt : source_color;
uniform vec3 rim : source_color;
uniform vec3 damp : source_color;
uniform vec3 path : source_color;
uniform vec3 yard : source_color;

const float CRAG_LEVEL = 0.66;
// Một lần lặp của vách đá, mét: khối lớn nhìn từ xa, và mặt đá nhìn gần.
const float CRAG_WIDE = 41.0;
const float CRAG_NEAR = 9.0;
// Lòng hố được nhận ra bằng cách so với độ cao cách chừng này mét.
const float HOLLOW = 3.0;

varying vec3 ground;
varying vec3 upright;

void vertex() {
	ivec2 p = ivec2(round((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz));
	VERTEX.y = height_of(p);
	// Cùng công thức với TerrainField.normal_at.
	NORMAL = normalize(vec3(
		height_of(p - ivec2(1, 0)) - height_of(p + ivec2(1, 0)),
		2.0,
		height_of(p - ivec2(0, 1)) - height_of(p + ivec2(0, 1))));
	upright = NORMAL;
	ground = vec3(vec2(p), VERTEX.y).xzy;
}

// Độ sáng (x) và độ nghiêng thêm (yzw) của vách đá, phủ theo ba trục để vân không bị kéo dài trên sườn
// dốc. Nhận sẵn đạo hàm của `at` vì chỉ chạy ở chỗ có đá.
vec4 crag_at(vec3 at, vec3 dx, vec3 dy, vec3 share) {
	vec4 result = vec4(0.0);
	// Trục dọc của ảnh đi xuống, trục xanh lá của mặt nổi đi lên. Mặt góp quá ít thì khỏi đọc.
	if (share.x > 0.02) {
		vec2 tilt = textureGrad(crag_bumps, at.zy, dx.zy, dy.zy).rg - 0.5;
		result += vec4(textureGrad(crag, at.zy, dx.zy, dy.zy).r, 0.0, -tilt.y, tilt.x) * share.x;
	}
	if (share.y > 0.02) {
		vec2 tilt = textureGrad(crag_bumps, at.xz, dx.xz, dy.xz).rg - 0.5;
		result += vec4(textureGrad(crag, at.xz, dx.xz, dy.xz).r, tilt.x, 0.0, -tilt.y) * share.y;
	}
	if (share.z > 0.02) {
		vec2 tilt = textureGrad(crag_bumps, at.xy, dx.xy, dy.xy).rg - 0.5;
		result += vec4(textureGrad(crag, at.xy, dx.xy, dy.xy).r, tilt.x, -tilt.y, 0.0) * share.z;
	}
	return result;
}

void fragment() {
	// Mảng loang rộng, mô đất vài mét, rồi hạt nhỏ; giá trị quanh 0.
	float wide = texture(detail, ground.xz * WIDE).r - 0.5;
	float middle = texture(detail, ground.xz * MIDDLE).r - 0.5;
	float fine = texture(detail, ground.xz * 0.23).r - 0.5;
	vec3 up = normalize(upright);

	// Hai cỡ chồng nhau để không thấy ảnh lặp.
	float blades = (texture(turf, ground.xz * 0.37).r * 0.6 + texture(turf, ground.zx * 0.113).r * 0.4) * 2.0;
	// Cỏ non, cỏ già, rêu loang vào nhau ở nhiều cỡ; đốm sẫm vài mét là từng cụm cỏ khi nhìn xa.
	float patches = texture(detail, ground.zx * 0.017 + 0.37).r - 0.5;
	float spots = texture(detail, ground.zx * 0.13 + 0.71).r - 0.5;
	vec3 color = mix(grass, dry_grass, clamp(0.35 + wide * 1.4 + patches * 2.2 + fine * 0.8, 0.0, 1.0));
	color = mix(color, moss, smoothstep(-0.02, 0.3, middle * 0.9 - patches * 1.1 + spots * 0.4));
	color *= (1.0 + fine * 0.7) * mix(1.0, 0.62, smoothstep(0.02, 0.2, spots + fine * 0.5));
	// Sát camera thêm một lớp nét cỏ nhỏ, tương phản mạnh hơn.
	float close = 1.0 - smoothstep(12.0, 55.0, length(VERTEX));
	blades = mix(blades, blades * mix(1.0, texture(turf, ground.zx * 0.9).r * 2.0, 0.8), close);
	color *= mix(1.0, blades, 0.9);
	float bare = bareness(wide, middle, fine);
	color *= mix(1.0, 0.72, smoothstep(0.1, 0.35, fine + middle * 0.5) * (1.0 - bare));
	color = mix(color, mix(mud, dry_grass, 0.35) * (1.0 + fine * 0.9) * mix(1.0, blades, 0.55), bare * 0.8);

	float stony = stoniness(degrees(acos(clamp(up.y, -1.0, 1.0))), wide, middle, fine);
	vec3 dx = dFdx(ground);
	vec3 dy = dFdy(ground);
	vec3 cliff = vec3(0.0);
	if (stony > 0.0) {
		vec3 share = pow(abs(up), vec3(4.0));
		share /= share.x + share.y + share.z;
		vec4 large = crag_at(ground / CRAG_WIDE, dx / CRAG_WIDE, dy / CRAG_WIDE, share);
		vec4 small = crag_at(ground / CRAG_NEAR, dx / CRAG_NEAR, dy / CRAG_NEAR, share);
		color = mix(color, rock * (large.x * small.x / (CRAG_LEVEL * CRAG_LEVEL)) * (1.0 + middle * 0.5), stony);
		cliff = (large.yzw + small.yzw) * 1.3 * stony;
	}

	// Dưới tán: đất tối đầy lá rụng, mép rừng lẫn dần vào cỏ, lác đác rêu.
	float wooded = forest_at(ground.xz + vec2(middle, fine) * 5.0).r;
	wooded = smoothstep(0.22, 0.62, wooded + (middle + spots) * 0.45);
	if (wooded > 0.0) {
		float fallen = texture(litter, ground.xz * 0.31).r * 2.0;
		vec3 floor_color = mix(forest_floor * (1.0 + fine * 1.2), moss * 0.75, smoothstep(0.05, 0.3, patches - middle * 0.6)) * mix(1.0, fallen, 0.9);
		color = mix(color, floor_color, wooded * (1.0 - stony * 0.6));
	}

	vec2 trodden = texture(paths, grid_uv(ground.xz)).rg;
	// Sân làng lầy hơn đường: tối, loang vũng, mép cỏ lởm chởm.
	float muddy = smoothstep(0.3, 0.6, trodden.g + (middle + fine) * 0.7 * (1.0 - trodden.g));
	color = mix(color, yard * (1.0 + fine * 0.9 + middle * 1.1) * mix(1.0, blades, 0.25), muddy * 0.92);

	float worn = trodden.r;
	worn = smoothstep(0.25, 0.75, worn + (middle + fine) * 0.5 * (1.0 - worn)) * mix(0.9, 0.6, stony);
	color = mix(color, path * (1.0 + fine * 0.7 + middle * 0.6), worn);

	// Đất mới phủ lên tất cả. Chỗ đọc xê dịch chừng một mét để mép lởm chởm, không lộ ô lưới.
	vec2 jitter = vec2(fine + middle, fine - middle) * 2.5;
	float soil = freshness(ground.xz + jitter, (fine + spots) * 0.5);
	if (soil > 0.02) {
		// Vụn khô nhạt ở mép, lẫn với cỏ; lòng hố, thấp hơn chung quanh, thì ẩm và sẫm.
		vec3 fresh = mix(rim, dirt, smoothstep(0.2, 0.9, soil + fine * 0.7));
		float around = 0.0;
		for (int i = 0; i < 4; i++) {
			vec2 side = i < 2 ? vec2(HOLLOW, 0.0) : vec2(0.0, HOLLOW);
			around += ground_under(ground.xz + (i % 2 == 0 ? side : -side)).x * 0.25;
		}
		fresh = mix(fresh, damp, smoothstep(0.1, 0.8, around - ground.y + middle * 0.6 + fine * 0.4));
		float clods = texture(detail, ground.zx * 0.61).r - 0.5;
		// Cục đất vỡ: từng mảng vài gang tay, khe giữa các cục tối.
		float lump = smoothstep(-0.12, 0.1, texture(detail, ground.xz * 1.3).r - 0.5 + clods * 0.4);
		color = mix(color, fresh * (1.0 + fine * 1.1 + clods * 0.9 + middle * 0.6) * mix(0.55, 1.15, lump), soil);
	}

	vec2 lumps = (texture(bumps, ground.xz * 0.23).rg - 0.5) + (texture(bumps, ground.xz * MIDDLE).rg - 0.5) * 0.7;
	vec3 tilt = vec3(lumps.x, 0.0, lumps.y) * mix(0.35, 1.1, soil);
	tilt += cliff * (1.0 - soil) * (1.0 - worn);
	if (soil > 0.02) {
		vec2 clumps = texture(bumps, ground.xz * 1.3).rg - 0.5;
		tilt += vec3(clumps.x, 0.0, clumps.y) * 0.9 * soil;
	}
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tilt, 0.0)).xyz);
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
