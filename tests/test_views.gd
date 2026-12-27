extends RefCounted


func test_height_image(t: Checks) -> void:
	var f := TrainingMap.build()
	var img := TerrainView.height_image(f)
	t.ok(img.get_size() == Vector2i(513, 321), "kích thước")
	t.near(img.get_pixel(350, 185).r, f.height_at(350, 185), 1e-4, "đúng độ cao, đúng chiều")


func test_looseness_image(t: Checks) -> void:
	var f := TrainingMap.build()
	f.dig_crater(Vector2(300, 60), 190000.0, Tuning.new())
	t.near(TerrainView.looseness_image(f).get_pixel(300, 60).r, 1.0, 1e-4, "đất tơi")


## Máy trên dốc nghiêng `deg` độ về phía +x, đất mềm không đánh dấu.
func _machine_on_slope(deg: float) -> Array:
	var c := Tuning.new()
	var f := TerrainField.new()
	for z in TerrainField.SIZE_Z:
		for x in TerrainField.SIZE_X:
			f.heights[z * TerrainField.SIZE_X + x] = -tan(deg_to_rad(deg)) * x
	var state := MachineState.new(Vector2(100, 100), 90.0, f, c)
	var machine := Machine.new(MachineState.Kind.TREBUCHET, Color.BLUE)
	machine.apply(state, f)
	return [machine, state, f]


## Khoảng hở nhỏ nhất giữa máy và mặt đất.
func _clearance(machine: Machine, f: TerrainField) -> float:
	var lowest := INF
	for point in machine._shape.contact_points():
		var p := machine.transform * point
		lowest = minf(lowest, p.y - f.height_at(p.x, p.z))
	return lowest


func test_machine_falls_downhill_and_rests(t: Checks) -> void:
	for deg: float in [0.0, 25.0]:
		for direction: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2(0.6, 0.8)]:
			var made := _machine_on_slope(deg)
			var machine: Machine = made[0]
			machine.fall(direction)
			machine._process(0.4)
			var half := machine.basis.y.y
			machine._process(0.5)
			var up := machine.basis.y
			t.ok(Vector2(up.x, up.z).dot(direction) > 0.5, "ngã về %s, trục đứng %s" % [direction, up])
			t.ok(up.y < half and up.y < 0.5, "nằm xuống dần")
			t.near(_clearance(machine, made[2]), 0.0, 0.02, "chạm đất, không treo, không chìm")
			machine.free()


func test_fall_runs_once(t: Checks) -> void:
	var made := _machine_on_slope(0.0)
	var machine: Machine = made[0]
	machine.fall(Vector2.RIGHT)
	machine._process(1.0)
	var pose := machine.transform
	machine.fall(Vector2.LEFT)
	machine._process(1.0)
	machine.apply(made[1], made[2])
	t.ok(machine.transform.is_equal_approx(pose), "vẫn nằm như cũ")
	machine.free()


func test_dust_limits(t: Checks) -> void:
	var dust := DustView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(dust)
	dust.burst(Vector3(1, 2, 3), 6.0)
	t.ok(dust._particles.amount <= 60 and dust._particles.lifetime <= 2.0, "ít hạt, tan nhanh")
	t.ok(dust._particles.position == Vector3(1, 2, 3) and dust._particles.emitting, "bùng ở chỗ rơi")
	dust.free()


## Ống gió phải thấy được từ mọi phía, kể cả khi nhìn dọc theo gió.
func test_flag_has_width_from_every_side(t: Checks) -> void:
	var machine := Machine.new(MachineState.Kind.TREBUCHET, Color.BLUE)
	var cloth: MeshInstance3D = machine.flag.get_child(0)
	var box := (cloth.transform * cloth.get_aabb()).size
	t.ok(minf(box.x, minf(box.y, box.z)) > 1.5, "bề nào cũng dày, đo được %s" % box)
	t.ok(box.x > box.y * 1.5, "dài theo hướng gió")
	machine.free()


## Đỉnh đất nhô lên giữa bốn chân: máy đứng chìm giữa, bắt đầu ngã không được nảy lên.
func test_fall_starts_from_the_standing_pose(t: Checks) -> void:
	var made := _machine_on_slope(0.0)
	var machine: Machine = made[0]
	var f: TerrainField = made[2]
	for x in range(90, 111):
		f.heights[100 * TerrainField.SIZE_X + x] = 1.0
	machine.apply(made[1], f)
	var standing := machine.transform
	machine.fall(Vector2.RIGHT)
	machine._process(0.0)
	t.ok(machine.transform.is_equal_approx(standing), "ngã từ đúng chỗ đang đứng: %s, %s" % [machine.transform, standing])
	machine._process(1.0)
	t.near(_clearance(machine, f), 0.0, 0.02, "nằm chạm đất")
	machine.free()
