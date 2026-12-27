extends RefCounted

var c := Tuning.new()


func _hit(f: TerrainField, x: float, times: int) -> SoilSettler:
	var s := SoilSettler.new(f, c)
	for i in times:
		f.dig_crater(Vector2(x, 185), 120000.0, c)   # R khoảng 4,7 m
		s.begin()
		while not s.step(1000.0): pass
	return s


func test_untouched_ground_stays(t: Checks) -> void:
	var f := TrainingMap.build(); var before := f.heights.duplicate()
	f.dirty = Rect2i(0, 0, 513, 321)
	var s := SoilSettler.new(f, c); s.begin()
	t.ok(s.finish(5000.0) and f.heights == before, "đồi tự nhiên không tự sụt")


func test_settles_and_keeps_volume(t: Checks) -> void:
	var f := TrainingMap.build(); var before := f.volume()
	var s := _hit(f, 333.0, 1)
	t.ok(s.sweeps > 20 and s.sweeps < 1500, "số vòng %d" % s.sweeps)
	t.near(f.volume(), before, 1.0, "giữ thể tích, sai dưới 1 m3")


func test_no_slope_over_limit(t: Checks) -> void:
	var f := TrainingMap.build(); _hit(f, 333.0, 1)
	var bad := 0
	for z in range(130, 240):
		for x in range(280, 420):
			var i := z * 513 + x
			for j: int in [i + 1, i + 513]:
				var hi := i if f.heights[i] > f.heights[j] else j
				var limit := lerpf(tan(deg_to_rad(c.angle_grass)), tan(deg_to_rad(c.angle_loose)), f.looseness[hi])
				if absf(f.heights[i] - f.heights[j]) > limit + 0.03 \
						and f.heights[hi] - f.bedrock[hi] > 0.01: bad += 1
	t.ok(bad == 0, "còn %d chỗ quá dốc" % bad)


func test_slide_does_not_take_whole_hill(t: Checks) -> void:
	var f := TrainingMap.build(); var before := f.heights.duplicate()
	_hit(f, 318.0, 1)
	var moved := 0
	for i in before.size():
		if absf(f.heights[i] - before[i]) > 0.3: moved += 1
	t.ok(moved > 100 and moved < 600, "vùng đổi %d m2" % moved)


func test_budget_does_not_change_result(t: Checks) -> void:
	var a := TrainingMap.build(); var b := TrainingMap.build()
	for f: TerrainField in [a, b]: f.dig_crater(Vector2(333, 185), 120000.0, c)
	var s := SoilSettler.new(a, c); s.begin()
	while not s.step(0.0): pass          # mỗi lần đúng một vòng
	var q := SoilSettler.new(b, c); q.begin(); q.finish(5000.0)
	t.ok(a.heights == b.heights, "xem nhanh cho cùng kết quả")


## Đất phẳng ở cao độ 0, đá gốc sâu 12 m.
func _flat() -> TerrainField:
	var f := TerrainField.new(); f.set_bedrock(12.0)
	return f


## Dựng một cột đất tơi cao 8 m và đánh dấu đúng một điểm đó.
func _spike(f: TerrainField, x: int, z: int) -> void:
	f.heights[z * 513 + x] = 8.0
	f.looseness[z * 513 + x] = 1.0
	f._mark(Rect2i(x, z, 1, 1))


## Số cặp kề (ngang, dọc, chéo) còn quá dốc trên cả lưới.
func _steep_pairs(f: TerrainField) -> int:
	var bad := 0
	for z in 321:
		for x in 513:
			var i := z * 513 + x
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
				if x + step.x < 0 or x + step.x > 512 or z + step.y > 320:
					continue
				var j := i + step.y * 513 + step.x
				var hi := i if f.heights[i] > f.heights[j] else j
				var limit := lerpf(tan(deg_to_rad(c.angle_grass)), tan(deg_to_rad(c.angle_loose)), f.looseness[hi])
				if absf(f.heights[i] - f.heights[j]) > (limit + 0.03) * Vector2(step).length():
					bad += 1
	return bad


func test_nothing_to_do(t: Checks) -> void:
	var s := SoilSettler.new(_flat(), c)
	t.ok(s.settled, "mới tạo thì đã yên")
	s.begin()
	t.ok(s.settled and s.step(0.0) and s.sweeps == 0, "không có vùng đổi thì không quét")


func test_begin_takes_dirty(t: Checks) -> void:
	var f := _flat(); _spike(f, 100, 100)
	var s := SoilSettler.new(f, c); s.begin()
	t.ok(not f.dirty.has_area() and not s.settled, "nhận vùng đổi và xóa dấu")


func test_spreads_every_way_from_one_point(t: Checks) -> void:
	var f := _flat(); _spike(f, 100, 100)
	var s := SoilSettler.new(f, c); s.begin(); s.finish(5000.0)
	for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		t.ok(f.heights[(100 + side.y) * 513 + 100 + side.x] > 0.1, "đất tràn về %s" % side)
	t.ok(_steep_pairs(f) == 0, "không còn chỗ quá dốc")
	t.near(f.volume(), 8.0, 0.01, "giữ thể tích")


func test_grid_edges_do_not_wrap(t: Checks) -> void:
	var f := _flat()
	var at: Array[Vector2i] = [Vector2i(0, 0), Vector2i(512, 0), Vector2i(0, 320),
		Vector2i(512, 320), Vector2i(512, 100), Vector2i(0, 200), Vector2i(250, 320)]
	for p in at:
		_spike(f, p.x, p.y)
	var s := SoilSettler.new(f, c); s.begin()
	t.ok(s.finish(30000.0), "yên")
	t.ok(_steep_pairs(f) == 0, "mép lưới cũng hết quá dốc")
	t.near(f.volume(), 8.0 * at.size(), 0.05, "giữ thể tích ở mép")
	t.ok(f.heights[101 * 513] == 0.0 and f.heights[199 * 513 + 512] == 0.0, "không tràn sang hàng khác")


func test_begin_keeps_unfinished_area(t: Checks) -> void:
	var f := _flat(); _spike(f, 100, 100)
	var s := SoilSettler.new(f, c); s.begin()
	t.ok(not s.step(0.0), "một vòng chưa đủ yên")
	_spike(f, 400, 250); s.begin()
	t.ok(s.sweeps == 0, "đếm vòng lại từ đầu")
	s.finish(30000.0)
	t.ok(_steep_pairs(f) == 0, "cả chỗ cũ lẫn chỗ mới đều yên")


func test_begin_without_change_keeps_unfinished_area(t: Checks) -> void:
	var f := _flat(); _spike(f, 100, 100)
	var s := SoilSettler.new(f, c); s.begin(); s.step(0.0)
	s.begin()
	t.ok(not s.settled, "chưa yên thì vẫn làm tiếp")
	s.finish(5000.0)
	t.ok(_steep_pairs(f) == 0, "yên hẳn")


func test_step_stops_at_max_sweeps(t: Checks) -> void:
	var f := _flat(); _spike(f, 100, 100)
	var s := SoilSettler.new(f, c); s.begin()
	t.ok(not s.step(5000.0, 3) and s.sweeps == 3, "dừng sau 3 vòng, đếm được %d" % s.sweeps)
