class_name ReachView
extends MeshInstance3D
## Vòng sáng trên mặt đất: quanh vùng máy còn kéo tới được, hoặc quanh các máy đang bị nhắm.

const COLOR := Color("f0c65a")
const ALARM := Color("e8402c")
const SECTORS := 72
const WIDTH := 0.22
const LIFT := 0.3
## Mỗi cung của vòng chia nhỏ để nằm theo mặt đất.
const PIECES := 3

var _mesh := ArrayMesh.new()


func _init(color := COLOR) -> void:
	mesh = _mesh
	var paint := Shapes.paint(Color(color, 0.75), true)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func clear() -> void:
	_mesh.clear_surfaces()


## `cells` là DriveRules.reach() của máy đứng ở `middle`; rỗng thì ẩn.
func show_cells(cells: Dictionary[Vector2i, float], middle: Vector2, field: TerrainField) -> void:
	clear()
	if cells.size() < 4:
		return
	var far := PackedFloat32Array()
	far.resize(SECTORS)
	for cell in cells:
		var out := Vector2(cell) * DriveRules.CELL - middle
		var away := out.length()
		# Ô ở gần chiếm nhiều cung hơn.
		var wide := asin(clampf(DriveRules.CELL * 0.75 / maxf(away, 0.01), 0.0, 1.0)) / TAU * SECTORS
		var at := out.angle() / TAU * SECTORS
		for i in range(ceili(at - wide), floori(at + wide) + 1):
			far[posmod(i, SECTORS)] = maxf(far[posmod(i, SECTORS)], away)
	var ring := PackedVector2Array()
	for i in SECTORS:
		var smooth := (far[i - 1] + far[i] * 2.0 + far[(i + 1) % SECTORS]) * 0.25
		ring.append(middle + Vector2.from_angle(i * TAU / SECTORS) * smooth)
	draw_ring(ring, field)


## Vòng tròn quanh từng điểm trong `spots`.
func show_circles(spots: Array[Vector2], radius: float, width: float, field: TerrainField) -> void:
	clear()
	for spot in spots:
		var ring := PackedVector2Array()
		for i in 24:
			ring.append(spot + Vector2.from_angle(i * TAU / 24.0) * radius)
		draw_ring(ring, field, width)


## Thêm một dải sáng khép kín đi qua `ring`, sát mặt đất.
func draw_ring(ring: PackedVector2Array, field: TerrainField, width := WIDTH) -> void:
	var vertices := PackedVector3Array()
	var count := ring.size() * PIECES
	for k in count + 1:
		var i := (k / PIECES) % ring.size()
		var at := ring[i].lerp(ring[(i + 1) % ring.size()], float(k % PIECES) / PIECES)
		var aside := (ring[(i + 1) % ring.size()] - ring[i]).normalized().orthogonal() * width
		for side: float in [-1.0, 1.0]:
			var spot := at + aside * side
			vertices.append(Vector3(spot.x, field.height_at(spot.x, spot.y) + LIFT, spot.y))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
