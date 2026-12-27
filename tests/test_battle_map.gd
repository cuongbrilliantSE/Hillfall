extends RefCounted


func test_symmetric(t: Checks) -> void:
	var f := BattleMap.build(Tuning.new())
	for p: Vector2i in [Vector2i(52, 66), Vector2i(212, 84), Vector2i(130, 200), Vector2i(0, 0)]:
		t.near(f.height_at(p.x, p.y), f.height_at(512 - p.x, 320 - p.y), 1e-3, str(p))


func test_soil_stays_put(t: Checks) -> void:
	var c := Tuning.new(); var f := BattleMap.build(c); var before := f.heights.duplicate()
	f.dirty = Rect2i(0, 0, 513, 321)
	var s := SoilSettler.new(f, c); s.begin(); s.finish(5000)
	t.ok(f.heights == before, "chưa bắn thì không sụt")


func test_bedrock_follows_tuning(t: Checks) -> void:
	var c := Tuning.new(); c.soil_depth = 5.0
	t.near(BattleMap.build(c).soil_depth_at(212.0, 84.0), 5.0, 1e-3, "bản đồ trận")
	t.near(TrainingMap.build(c).soil_depth_at(180.0, 110.0), 5.0, 1e-3, "bản đồ tập")


func test_machines(t: Checks) -> void:
	var c := Tuning.new(); var m := BattleMap.machines(BattleMap.build(c), c)
	t.ok(m.size() == 10, "mười máy")
	for i in 10:
		t.ok(m[i].side == i / 5 and m[i].number == i % 5 + 1, m[i].label())
		t.ok((m[i].kind == MachineState.Kind.BALLISTA) == (i % 5 >= 3), "loại máy")
		t.ok(m[i].standing and absf(m[i].tilt_forward_deg()) < 0.01, "đã kê phẳng")


func test_positions_and_facing(t: Checks) -> void:
	var c := Tuning.new(); var m := BattleMap.machines(BattleMap.build(c), c)
	var blue: Array[Vector2] = [Vector2(63, 66), Vector2(40, 162), Vector2(67, 250),
		Vector2(128, 118), Vector2(122, 208)]
	for i in 5:
		t.ok(m[i].xz == blue[i] and m[i].facing == 0.0, m[i].label())
		t.ok(m[i + 5].xz == Vector2(512, 320) - blue[i] and m[i + 5].facing == 180.0, m[i + 5].label())


func test_blue_1_topples_at_hill_edge(t: Checks) -> void:
	_check_edge(t, 0)


func test_blue_3_topples_at_hill_edge(t: Checks) -> void:
	_check_edge(t, 2)


## Ba hố đá 185 kJ cùng một điểm cách máy 8 m về phía trước.
func _check_edge(t: Checks, index: int) -> void:
	var c := Tuning.new()
	var f := BattleMap.build(c)
	var m := BattleMap.machines(f, c)[index]
	var s := SoilSettler.new(f, c)
	t.ok(not m.check_topple(), "chưa bắn thì còn đứng")
	for i in 3:
		if not m.standing:
			break
		f.dig_crater(m.xz + Vector2(8, 0), 185000.0, c)
		s.begin()
		t.ok(s.finish(5000), "đất yên")
		m.check_topple()
	t.ok(not m.standing, "%s phải đổ trong ba phát" % m.label())
