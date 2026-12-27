class_name HitBox
extends RefCounted
## Hộp xoay theo một thế đứng, để xét đạn va vào. Không vẽ gì.

## Đoạn bay cách tâm hộp quá mức này thì khỏi xét; hộp lớn hơn thì lấy nửa đường chéo.
const SKIP_DISTANCE := 10.0

var _box: AABB
var _to_local: Transform3D
var _centre: Vector3
var _reach: float


func _init(pose: Transform3D, box: AABB) -> void:
	_box = box
	_to_local = pose.affine_inverse()
	_centre = pose * box.get_center()
	_reach = maxf(SKIP_DISTANCE, box.size.length() / 2.0)


## Phần của đoạn from → to tại chỗ đi vào hộp, 0 đến 1; -1 nếu không trúng.
## Đoạn bắt đầu trong hộp thì là 0.
func first_hit(from: Vector3, to: Vector3) -> float:
	# Đo từ cả đoạn, không chỉ một đầu: đoạn dài có thể xuyên qua hộp.
	var nearest := Geometry3D.get_closest_point_to_segment(_centre, from, to)
	if nearest.distance_squared_to(_centre) > _reach * _reach:
		return -1.0
	var start := _to_local * from
	if _box.has_point(start):
		return 0.0
	var step := _to_local * to - start
	var entry: Variant = _box.intersects_segment(start, start + step)
	if entry == null:
		return -1.0
	return clampf((entry - start).dot(step) / step.length_squared(), 0.0, 1.0)
