shader_type spatial;
render_mode specular_disabled, fog_disabled;
// Gỗ của khung và mặt bàn: màu đỉnh nhân với ảnh gỗ, thớ chạy dọc theo cạnh khung hoặc dọc tấm ván.
// Không nhận sương, để gỗ vẫn tối và ôm lấy bàn khi nhìn từ xa.

uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// Bề ngang một tấm ván mặt bàn, mét; 0 là khung, thớ chạy dọc từng cạnh.
uniform float plank;
// Giữa bàn và nửa cạnh, mét.
uniform vec2 middle;
uniform vec2 half_size;
// Từ khoảng cách này tới khoảng cách kia (tính từ mép bàn), mặt bàn tan dần vào màu chân trời.
uniform vec2 fade;
uniform vec3 horizon : source_color;

// Một lần lặp của ảnh gỗ theo bề ngang, mét, và độ sáng trung bình (tuyến tính) của ảnh.
const float GRAIN = 9.0;
const float LEVEL = 0.13;

varying vec3 at;
varying vec3 face;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
}

void fragment() {
	vec2 away = abs(at.xz - middle) - half_size;
	vec3 color = COLOR.rgb;
	float along = at.x;
	float across = at.z;
	float far = 0.0;
	float gap = 0.0;
	if (plank > 0.0) {
		float row = floor(across / plank);
		float odd = fract(sin(row * 12.9898) * 43758.5453);
		// Mỗi tấm một sắc, đầu tấm so le.
		float piece = floor(along / 190.0 + odd * 7.0);
		color *= 0.75 + 0.5 * fract(sin(row * 78.233 + piece * 37.719) * 43758.5453);
		along += odd * 400.0;
		float seam = min(fract(across / plank), 1.0 - fract(across / plank)) * plank;
		float butt = min(fract(along / 190.0 + odd * 7.0 - odd * 400.0 / 190.0), 1.0);
		float width = fwidth(across) + 0.35;
		gap = 1.0 - smoothstep(0.0, width, seam);
		gap = max(gap, 1.0 - smoothstep(0.0, 0.004, butt));
		far = smoothstep(fade.x, fade.y, length(max(away, 0.0)));
	} else if (away.x > away.y) {
		along = at.z;
		across = at.x;
	}
	// Mặt đứng thì bề ngang là chiều cao, nên thớ không bị kéo dài.
	if (abs(face.y) < 0.7) {
		across = at.y;
	}
	vec2 spot = vec2(across, along * 0.25) / GRAIN;
	color *= texture(grain, spot).g / LEVEL * texture(grain, spot * 0.23).g / LEVEL;
	color *= 1.0 - gap * 0.75;
	ALBEDO = color * (1.0 - far);
	EMISSION = horizon * far;
	ROUGHNESS = 0.9;
}
