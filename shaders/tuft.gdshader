shader_type spatial;
render_mode cull_disabled, specular_disabled, skip_vertex_transform;
// Bụi cỏ tự đọc độ cao đất, và rạp mất trên đường mòn, sân làng, đá, đất trọc, đất tơi: đất đổi thì CPU
// không phải làm gì. Vị trí của bụi chỉ có x và z.

#include "res://shaders/ground.gdshaderinc"

uniform vec3 low : source_color;
uniform vec3 high : source_color;
uniform vec3 dry : source_color;
// Xa hơn mức này (mét) thì hết cỏ; bụi thấp dần từ 0,6 lần mức này.
uniform float reach;

varying vec3 tone;

void vertex() {
	vec2 at = MODEL_MATRIX[3].xz;
	vec3 under = ground_under(at);
	vec3 root = vec3(at.x, under.x, at.y);
	vec2 slope = under.yz;

	float wide = textureLod(detail, at * WIDE, 0.0).r - 0.5;
	float middle = textureLod(detail, at * MIDDLE, 0.0).r - 0.5;
	// Dưới tán rừng cỏ thưa và lùn, chỉ còn lác đác.
	vec2 woods = forest_at(at);
	float shaded = woods.r;
	float size = growth(at, slope, wide, middle) * (1.0 - 0.7 * shaded) * (1.0 - 0.8 * woods.g) * (1.0 - smoothstep(reach * 0.6, reach, distance(root, CAMERA_POSITION_WORLD)));

	float up = VERTEX.y;
	vec3 blade = mat3(MODEL_MATRIX) * VERTEX * size;
	// Lá xa gốc cũng nằm sát dốc.
	blade.y += dot(slope, blade.xz);
	blade.xz += vec2(sin(TIME * 1.3 + at.x * 0.4), cos(TIME * 1.1 + at.y * 0.4)) * up * up * 0.1 * size;
	// Gốc cắm xuống một chút, vì mặt đất vẽ bằng tam giác lệch vài phân so với độ cao nội suy.
	VERTEX = (VIEW_MATRIX * vec4(root + blade - vec3(0.0, 0.05, 0.0), 1.0)).xyz;
	// Nhận nắng như mặt đất dưới gốc, để bụi hòa vào nền.
	NORMAL = normalize((VIEW_MATRIX * vec4(-slope.x, 1.0, -slope.y, 0.0)).xyz);
	float own = fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
	tone = mix(low, high, clamp(up * 1.3, 0.0, 1.0));
	tone = mix(tone, dry, clamp(0.15 + own * 0.6 + wide * 1.2, 0.0, 1.0) * clamp(up * 1.6, 0.0, 1.0)) * mix(1.0, 0.6, shaded);
}

void fragment() {
	// Mặt sau của lá nhận nắng như mặt trước.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = tone;
	ROUGHNESS = 1.0;
}
