class_name Shapes
## Dựng nhanh hình khối có màu cho giai đoạn chưa có mô hình.


static func paint(color: Color, unshaded := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	if unshaded:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


static func add(parent: Node3D, mesh: PrimitiveMesh, color: Color, at := Vector3.ZERO) -> MeshInstance3D:
	mesh.material = paint(color)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance


static func box(parent: Node3D, size: Vector3, color: Color, at := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return add(parent, mesh, color, at)


static func sphere(parent: Node3D, radius: float, color: Color, at := Vector3.ZERO) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	return add(parent, mesh, color, at)


## Thanh gỗ nối hai điểm.
static func beam(parent: Node3D, from: Vector3, to: Vector3, thickness: float, color: Color) -> MeshInstance3D:
	var instance := box(parent, Vector3(thickness, from.distance_to(to), thickness), color, (from + to) * 0.5)
	instance.quaternion = Quaternion(Vector3.UP, (to - from).normalized())
	return instance
