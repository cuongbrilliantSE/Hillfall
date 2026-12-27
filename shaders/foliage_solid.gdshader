shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled, vertex_lighting;
// Cây ở rất xa: khối kín, không cắt mép lá.

#include "res://shaders/foliage.gdshaderinc"

void fragment() {
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = texture(sheet, UV).rgb * tint;
	ROUGHNESS = 1.0;
}
