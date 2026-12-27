class_name RopeView
extends MeshInstance3D
## Các sợi thừng và túi da của máy. Chỉ dựng lại lưới khi show_ropes() được gọi.

const SIDES := 6
## Một ảnh thừng dài mấy mét, một ảnh da rộng mấy mét.
const ROPE_WRAP := 0.35
const LEATHER_WRAP := 0.7
## Túi da: số mảnh theo vòng cung; mỗi hàng ba điểm.
const POUCH_ROWS := 8

var _mesh := ArrayMesh.new()


func _init() -> void:
	mesh = _mesh


## Mỗi sợi là các điểm nó đi qua. `pouch` là các hàng ba điểm của túi da, trống thì không có túi.
func show_ropes(strands: Array[PackedVector3Array], radius: float, pouch := PackedVector3Array()) -> void:
	_mesh.clear_surfaces()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _tubes(strands, radius))
	_mesh.surface_set_material(0, Surfaces.material(&"rope"))
	if not pouch.is_empty():
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _sheet(pouch))
		_mesh.surface_set_material(1, Surfaces.material(&"leather"))


## Nửa vòng da ôm viên đá: `out` là hướng dây kéo ra, `across` vuông góc với nó trong mặt phẳng máy.
## `open` là nửa bề ngang máy của túi.
static func pouch_rows(center: Vector3, out: Vector3, across: Vector3, depth: float, open: float) -> PackedVector3Array:
	var rows := PackedVector3Array()
	for i in POUCH_ROWS + 1:
		var turn := PI * i / POUCH_ROWS - PI * 0.5
		var wide := 0.17 * (1.0 - 0.45 * absf(turn) / (PI * 0.5))
		for j in 3:
			rows.append(center + out * (cos(turn) * depth) + across * ((j - 1) * wide) + Vector3(0, 0, sin(turn) * open))
	return rows


static func _tubes(strands: Array[PackedVector3Array], radius: float) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for points in strands:
		var run := 0.0
		for i in points.size():
			var along := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
			var x := along.cross(Vector3(0.1, 0.2, 0.97)).normalized()
			var y := along.cross(x)
			if i > 0:
				run += points[i].distance_to(points[i - 1]) / ROPE_WRAP
				var low := vertices.size() - SIDES - 1
				for k in SIDES:
					var a := low + k
					var b := a + SIDES + 1
					indices.append_array([a, b, a + 1, a + 1, b, b + 1])
			for k in SIDES + 1:
				var turn := TAU * k / SIDES
				var normal := x * cos(turn) + y * sin(turn)
				vertices.append(points[i] + normal * radius)
				normals.append(normal)
				tangents.append_array([along.x, along.y, along.z, 1.0])
				uvs.append(Vector2(run, float(k) / SIDES))
	return _arrays(vertices, normals, tangents, uvs, indices)


static func _sheet(rows: PackedVector3Array) -> Array:
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var last := rows.size() / 3 - 1
	for i in rows.size():
		var row := i / 3
		var along := (rows[mini(row + 1, last) * 3 + 1] - rows[maxi(row - 1, 0) * 3 + 1]).normalized()
		var across := (rows[row * 3 + 2] - rows[row * 3]).normalized()
		normals.append(across.cross(along))
		tangents.append_array([along.x, along.y, along.z, 1.0])
		uvs.append(Vector2(row, i % 3) * 0.1 / LEATHER_WRAP)
		if row < last and i % 3 < 2:
			indices.append_array([i, i + 3, i + 1, i + 1, i + 3, i + 4])
	return _arrays(rows, normals, tangents, uvs, indices)


static func _arrays(vertices: PackedVector3Array, normals: PackedVector3Array, tangents: PackedFloat32Array,
		uvs: PackedVector2Array, indices: PackedInt32Array) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays
