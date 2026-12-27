class_name AimState
extends RefCounted
## Thông số ngắm của một máy, luôn nằm trong giới hạn.

signal changed

var power := 0.5
var elevation := 45.0
## Độ, so với hướng đặt máy; dương là sang phải người bắn.
var yaw := 0.0
## Loại đạn đang chọn.
var shell := Shell.Kind.STONE_100

var _c: Tuning
var _elevation_min: float
var _elevation_max: float
## Lực, góc, hướng, loại đạn của phát trước.
var _remembered: Array = []


func _init(c: Tuning, kind := MachineState.Kind.TREBUCHET) -> void:
	_c = c
	_elevation_min = c.elevation_min
	_elevation_max = c.elevation_max
	if kind == MachineState.Kind.BALLISTA:
		_elevation_min = c.ballista_elevation_min
		_elevation_max = c.ballista_elevation_max
		elevation = 20.0
		shell = Shell.Kind.BOLT


func nudge(d_power: float, d_elevation: float, d_yaw: float) -> void:
	power = clampf(power + d_power, 0.0, 1.0)
	elevation = clampf(elevation + d_elevation, _elevation_min, _elevation_max)
	yaw = clampf(yaw + d_yaw, -_c.yaw_limit, _c.yaw_limit)
	changed.emit()


## Thấp nhất và cao nhất của góc bắn, độ.
func elevation_range() -> Vector2:
	return Vector2(_elevation_min, _elevation_max)


func pick_shell(kind: Shell.Kind) -> void:
	shell = kind
	changed.emit()


## Đối trọng ứng với thanh lực, chỉ dùng cho trebuchet.
func counterweight() -> float:
	return lerpf(_c.counterweight_min, _c.counterweight_max, power)


func remember() -> void:
	_remembered = [power, elevation, yaw, shell]


## Đưa về thông số của phát trước. Trả false nếu chưa bắn phát nào.
func restore() -> bool:
	if _remembered.is_empty():
		return false
	power = _remembered[0]
	elevation = _remembered[1]
	yaw = _remembered[2]
	shell = _remembered[3]
	changed.emit()
	return true
