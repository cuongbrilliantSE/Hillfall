shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled, vertex_lighting;
// Cây: ảnh cành lá cắt mép nhân màu đỉnh.

#include "res://shaders/foliage.gdshaderinc"

void fragment() {
	vec4 leaf = texture(sheet, UV);
	if (leaf.a < 0.5) {
		discard;
	}
	// Pháp tuyến là của cả tán, mặt sau của tấm lá không lật lại.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = leaf.rgb * tint;
	ROUGHNESS = 1.0;
}
