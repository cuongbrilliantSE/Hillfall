class_name TrailView
extends Node3D
## Vệt bay bằng các chấm cách nhau 0,1 giây.

const POINTS_PER_DOT := 12

var _dots := MultiMeshInstance3D.new()


func _init() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.55
	sphere.height = 1.1
	sphere.radial_segments = 8
	sphere.rings = 4
	_dots.multimesh = MultiMesh.new()
	_dots.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_dots.multimesh.mesh = sphere
	_dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dots)


func show_path(points: PackedVector3Array, color: Color) -> void:
	_dots.material_override = Shapes.paint(color, true)
	# Bỏ chấm sát điểm cuối để không che viên đá.
	_dots.multimesh.instance_count = maxi(1, points.size() / POINTS_PER_DOT - 1)
	for i in _dots.multimesh.instance_count:
		_dots.multimesh.set_instance_transform(i, Transform3D(Basis(), points[i * POINTS_PER_DOT]))


func clear() -> void:
	_dots.multimesh.instance_count = 0
