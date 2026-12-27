shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Vải màu phe trên thành. Kênh đỏ của màu đỉnh là khoảng cách tới cột cờ chia cho REACH; cờ rủ có 0 nên
// đứng yên. Kênh xanh lá là phần tối của nếp vải. Cờ bay về phía gió thổi tới, gió yếu thì rũ xuống, giống ống gió trên máy.

uniform vec3 tone : source_color;
// Mét mỗi giây.
uniform vec3 wind;

const float REACH = 5.0;
// Gió mạnh hơn mức này thì cờ căng ngang.
const float FULL_WIND = 5.0;

void vertex() {
	float along = COLOR.r * REACH;
	if (along > 0.0) {
		// Trong mô hình, cờ thẳng về +X từ cột.
		vec3 pole = (MODEL_MATRIX * vec4(VERTEX - vec3(along, 0.0, 0.0), 1.0)).xyz;
		float speed = length(wind.xz);
		vec3 ahead = speed > 0.01 ? vec3(wind.x, 0.0, wind.z) / speed : vec3(1.0, 0.0, 0.0);
		vec3 aside = vec3(-ahead.z, 0.0, ahead.x);
		float spread = mix(0.25, 0.97, clamp(speed / FULL_WIND, 0.0, 1.0));
		float phase = along * 1.9 - TIME * (2.0 + speed * 0.6) + MODEL_MATRIX[3].x;
		// Tháp đã đổ thì cờ co về cột, không cắm xuống đất.
		along *= smoothstep(0.3, 0.9, normalize(MODEL_MATRIX[1].xyz).y);
		vec3 at = pole + ahead * along * spread - vec3(0.0, along * sqrt(1.0 - spread * spread), 0.0)
			+ aside * sin(phase) * along * 0.1;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
		vec3 normal = normalize(aside - ahead * cos(phase) * 0.45);
		NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(normal, 0.0)).xyz);
	}
}

void fragment() {
	vec3 dyed = tone * (1.0 - COLOR.g);
	ALBEDO = dyed;
	ROUGHNESS = 1.0;
	// Vải mỏng, mặt khuất nắng vẫn hơi sáng.
	EMISSION = dyed * 0.18;
}
