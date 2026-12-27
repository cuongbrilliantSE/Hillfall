class_name WindSource
extends RefCounted
## Gió đều trên toàn bản đồ, mỗi lần đổi lệch dần từ giá trị cũ.

const SPEED_STEP := 3.0
const HEADING_STEP_DEG := 40.0
const VERTICAL_STEP := 0.7

var current := Vector3.ZERO

var _c: Tuning
var _rng := RandomNumberGenerator.new()
var _speed := 0.0
var _heading := 0.0
var _vertical := 0.0


func _init(seed_value: int, c: Tuning) -> void:
	_c = c
	_rng.seed = seed_value
	_speed = _rng.randf_range(0.0, c.wind_max)
	_heading = _rng.randf_range(-PI, PI)
	_vertical = _rng.randf_range(-c.wind_vertical_max, c.wind_vertical_max)
	_update()


func advance() -> Vector3:
	var turn := deg_to_rad(HEADING_STEP_DEG)
	_speed = clampf(_speed + _rng.randf_range(-SPEED_STEP, SPEED_STEP), 0.0, _c.wind_max)
	_heading = wrapf(_heading + _rng.randf_range(-turn, turn), -PI, PI)
	_vertical = clampf(_vertical + _rng.randf_range(-VERTICAL_STEP, VERTICAL_STEP),
		-_c.wind_vertical_max, _c.wind_vertical_max)
	_update()
	return current


func _update() -> void:
	current = Vector3(cos(_heading) * _speed, _vertical, sin(_heading) * _speed)
