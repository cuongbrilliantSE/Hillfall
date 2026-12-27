// Phần chung của cây có và không cắt mép lá. Mỗi cây một sắc theo chỗ đứng; độ trong của màu đỉnh là mức đung đưa.

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;

varying vec3 tint;

void vertex() {
	vec2 at = MODEL_MATRIX[3].xz;
	float own = fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
	float other = fract(own * 57.31);
	tint = COLOR.rgb * mix(0.78, 1.18, own) * mix(vec3(0.94, 1.0, 1.06), vec3(1.12, 1.0, 0.84), other);
	VERTEX.xz += vec2(sin(TIME * 1.1 + at.x * 0.3 + VERTEX.y), cos(TIME * 0.9 + at.y * 0.3 + VERTEX.y)) * COLOR.a * 0.12;
}
