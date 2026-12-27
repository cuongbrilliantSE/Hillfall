extends RefCounted

var c := Tuning.new()


func test_interpolation(t: Checks) -> void:
	var f := TerrainField.new()
	f.heights[0] = 0.0
	f.heights[1] = 2.0
	f.heights[513] = 4.0
	f.heights[514] = 6.0
	t.near(f.height_at(0.5, 0.5), 3.0, 1e-4, "giữa ô")
	t.near(f.height_at(-9.0, -9.0), 0.0, 1e-4, "ngoài mép")
	t.ok(f.bounds() == Rect2(0, 0, 512, 320), "kích thước")


func test_natural_slopes(t: Checks) -> void:
	var f := TrainingMap.build()
	var steepest := 0.0
	for z in range(1, 320):
		for x in range(1, 512):
			steepest = maxf(steepest, f.slope_deg_at(x, z))
	t.ok(steepest <= 45.0, "đồi không quá 45 độ, đo được %.1f" % steepest)
	t.ok(steepest > 30.0, "phải có đồi thật, đo được %.1f" % steepest)


func test_map_is_repeatable(t: Checks) -> void:
	t.ok(TrainingMap.build().heights == TrainingMap.build().heights, "giống nhau mỗi lần")


func test_hill_stops_stone(t: Checks) -> void:
	var f := TerrainField.new()
	for z in 321:
		for x in range(100, 140):
			f.heights[z * 513 + x] = 80.0
	var r := Ballistics.fly(Vector3(20, 5, 160), Vector3(50, 20, 0), Vector3.ZERO, 0.0,
		f.height_at, f.bounds(), c)
	t.ok(r.end_position.x < 101.0, "không xuyên đồi")


func test_target_is_reachable(t: Checks) -> void:
	var f := TrainingMap.build()
	var m := TrainingMap.MACHINE_XZ
	var g := TrainingMap.ENEMY_XZ
	var from := Vector3(m.x, f.height_at(m.x, m.y) + c.release_height, m.y)
	var yaw := rad_to_deg((g - m).angle())
	var k := Ballistics.drag_k(100.0, 2600.0, 0.47, 1.2)
	var enemy := MachineState.new(g, 180.0, f, c)
	var hits := 0
	for p in 101:
		var cw := lerpf(c.counterweight_min, c.counterweight_max, p / 100.0)
		var v := Ballistics.direction(45.0, yaw) * Ballistics.launch_speed(cw, 100.0, c)
		if Ballistics.fly(from, v, Vector3.ZERO, k, f.height_at, f.bounds(), c, [enemy.hit_box()]).hit_index == 0:
			hits += 1
	t.ok(hits > 0, "có mức lực trúng máy địch")
