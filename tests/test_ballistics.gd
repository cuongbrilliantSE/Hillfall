extends RefCounted
## Giá trị chuẩn tính bằng một script RK4 độc lập viết bằng Python.

const BIG := Rect2(-5000, -5000, 10000, 10000)

var c := Tuning.new()


func _flat(_x: float, _z: float) -> float:
	return 0.0


func _shoot(cw: float, wind := Vector3.ZERO, k := -1.0, area := BIG) -> FlightResult:
	if k < 0.0:
		k = Ballistics.drag_k(100.0, 2600.0, 0.47, 1.2)
	var v := Ballistics.direction(45.0, 0.0) * Ballistics.launch_speed(cw, 100.0, c)
	return Ballistics.fly(Vector3.ZERO, v, wind, k, _flat, area, c)


func test_formulas(t: Checks) -> void:
	t.near(Ballistics.drag_k(100.0, 2600.0, 0.47, 1.2), 0.00038847, 1e-7, "k")
	t.near(Ballistics.launch_speed(2500.0, 100.0, c), 35.44, 0.02, "v nhỏ nhất")
	t.near(Ballistics.launch_speed(10000.0, 100.0, c), 70.87, 0.02, "v lớn nhất")


func test_direction(t: Checks) -> void:
	t.ok(Ballistics.direction(0.0, 0.0).is_equal_approx(Vector3.RIGHT), "0 độ là +x")
	t.ok(Ballistics.direction(0.0, 90.0).is_equal_approx(Vector3(0, 0, 1)), "dương là +z")


func test_vacuum_matches_formula(t: Checks) -> void:
	t.near(_shoot(10000.0, Vector3.ZERO, 0.0).end_position.x, 512.0, 512.0 * 0.005, "chân không")


func test_range_with_air(t: Checks) -> void:
	t.near(_shoot(2500.0).end_position.x, 123.24, 1.2, "lực nhỏ nhất")
	t.near(_shoot(6250.0).end_position.x, 292.09, 2.9, "lực giữa")
	t.near(_shoot(10000.0).end_position.x, 444.74, 4.4, "lực lớn nhất")
	t.near(_shoot(10000.0).time, 9.82, 0.1, "thời gian bay")


func test_wind(t: Checks) -> void:
	t.near(_shoot(10000.0, Vector3(0, 0, 12)).end_position.z, 11.59, 0.23, "gió ngang")
	t.near(_shoot(10000.0, Vector3(-12, 0, 0)).end_position.x, 421.85, 4.2, "gió ngược")


func test_out_of_map(t: Checks) -> void:
	var r := _shoot(10000.0, Vector3.ZERO, -1.0, Rect2(-10, -10, 110, 20))
	t.ok(r.outcome == FlightResult.Outcome.OUT_OF_MAP, "ra ngoài")
	t.near(r.end_position.x, 100.0, 1.0, "dừng ở mép")


func test_timeout(t: Checks) -> void:
	var r := Ballistics.fly(Vector3.ZERO, Vector3.UP, Vector3.ZERO, 0.0,
		func(_x: float, _z: float) -> float: return -1e9, BIG, c)
	t.ok(r.outcome == FlightResult.Outcome.TIMEOUT, "không lặp mãi")
