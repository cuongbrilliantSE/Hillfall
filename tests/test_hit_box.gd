extends RefCounted


func _shot(z: float, boxes: Array[HitBox]) -> FlightResult:
	var c := Tuning.new()
	c.gravity = 0.0
	return Ballistics.fly(Vector3(100, 3, z), Vector3(60, 0, 0), Vector3.ZERO, 0.0,
		func(_x, _z): return 0.0, Rect2(0, 0, 512, 320), c, boxes)


func _box(x: float, yaw: float) -> HitBox:
	return MachineState.new(Vector2(x, 160), yaw, TerrainField.new(), Tuning.new()).hit_box()


func test_hits_side_and_misses_beside(t: Checks) -> void:
	var r := _shot(161.5, [_box(200, 180)])
	t.ok(r.outcome == FlightResult.Outcome.MACHINE and r.hit_index == 0, "trúng")
	t.near(r.end_position.x, 196.0, 0.05, "dừng ở mặt trước")
	t.ok(_shot(162.5, [_box(200, 180)]).outcome == FlightResult.Outcome.OUT_OF_MAP, "sượt bên cạnh")


func test_turned_machine(t: Checks) -> void:
	t.ok(_shot(162.5, [_box(200, 90)]).outcome == FlightResult.Outcome.MACHINE, "máy quay ngang thì rộng hơn")


func test_nearest_machine_first(t: Checks) -> void:
	t.ok(_shot(160, [_box(300, 0), _box(200, 0)]).hit_index == 1, "máy đứng trước chắn đạn")


func test_ground_before_machine(t: Checks) -> void:
	var c := Tuning.new()
	var r := Ballistics.fly(Vector3(100, 3, 160), Vector3(60, -30, 0), Vector3.ZERO, 0.0,
		func(_x, _z): return 0.0, Rect2(0, 0, 512, 320), c, [_box(200, 0)])
	t.ok(r.outcome == FlightResult.Outcome.GROUND, "chạm đất trước")


func test_entry_is_interpolated(t: Checks) -> void:
	var r := _shot(160, [_box(200, 0)])
	t.near(r.end_position.x, 196.0, 0.001, "điểm vào hộp")
	t.near(r.time, 96.0 / 60.0, 0.001, "thời gian nội suy theo phần của bước")
	t.near(r.end_velocity.x, 60.0, 0.001, "tốc độ lúc trúng")
	t.ok(r.points[r.points.size() - 1] == r.end_position, "điểm cuối của đường bay")
	t.ok(r.points[r.points.size() - 2].x < 196.0, "không có điểm nào trong hộp")
	var miss := _shot(170, [_box(200, 0)])
	t.ok(miss.hit_index == -1, "không trúng thì -1")


func test_long_step_is_not_skipped(t: Checks) -> void:
	# Hai đầu đoạn đều cách tâm hộp hơn 10 m, đoạn vẫn xuyên qua hộp.
	var box := _box(200, 0)
	t.near(box.first_hit(Vector3(181, 3, 160), Vector3(221, 3, 160)), 15.0 / 40.0, 0.001, "đoạn dài")
	t.near(box.first_hit(Vector3(221, 3, 160), Vector3(181, 3, 160)), 17.0 / 40.0, 0.001, "chiều ngược")
	t.near(box.first_hit(Vector3(181, 9, 160), Vector3(221, 9, 160)), -1.0, 0.0, "bay qua nóc")


func test_path_from_inside(t: Checks) -> void:
	var box := _box(200, 0)
	var inside := Vector3(200, 3, 160)
	t.near(box.first_hit(inside, inside + Vector3(20, 0, 0)), 0.0, 0.0, "bắt đầu trong hộp")
	t.near(box.first_hit(inside, inside), 0.0, 0.0, "đoạn dài 0 trong hộp")
	t.near(box.first_hit(Vector3(150, 3, 160), Vector3(150, 3, 160)), -1.0, 0.0, "đoạn dài 0 ngoài hộp")


func test_box_follows_ground(t: Checks) -> void:
	var field := TerrainField.new()
	for z in TerrainField.SIZE_Z:
		for x in TerrainField.SIZE_X:
			field.heights[z * TerrainField.SIZE_X + x] = 20.0 + (x - 200) * 0.2
	var c := Tuning.new()
	var machine := MachineState.new(Vector2(200, 160), 0.0, field, c)
	var box := machine.hit_box()
	var foot := Vector3(200, machine.ground_height(), 160)
	var up := machine.basis().y
	var across := Vector3(0, 0, 10)
	t.near(machine.ground_height(), 20.0, 0.01, "chân máy")
	for height: float in [0.1, 6.9]:
		var at := foot + up * height
		t.ok(box.first_hit(at - across, at + across) >= 0.0, "trong hộp nghiêng, cao %.1f" % height)
	for height: float in [-0.1, 7.1]:
		var at := foot + up * height
		t.ok(box.first_hit(at - across, at + across) < 0.0, "ngoài hộp nghiêng, cao %.1f" % height)


func test_ballista_is_smaller(t: Checks) -> void:
	var box := MachineState.new(Vector2(200, 160), 0.0, TerrainField.new(), Tuning.new(),
		MachineState.Kind.BALLISTA).hit_box()
	var far := Vector3(100, 0, 0)
	t.near(box.first_hit(Vector3(197, 2.9, 160), Vector3(197, 2.9, 160) + far), 0.005, 0.0001, "dài 5 m")
	t.near(box.first_hit(Vector3(197, 3.1, 160), Vector3(197, 3.1, 160) + far), -1.0, 0.0, "cao 3 m")
	t.ok(box.first_hit(Vector3(150, 2, 161.4), Vector3(250, 2, 161.4)) >= 0.0, "ngang 3 m")
	t.ok(box.first_hit(Vector3(150, 2, 161.6), Vector3(250, 2, 161.6)) < 0.0, "ngoài bề ngang")


## Bước dài 1 giây từ x = 190, để đất và hộp cùng nằm trong một bước.
func _long_step(velocity: Vector3, boxes: Array[HitBox], width := 512.0) -> FlightResult:
	var c := Tuning.new()
	c.gravity = 0.0
	c.time_step = 1.0
	return Ballistics.fly(Vector3(190, 3, 160), velocity, Vector3.ZERO, 0.0,
		func(_x, _z): return 0.0, Rect2(0, 0, width, 320), c, boxes)


func test_same_step_ground_first(t: Checks) -> void:
	var r := _long_step(Vector3(60, -30, 0), [_box(210, 0)])
	t.ok(r.outcome == FlightResult.Outcome.GROUND, "chạm đất trước khi tới hộp")
	t.near(r.end_position.x, 196.0, 0.001, "chỗ chạm đất")
	# Hộp ăn xuống dưới mặt đất, nên đoạn bay vẫn cắt hộp sau khi đã chạm đất.
	var sunk := HitBox.new(Transform3D(Basis.IDENTITY, Vector3(210, 0, 160)),
		AABB(Vector3(-4, -20, -2), Vector3(8, 27, 4)))
	t.near(sunk.first_hit(Vector3(190, 3, 160), Vector3(250, -27, 160)), 16.0 / 60.0, 0.001, "có cắt hộp")
	r = _long_step(Vector3(60, -30, 0), [sunk])
	t.ok(r.outcome == FlightResult.Outcome.GROUND and r.hit_index == -1, "đất chắn trước hộp")
	t.near(r.end_position.x, 196.0, 0.001, "dừng ở đất, không ở hộp")


func test_same_step_machine_first(t: Checks) -> void:
	var r := _long_step(Vector3(60, -6, 0), [_box(210, 0)])
	t.ok(r.outcome == FlightResult.Outcome.MACHINE, "trúng máy trước khi chạm đất")
	t.near(r.end_position.x, 206.0, 0.001, "mặt trước của hộp")


func test_same_step_nearest_machine(t: Checks) -> void:
	var r := _long_step(Vector3(60, 0, 0), [_box(230, 0), _box(210, 0)])
	t.ok(r.hit_index == 1, "hộp gần hơn, dù đứng sau trong danh sách")


func test_same_step_machine_before_map_edge(t: Checks) -> void:
	var r := _long_step(Vector3(60, 0, 0), [_box(210, 0)], 220.0)
	t.ok(r.outcome == FlightResult.Outcome.MACHINE, "trúng máy trước khi ra khỏi bản đồ")
