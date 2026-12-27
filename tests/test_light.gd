extends RefCounted
## Đường mòn, sương, nắng và mây của bàn chơi.

var c := Tuning.new()


func _segment_distance(at: Vector2) -> float:
	var closest := INF
	for path in BattleMap.PATHS:
		for i in path.size() - 1:
			closest = minf(closest, at.distance_to(Geometry2D.get_closest_point_to_segment(at, path[i], path[i + 1])))
	return closest


func _light(high: bool) -> BoardLight:
	var light := BoardLight.new()
	light.setup(high)
	return light


func _sun(light: BoardLight) -> DirectionalLight3D:
	return light.find_children("*", "DirectionalLight3D", true, false)[0]


func _environment(light: BoardLight) -> Environment:
	return light.find_children("*", "WorldEnvironment", true, false)[0].environment


func test_paths_stay_on_the_map(t: Checks) -> void:
	var bounds := BattleMap.build(c).bounds()
	t.ok(BattleMap.PATHS.size() >= 2, "có đường mòn")
	for path in BattleMap.PATHS:
		t.ok(path.size() >= 2, "đường có ít nhất hai điểm")
		var twin := PackedVector2Array()
		for at in path:
			t.ok(bounds.has_point(at), "%s nằm trong bản đồ" % at)
			twin.append(BattleMap.mirror(at))
		t.ok(BattleMap.PATHS.any(func(other: PackedVector2Array) -> bool:
			return _same_path(other, twin)), "đường từ %s có bản đối xứng" % path[0])
	for machine in BattleMap.machines(BattleMap.build(c), c):
		t.ok(_segment_distance(machine.xz) < 1.0, "đường tới %s" % machine.label())


## Cùng các điểm, đi xuôi hay ngược đều được.
func _same_path(first: PackedVector2Array, second: PackedVector2Array) -> bool:
	var back := second.duplicate()
	back.reverse()
	for other: PackedVector2Array in [second, back]:
		if first.size() == other.size() and range(first.size()).all(func(i: int) -> bool:
				return first[i].distance_to(other[i]) < 0.01):
			return true
	return false


func test_layout_keeps_paths_clear(t: Checks) -> void:
	var field := BattleMap.build(c)
	var items := PropsLayout.build(field, BattleMap.machines(field, c))
	var closest := INF
	for item in items:
		closest = minf(closest, _segment_distance(item.at))
	t.ok(closest >= 3.0, "vật gần đường nhất cách %.2f m" % closest)
	var trees := items.filter(func(item: Dictionary) -> bool: return item.kind in PropsLayout.TREE_KINDS).size()
	t.ok(trees >= 4000 and items.size() - trees == 350, "%d cây, %d đá" % [trees, items.size() - trees])


func test_path_image_matches_paths(t: Checks) -> void:
	var image := TerrainView.path_image()
	t.ok(image.get_size() == Vector2i(TerrainField.SIZE_X, TerrainField.SIZE_Z), "một điểm ảnh mỗi điểm lưới")
	for path in BattleMap.PATHS:
		for at in path:
			t.near(image.get_pixelv(Vector2i(at.round())).r, 1.0, 1e-3, "giữa đường %s" % at)
	var far := 0
	var wrong := 0
	for z in range(0, TerrainField.SIZE_Z, 5):
		for x in range(0, TerrainField.SIZE_X, 5):
			if _segment_distance(Vector2(x, z)) >= 6.0:
				far += 1
				wrong += 0 if image.get_pixel(x, z).r == 0.0 else 1
	t.ok(far > 1000 and wrong == 0, "%d điểm cách đường 6 m, %d điểm vẫn có màu đường" % [far, wrong])


func test_fog_is_light(t: Checks) -> void:
	for high: bool in [true, false]:
		var light := _light(high)
		var environment := _environment(light)
		t.ok(environment.fog_enabled, "có sương")
		t.ok(environment.fog_density > 0.0 and environment.fog_density <= 0.0005, "mật độ %s" % environment.fog_density)
		t.ok(_sun(light).shadow_enabled == high, "bóng khi mức cao là %s" % high)
		t.ok(light.clouds_shown() == high, "mây khi mức cao là %s" % high)
		light.free()


## Bảng cài đặt đổi mức giữa trận, theo cả hai chiều.
func test_setup_again_switches_level(t: Checks) -> void:
	var light := _light(true)
	var nodes := light.find_children("*", "", true, false).size()
	for high: bool in [false, true, true, false]:
		light.setup(high)
		t.ok(_sun(light).shadow_enabled == high and light.clouds_shown() == high, "đổi sang mức cao %s" % high)
		t.ok(light.find_children("*", "", true, false).size() == nodes, "không sinh thêm nút")
	light.free()


## Mây thấp hơn mép khung và nằm ngoài bàn, nên không thể chen giữa camera và vật trên bàn.
func test_clouds_stay_outside_the_board(t: Checks) -> void:
	var bounds := BattleMap.build(c).bounds()
	var light := _light(true)
	t.ok(not light.cloud_boxes().is_empty(), "có mây")
	for box in light.cloud_boxes():
		t.ok(box.end.y <= 0.0, "đỉnh mây cao %.1f m" % box.end.y)
		t.ok(not Rect2(box.position.x, box.position.z, box.size.x, box.size.z).intersects(bounds.grow(10.0)),
			"mây ở %s lấn vào bàn" % box)
	light.free()
