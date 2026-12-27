extends RefCounted

var c := Tuning.new()


func _report(outcome := FlightResult.Outcome.GROUND, end := Vector3(92, 0, 160.4)) -> ShotReport:
	var flight := FlightResult.new()
	flight.outcome = outcome
	flight.end_position = end
	return ShotReport.make(_machine(Vector2(0, 160), 1, MachineState.Side.BLUE),
		[_machine(Vector2(100, 160), 2)], flight)


func _machine(at: Vector2, number: int, side := MachineState.Side.RED) -> MachineState:
	return MachineState.new(at, 0.0, TerrainField.new(), c, MachineState.Kind.TREBUCHET, side, number)


func _down(machine: MachineState) -> MachineState:
	machine.standing = false
	return machine


func test_splash_falls_to_zero(t: Checks) -> void:
	t.near(DamageRules.splash(0, 7, c), 50.0, 1e-4, "ngay tâm")
	t.near(DamageRules.splash(DamageRules.SPLASH_REACH * 3.5, 7, c), 25.0, 1e-4, "nửa đường")
	t.near(DamageRules.splash(DamageRules.SPLASH_REACH * 7, 7, c), 0.0, 1e-4, "ở mép")
	t.near(DamageRules.splash(30, 7, c), 0.0, 1e-4, "ngoài mép")


func test_no_crater_no_splash(t: Checks) -> void:
	t.ok(DamageRules.splash(0, 0, c) == 0.0, "không có hố thì không văng")


func test_text_direct(t: Checks) -> void:
	var r := _report()
	r.add_hit(_down(_machine(Vector2.ZERO, 2)), 100.0, ShotReport.Cause.DIRECT)
	t.ok(r.text() == "Trúng Đỏ 2, phá hủy!", r.text())
	r = _report()
	r.add_hit(_machine(Vector2.ZERO, 2), 50.0, ShotReport.Cause.DIRECT)
	t.ok(r.text() == "Trúng Đỏ 2, trừ 50!", r.text())


func test_text_splash(t: Checks) -> void:
	var r := _report()
	r.add_hit(_machine(Vector2.ZERO, 2), 17.6, ShotReport.Cause.SPLASH)
	t.ok(r.text() == "Đá văng trúng Đỏ 2, trừ 18", r.text())
	r = _report()
	r.add_hit(_down(_machine(Vector2.ZERO, 2)), 17.6, ShotReport.Cause.SPLASH)
	t.ok(r.text() == "Đá văng trúng Đỏ 2, phá hủy!", r.text())


func test_text_slide(t: Checks) -> void:
	var r := _report()
	var machine := _down(_machine(Vector2.ZERO, 2))
	r.add_slide(machine)
	t.ok(r.text() == "Đất sụt, Đỏ 2 đổ!", r.text())
	t.ok(r.hits == [{"machine": machine, "damage": 0.0, "cause": ShotReport.Cause.SLIDE, "down": true, "shielded": false}], str(r.hits))


## Đã bị trừ rồi mới đổ: vẫn một mục, giữ số đã trừ.
func test_slide_replaces_damage(t: Checks) -> void:
	var r := _report()
	var machine := _machine(Vector2.ZERO, 2)
	r.add_hit(machine, 17.6, ShotReport.Cause.SPLASH)
	r.add_slide(_down(machine))
	t.ok(r.hits == [{"machine": machine, "damage": 17.6, "cause": ShotReport.Cause.SLIDE, "down": true, "shielded": false}], str(r.hits))
	t.ok(r.text() == "Đất sụt, Đỏ 2 đổ!", r.text())


func test_text_many(t: Checks) -> void:
	var r := _report()
	r.add_hit(_machine(Vector2.ZERO, 4), 50.0, ShotReport.Cause.DIRECT)
	r.add_hit(_machine(Vector2.ZERO, 1, MachineState.Side.BLUE), 12.0, ShotReport.Cause.SPLASH)
	r.add_hit(_down(_machine(Vector2.ZERO, 5)), 3.0, ShotReport.Cause.SPLASH)
	r.add_slide(_down(_machine(Vector2.ZERO, 3)))
	t.ok(r.text() == "Đá văng trúng Đỏ 5, phá hủy! Đất sụt, Đỏ 3 đổ! Trúng Đỏ 4, trừ 50! Đá văng trúng Xanh 1, trừ 12",
		r.text())


## Câu không có dấu than thì mới thêm dấu chấm.
func test_text_joins(t: Checks) -> void:
	var r := _report()
	r.add_hit(_machine(Vector2.ZERO, 2), 18.0, ShotReport.Cause.SPLASH)
	r.add_hit(_machine(Vector2.ZERO, 3), 7.0, ShotReport.Cause.SPLASH)
	t.ok(r.text() == "Đá văng trúng Đỏ 2, trừ 18. Đá văng trúng Đỏ 3, trừ 7", r.text())
	r.add_hit(_down(_machine(Vector2.ZERO, 1)), 100.0, ShotReport.Cause.DIRECT)
	t.ok(r.text() == "Trúng Đỏ 1, phá hủy! Đá văng trúng Đỏ 2, trừ 18. Đá văng trúng Đỏ 3, trừ 7", r.text())


func test_text_miss(t: Checks) -> void:
	t.ok(_report().text() == "Cách Đỏ 2: 8,0 m (ngắn 8,0 m, lệch phải 0,4 m)", _report().text())


func test_text_miss_far(t: Checks) -> void:
	var ground := FlightResult.Outcome.GROUND
	for row: Array in [
		[Vector3(80, 0, 171), "Cách Đỏ 2: 23 m (ngắn 20 m, lệch phải 11 m)"],
		[Vector3(120, 0, 149), "Cách Đỏ 2: 23 m (xa 20 m, lệch trái 11 m)"],
		[Vector3(105.2, 0, 160), "Cách Đỏ 2: 5,2 m (xa 5,2 m)"],
		[Vector3(100, 0, 160), "Cách Đỏ 2: 0,0 m"],
		[Vector3(100.04, 0, 160.04), "Cách Đỏ 2: 0,1 m"]]:
		var r := _report(ground, row[0])
		t.ok(r.text() == row[1], r.text())
	var short := _report(ground, Vector3(80, 0, 171))
	t.near(short.long, -20.0, 1e-3, "ngắn")
	t.near(short.right, 11.0, 1e-3, "phải")


## Trừ dưới nửa điểm thì coi như trượt, máy bị hạ thì luôn phải báo.
func test_text_tiny_damage(t: Checks) -> void:
	var r := _report()
	var machine := _machine(Vector2.ZERO, 2)
	r.add_hit(machine, 0.4, ShotReport.Cause.SPLASH)
	t.ok(r.text() == "Cách Đỏ 2: 8,0 m (ngắn 8,0 m, lệch phải 0,4 m)", r.text())
	r.add_hit(_machine(Vector2.ZERO, 3), 0.5, ShotReport.Cause.SPLASH)
	t.ok(r.text() == "Đá văng trúng Đỏ 3, trừ 1", r.text())
	r = _report()
	r.add_hit(_down(machine), 0.4, ShotReport.Cause.SPLASH)
	t.ok(r.text() == "Đá văng trúng Đỏ 2, phá hủy!", r.text())


func test_text_out_of_map(t: Checks) -> void:
	for outcome: FlightResult.Outcome in [FlightResult.Outcome.OUT_OF_MAP, FlightResult.Outcome.TIMEOUT]:
		var r := _report(outcome)
		t.ok(r.out_of_map and r.text() == "Đạn bay ra khỏi bản đồ", r.text())
		r.add_slide(_down(_machine(Vector2.ZERO, 1, MachineState.Side.BLUE)))
		t.ok(r.text() == "Đạn bay ra khỏi bản đồ. Đất sụt, Xanh 1 đổ!", r.text())


func test_machine_outcome_is_on_the_map(t: Checks) -> void:
	var r := _report(FlightResult.Outcome.MACHINE)
	t.ok(not r.out_of_map, "chạm máy là còn trong bản đồ")
	t.near(r.miss, 8.01, 0.01, "vẫn đo sai lệch")


func test_nearest_is_a_standing_enemy(t: Checks) -> void:
	var shooter := _machine(Vector2(0, 160), 1, MachineState.Side.BLUE)
	var friend := _machine(Vector2(200, 160), 2, MachineState.Side.BLUE)
	var fallen := _down(_machine(Vector2(202, 160), 1))
	var far := _machine(Vector2(260, 160), 2)
	var near := _machine(Vector2(215, 160), 3)
	var flight := FlightResult.new()
	flight.outcome = FlightResult.Outcome.GROUND
	flight.end_position = Vector3(200, 0, 160)
	var r := ShotReport.make(shooter, [shooter, friend, fallen, far, near], flight)
	t.ok(r.nearest == near, "gần nhất trong các máy địch còn đứng")
	t.near(r.long, -15.0, 1e-3, "đo tới máy đó")
	near.standing = false
	t.ok(r.nearest == near, "máy đổ sau khi bắn không đổi câu báo")
	r = ShotReport.make(shooter, [shooter, friend, fallen], flight)
	t.ok(r.nearest == null and r.text() == "Không trúng máy nào", r.text())
