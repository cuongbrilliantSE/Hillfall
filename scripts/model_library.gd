class_name ModelLibrary
## Mô hình dựng từ Blender (tools/blender/build_models.py), lấy theo tên file.

const FOLDER := "res://assets/models/"

## Cảnh đã nạp, giữ lại để máy và ván sau không phải đọc đĩa.
static var _scenes: Dictionary[String, PackedScene] = {}


## Bản mới của cả mô hình. Người gọi giữ và giải phóng nó.
static func instance(name: String) -> Node3D:
	if name not in _scenes:
		_scenes[name] = load(FOLDER + name + ".glb")
	return _scenes[name].instantiate()


## Lưới của một phần trong mô hình; không có phần đó thì là null.
static func mesh(name: String, part: String) -> Mesh:
	var root := instance(name)
	var found := root.find_child(part, true, false) as MeshInstance3D
	var result: Mesh = found.mesh if found != null else null
	root.free()
	return result


## Vị trí của các phần nằm ngay dưới gốc mô hình, theo tên.
static func places(name: String) -> Dictionary[StringName, Vector3]:
	var root := instance(name)
	var result: Dictionary[StringName, Vector3] = {}
	for part: Node3D in root.get_children():
		result[part.name] = part.position
	root.free()
	return result


## Tổng số tam giác của mọi lưới dưới `root`.
static func triangles(root: Node3D) -> int:
	var count := 0
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for surface in node.mesh.get_surface_count():
			var arrays := node.mesh.surface_get_arrays(surface)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			count += (vertices.size() if indices.is_empty() else indices.size()) / 3
	return count
