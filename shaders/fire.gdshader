shader_type spatial;
render_mode unshaded, cull_disabled;
// Lửa tự sáng của bếp và đống lửa, không chiếu sang vật khác. Màu đỉnh là màu lửa; v của ảnh là phần
// lay động: 0 ở gốc và ở than, 1 ở ngọn.

// Khớp với COLOR_LEVEL trong tools/blender/village.py.
const float LEVEL = 2.5;

void vertex() {
	float phase = MODEL_MATRIX[3].x * 1.7 + VERTEX.x * 9.0;
	float sway = UV.y * UV.y;
	VERTEX.x += sin(TIME * 7.0 + phase) * 0.1 * sway;
	VERTEX.z += cos(TIME * 5.3 + phase) * 0.1 * sway;
	VERTEX.y *= 1.0 + sin(TIME * 11.0 + phase * 2.0) * 0.12 * sway;
}

void fragment() {
	ALBEDO = COLOR.rgb * LEVEL * (0.94 + 0.06 * sin(TIME * 9.0));
}
