extends RefCounted

var c := Tuning.new()


func test_crater_size(t: Checks) -> void:
	var f := TrainingMap.build()
	t.near(f.dig_crater(Vector2(300, 60), 190000.0, c), 5.5, 1e-3, "bán kính chuẩn")
	t.near(f.dig_crater(Vector2(300, 260), 1.0, c), 2.0, 1e-3, "bán kính nhỏ nhất")


func test_crater_shape_and_volume(t: Checks) -> void:
	var f := TrainingMap.build()
	var before := f.volume(); var h := f.height_at(300, 60)
	f.dig_crater(Vector2(300, 60), 190000.0, c)
	t.near(f.height_at(300, 60), h - 2.2, 0.06, "sâu 0,4 R")
	t.ok(f.height_at(307, 60) > TrainingMap.build().height_at(307, 60) + 0.2, "có vành")
	t.near(f.volume(), before, 1.0, "giữ thể tích, sai dưới 1 m3")
	t.near(f.looseness_at(308, 60), 1.0, 1e-4, "đất tơi quanh hố")
	t.near(f.looseness_at(310, 60), 0.0, 1e-4, "ngoài xa không đổi")


func test_crater_stops_at_bedrock(t: Checks) -> void:
	var f := TrainingMap.build()
	for i in 20: f.dig_crater(Vector2(300, 60), 190000.0, c)
	for i in f.heights.size():
		if f.heights[i] < f.bedrock[i] - 1e-3: t.ok(false, "đào thủng đá gốc")
	t.ok(true, "đã đào 20 lần")


func test_crater_at_corners(t: Checks) -> void:
	var f := TrainingMap.build()
	for at: Vector2 in [Vector2(0, 0), Vector2(512, 320), Vector2(512, 0), Vector2(1, 319)]:
		t.near(f.dig_crater(at, 190000.0, c), 5.5, 1e-3, "sát mép")
	t.ok(f.heights.size() == 513 * 321, "mảng không đổi cỡ")


func test_press_tilts_back(t: Checks) -> void:
	var f := TerrainField.new()
	f.press(Vector2(100, 100), 0.0, 0.2)
	t.near(f.height_at(97, 100), -0.3, 0.02, "phía sau lún 1,5 lần")
	t.near(f.height_at(103, 100), -0.1, 0.02, "phía trước lún 0,5 lần")
	t.near(f.height_at(110, 100), 0.0, 1e-4, "ngoài chân máy không đổi")


func test_press_follows_yaw(t: Checks) -> void:
	var f := TerrainField.new()
	f.press(Vector2(100, 100), 90.0, 0.2)
	t.near(f.height_at(100, 97), -0.3, 0.02, "bắn về +z thì phía -z lún nhiều")


func test_crater_keeps_volume_at_edge(t: Checks) -> void:
	var f := TrainingMap.build()
	var before := f.volume()
	f.dig_crater(Vector2(0, 0), 190000.0, c)
	t.near(f.volume(), before, 1.0, "giữ thể tích ở góc bản đồ")


func test_press_stops_at_bedrock(t: Checks) -> void:
	var f := TerrainField.new()
	f.set_bedrock(0.1)
	f.press(Vector2(100, 100), 0.0, 0.5)
	t.near(f.height_at(97, 100), -0.1, 1e-4, "không lún quá đá gốc")


func test_soil_depth(t: Checks) -> void:
	var f := TrainingMap.build()
	t.near(f.soil_depth_at(300, 60), 12.0, 1e-4, "lớp đất 12 m")
	f.set_bedrock(0.05)
	t.near(f.soil_depth_at(300, 60), 0.0, 1e-6, "mỏng dưới 0,1 m coi là đá")


func test_shake(t: Checks) -> void:
	var f := TerrainField.new()
	f.shake(Vector2(100, 100), 0.6, 6.0)
	t.near(f.looseness_at(106, 100), 0.6, 1e-4, "trong bán kính")
	t.near(f.looseness_at(107, 100), 0.0, 1e-4, "ngoài bán kính")
	f.shake(Vector2(100, 100), 0.6, 6.0)
	t.near(f.looseness_at(100, 100), 1.0, 1e-4, "không quá 1")


func test_dirty_grows(t: Checks) -> void:
	var f := TerrainField.new()
	t.ok(not f.dirty.has_area(), "đất mới chưa cần tính")
	f.shake(Vector2(100, 100), 0.1, 6.0)
	t.ok(f.dirty == Rect2i(94, 94, 13, 13), "vùng rung, đo được %s" % f.dirty)
	f.press(Vector2(200, 100), 0.0, 0.2)
	t.ok(f.dirty.has_point(Vector2i(94, 94)) and f.dirty.has_point(Vector2i(204, 102)),
		"gộp thêm vùng lún")
	f.dig_crater(Vector2(0, 319.5), 190000.0, c)
	t.ok(f.dirty.position.x == 0 and f.dirty.end.y == 321, "gộp hố và cắt theo lưới")
	t.ok(f.dirty.has_point(Vector2i(8, 319)), "phủ hết đất tơi 1,6 R")


## Vành cao một mức thì mép ngoài thành bậc răng cưa trên lưới 1 m.
func test_crater_rim_tapers_outwards(t: Checks) -> void:
	var f := TerrainField.new()
	f.dig_crater(Vector2(100, 100), 190000.0, c)
	t.ok(f.height_at(106, 100) > f.height_at(107, 100) and f.height_at(107, 100) > f.height_at(108, 100),
		"thấp dần ra ngoài")
	var step := 0.0
	for z in range(85, 116):
		for x in range(85, 116):
			for next: Vector2i in [Vector2i(x + 1, z), Vector2i(x, z + 1)]:
				if minf(Vector2(x, z).distance_to(Vector2(100, 100)), Vector2(next).distance_to(Vector2(100, 100))) > 6.5:
					step = maxf(step, absf(f.height_at(x, z) - f.height_at(next.x, next.y)))
	t.ok(step < 0.55, "bậc lớn nhất trên vành %.2f m" % step)
	t.near(f.height_at(109, 100), 0.0, 1e-4, "hết vành ở 1,6 R")


## Đất ẩm bám nhau: một phát trên đất bằng không làm trơ đất ra xa, trên sườn cũng không trôi cả mảng như cát.
func test_bare_soil_stays_near_the_crater(t: Checks) -> void:
	for row: Array in [[Vector2(400, 300), 260, 10.0], [Vector2(212, 122), 400, 20.0]]:
		var f := BattleMap.build(c)
		var radius := f.dig_crater(row[0], 190000.0, c)
		var settler := SoilSettler.new(f, c)
		settler.begin()
		settler.finish(5000.0)
		var bare := 0
		var reach := 0.0
		for z in TerrainField.SIZE_Z:
			for x in TerrainField.SIZE_X:
				if f.looseness[z * TerrainField.SIZE_X + x] > 0.3:
					bare += 1
					reach = maxf(reach, Vector2(x, z).distance_to(row[0]))
		t.ok(bare > PI * radius * radius and bare < row[1] and reach < row[2], "%s: đất tơi %d m2, xa nhất %.0f m" % [row[0], bare, reach])
