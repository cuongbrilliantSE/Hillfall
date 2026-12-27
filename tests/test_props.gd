extends RefCounted
## Cây và đá: rải đều hai phe, chừa máy, thành và làng, đi theo đất động.

const TREES: Array[StringName] = [&"pine_a", &"pine_b", &"round_tree", &"sapling", &"bush"]
const PINES: Array[StringName] = [&"pine_a", &"pine_b"]
const ROCKS: Array[StringName] = [&"rock_a", &"rock_b", &"rock_c", &"rock_d"]

## Bề rộng của tán lấy ở chừng này độ cao.
const WIDTH_STEPS := 12
## Số điểm trên máy phe mình và trên máy địch mà cây của bố trí cũ (1500 cây) che mất.
const OLD_HIDDEN: Array[int] = [2, 22]

var c := Tuning.new()
var _known_widths: Dictionary[Mesh, PackedFloat32Array] = {}


## [đất trận đấu, danh sách cây đá, PropsView đã dựng].
func _made() -> Array:
	var field := BattleMap.build(c)
	var items := PropsLayout.build(field, BattleMap.machines(field, c))
	var view := PropsView.new()
	view.setup(field, items)
	field.take_changed()
	return [field, items, view]


## Ô vuông cạnh `size` mét → các vật trong ô, để tìm vật gần nhau mà không phải so từng đôi.
func _cells(items: Array[Dictionary], size: float) -> Dictionary[Vector2i, Array]:
	var cells: Dictionary[Vector2i, Array] = {}
	for item in items:
		cells.get_or_add(Vector2i((item.at / size).floor()), []).append(item)
	return cells


## Các vật ở ô của `at` và tám ô quanh nó.
func _around(cells: Dictionary[Vector2i, Array], size: float, at: Vector2) -> Array:
	var found := []
	var cell := Vector2i((at / size).floor())
	for z in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			found.append_array(cells.get(Vector2i(x, z), []))
	return found


## Vật có nhiều vật khác quanh nó nhất, trong 8 m.
func _thickest(items: Array[Dictionary]) -> Vector2:
	var cells := _cells(items, 8.0)
	var best := Vector2.ZERO
	var most := -1
	for i in range(0, items.size(), 5):
		var at: Vector2 = items[i].at
		var count := _around(cells, 8.0, at).filter(func(item: Dictionary) -> bool: return at.distance_to(item.at) < 8.0).size()
		if count > most:
			most = count
			best = at
	return best


func _settle(field: TerrainField) -> void:
	var settler := SoilSettler.new(field, c)
	settler.begin()
	settler.finish(5000.0)


## Khoảng lệch lớn nhất giữa gốc của các vật còn lại và mặt đất.
func _worst_gap(field: TerrainField, view: PropsView) -> float:
	var worst := 0.0
	for prop in view.props:
		if prop.state != PropsView.State.GONE:
			var at := prop.pose.origin
			worst = maxf(worst, absf(at.y - field.height_at(at.x, at.z)))
	return worst


func test_layout_counts(t: Checks) -> void:
	var field := BattleMap.build(c)
	var machines := BattleMap.machines(field, c)
	var items := PropsLayout.build(field, machines)
	var trees := items.filter(func(item: Dictionary) -> bool: return item.kind in TREES)
	var rocks := items.filter(func(item: Dictionary) -> bool: return item.kind in ROCKS)
	t.ok(trees.size() >= 4000, "%d cây" % trees.size())
	t.ok(rocks.size() == 350, "%d đá" % rocks.size())
	t.ok(items.size() == trees.size() + rocks.size(), "không có loại lạ")
	for kind in TREES:
		t.ok(trees.any(func(item: Dictionary) -> bool: return item.kind == kind), "có %s" % kind)
	t.ok(items == PropsLayout.build(field, machines), "gọi lại ra cùng danh sách")


## Bố trí giữ lại cho ván sau, nhưng đất khác hay máy khác thì phải tính lại; không ai sửa được bản đã giữ.
func test_layout_is_kept_for_the_same_ground(t: Checks) -> void:
	var field := BattleMap.build(c)
	var machines := BattleMap.machines(field, c)
	var items := PropsLayout.build(field, machines)
	var again := BattleMap.build(c)
	t.ok(is_same(items, PropsLayout.build(again, BattleMap.machines(again, c))), "ván sau dùng lại")
	t.ok(items.is_read_only() and items.all(func(item: Dictionary) -> bool: return item.is_read_only()), "không sửa được")
	again.dig_crater(Vector2(212, 122), 190000.0, c)
	var dug := PropsLayout.build(again, BattleMap.machines(again, c))
	t.ok(dug != items, "đất khác thì bố trí khác")
	var moved := BattleMap.machines(field, c)
	moved[0].xz += Vector2(12, 0)
	var shifted := PropsLayout.build(field, moved)
	t.ok(shifted != items and shifted != dug, "máy khác thì bố trí khác")
	t.ok(PropsLayout.build(field, machines) == items, "về đất cũ thì ra bố trí cũ")


func test_layout_keeps_machines_clear(t: Checks) -> void:
	var field := BattleMap.build(c)
	var machines := BattleMap.machines(field, c)
	var closest := INF
	var castle := INF
	var village := INF
	var inside := true
	for item in PropsLayout.build(field, machines):
		inside = inside and field.bounds().has_point(item.at)
		for machine in machines:
			closest = minf(closest, machine.xz.distance_to(item.at))
		for at: Vector2 in [BattleMap.CASTLE, BattleMap.mirror(BattleMap.CASTLE)]:
			castle = minf(castle, at.distance_to(item.at))
		for at: Vector2 in [BattleMap.VILLAGE, BattleMap.mirror(BattleMap.VILLAGE)]:
			village = minf(village, at.distance_to(item.at))
	t.ok(closest >= 18.0, "vật gần máy nhất cách %.2f m" % closest)
	t.ok(castle >= 18.0, "vật gần thành nhất cách %.2f m" % castle)
	t.ok(village >= 18.0, "vật gần giữa làng nhất cách %.2f m" % village)
	t.ok(BattleMap.CASTLE == Vector2(20, 110), "chỗ của thành")
	t.ok(inside, "mọi vật nằm trong bản đồ")


func test_layout_keeps_props_apart(t: Checks) -> void:
	var field := BattleMap.build(c)
	var items := PropsLayout.build(field, BattleMap.machines(field, c))
	var cells := _cells(items, 3.0)
	var closest := INF
	for item in items:
		for other: Dictionary in _around(cells, 3.0, item.at):
			if not is_same(other, item):
				closest = minf(closest, other.at.distance_to(item.at))
	t.ok(closest >= 2.0, "hai vật gần nhau nhất cách %.2f m" % closest)


## Đất dốc 45 độ khắp nơi không có chỗ cho cây: phải dừng và báo lỗi, không lặp mãi.
func test_layout_gives_up_when_nothing_fits(t: Checks) -> void:
	var field := TerrainField.new()
	for i in field.heights.size():
		field.heights[i] = i % TerrainField.SIZE_X
	# Lỗi ở đây là điều mong đợi, không in ra.
	Engine.print_error_messages = false
	var items := PropsLayout.build(field, [] as Array[MachineState])
	Engine.print_error_messages = true
	t.ok(items.size() == 350, "không có cây, đá vẫn đủ: %d" % items.size())


func test_layout_is_mirrored(t: Checks) -> void:
	var field := BattleMap.build(c)
	var items := PropsLayout.build(field, BattleMap.machines(field, c))
	var cells := _cells(items, 3.0)
	var alone := 0
	for item in items:
		var twin := BattleMap.mirror(item.at)
		if not _around(cells, 3.0, twin).any(func(other: Dictionary) -> bool:
				return other.kind == item.kind and twin.distance_to(other.at) < 0.01 and is_equal_approx(other.size, item.size)):
			alone += 1
	t.ok(alone == 0, "%d vật không có bản đối xứng" % alone)


func test_tree_heights(t: Checks) -> void:
	var made := _made()
	var view: PropsView = made[2]
	var lowest := INF
	var highest := 0.0
	for prop in view.props:
		if prop.kind in PINES:
			var tall: float = ModelLibrary.mesh(prop.kind, "Prop").get_aabb().end.y * prop.pose.basis.y.length()
			lowest = minf(lowest, tall)
			highest = maxf(highest, tall)
	t.ok(lowest >= 4.99 and highest <= 12.01, "cây cao từ %.2f tới %.2f m" % [lowest, highest])
	view.free()


func test_models_are_light(t: Checks) -> void:
	for kind in TREES + ROCKS:
		var count := _triangles(ModelLibrary.mesh(kind, "Prop"))
		t.ok(count > 0 and count <= (300 if kind in TREES else 200), "%s: %d tam giác" % [kind, count])
		if kind in TREES:
			var far := _triangles(ModelLibrary.mesh(kind, "Far"))
			t.ok(far > 0 and far <= count * 0.55 and far <= 120, "%s: nhìn xa %d tam giác" % [kind, far])


func _triangles(mesh: Mesh) -> int:
	return (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


## Màu trong game là màu đỉnh nhân ảnh lá: thân cây màu gỗ xám nâu chứ không đỏ, bụi cây cùng màu với cỏ,
## và thông thì tối và lạnh hơn bụi.
func test_trunks_and_bushes_are_muted(t: Checks) -> void:
	var sheet := Surfaces.texture(&"foliage").get_image()
	sheet.decompress()
	var needles := _shown(sheet, &"pine_a", false)
	var leaves := _shown(sheet, &"bush", false)
	for kind: StringName in [&"pine_a", &"pine_b", &"round_tree"]:
		var bark := _shown(sheet, kind, true)
		t.ok(bark.s < 0.3 and bark.r >= bark.b, "%s: thân ngả màu %s" % [kind, bark.to_html(false)])
	t.ok(leaves.s < 0.5 and leaves.g > leaves.r and leaves.r > leaves.b, "bụi màu %s" % leaves.to_html(false))
	t.ok(needles.g > needles.r and needles.v < leaves.v and needles.r / needles.b < leaves.r / leaves.b,
		"thông màu %s, bụi màu %s" % [needles.to_html(false), leaves.to_html(false)])


## Màu trung bình (sRGB) của vỏ cây, hoặc của lá, lấy ở giữa từng tam giác.
func _shown(sheet: Image, kind: StringName, bark: bool) -> Color:
	var arrays := ModelLibrary.mesh(kind, "Prop").surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var total := Color(0, 0, 0, 0)
	for i in range(0, indices.size(), 3):
		var uv := (uvs[indices[i]] + uvs[indices[i + 1]] + uvs[indices[i + 2]]) / 3.0
		# Ô vỏ cây ở góc dưới bên phải của ảnh lá.
		if (uv.x > 0.75 and uv.y > 0.75) != bark:
			continue
		var pixel := sheet.get_pixelv(Vector2i(uv * Vector2(sheet.get_size())))
		if pixel.a >= 0.5:
			var tint := (colors[indices[i]] + colors[indices[i + 1]] + colors[indices[i + 2]]) / 3.0
			total += Color(pixel.srgb_to_linear() * tint, 1.0)
	return Color(total / total.a, 1.0).linear_to_srgb()


## Có những mảng rừng kín, và đồi nào cũng có cây ở cả bốn phía sườn.
func test_forests_are_thick(t: Checks) -> void:
	var field := BattleMap.build(c)
	var items := PropsLayout.build(field, BattleMap.machines(field, c))
	var trees := items.filter(func(item: Dictionary) -> bool: return item.kind in TREES) as Array[Dictionary]
	var cells := _cells(trees, 10.0)
	var deep := 0
	for tree in trees:
		var at: Vector2 = tree.at
		var near := _around(cells, 10.0, at).filter(func(other: Dictionary) -> bool: return at.distance_to(other.at) <= 10.0).size() - 1
		deep += 1 if near >= 15 else 0
	t.ok(deep >= 1500, "%d cây có ít nhất 15 cây khác trong 10 m" % deep)
	for hill: Array in BattleMap.HILLS:
		var sides: Array[int] = [0, 0, 0, 0]
		for tree in trees:
			var out: Vector2 = tree.at - Vector2(hill[0], hill[1])
			if out.length() < hill[3] and out.length() > hill[4]:
				sides[(0 if out.x > 0.0 else 1) + (0 if out.y > 0.0 else 2)] += 1
		t.ok(sides.min() >= 8, "đồi ở (%d, %d): số cây bốn phía %s" % [hill[0], hill[1], sides])


## Đá lộ ra, tính theo cùng công thức với shader, không quá 15% diện tích mỗi đồi mà vẫn còn vài vách.
func test_hills_are_green(t: Checks) -> void:
	var field := BattleMap.build(c)
	var detail := TerrainView.detail_texture().get_image()
	var shown := 0.0
	for hill: Array in BattleMap.HILLS:
		var bare := 0.0
		var all := 0
		for z in range(maxi(int(hill[1] - hill[3]), 0), mini(int(hill[1] + hill[3]), TerrainField.SIZE_Z)):
			for x in range(maxi(int(hill[0] - hill[3]), 0), int(hill[0] + hill[3])):
				if Vector2(x - hill[0], z - hill[1]).length() < hill[3]:
					all += 1
					bare += TerrainView.stoniness(detail, Vector2(x, z), field.slope_deg_at(x, z))
		shown += bare
		t.ok(bare / all <= 0.15, "đồi ở (%d, %d): đá lộ %.1f%%" % [hill[0], hill[1], 100.0 * bare / all])
	t.ok(shown > 50.0, "vẫn còn vách đá: %.0f m2" % shown)


## Trên đường từ `eye` tới `target` có tán cây nào không, tán rộng như mô hình ở từng độ cao.
func _hides(trees: Array, eye: Vector3, target: Vector3) -> bool:
	var from := Vector2(eye.x, eye.z)
	var way := Vector2(target.x, target.z) - from
	for prop: PropsView.Prop in trees:
		var share := clampf((prop.at - from).dot(way) / way.length_squared(), 0.0, 1.0)
		var up := (lerpf(eye.y, target.y, share) - prop.ground) / prop.height
		if up < 1.0 and up > 0.0 and prop.at.distance_to(from + way * share) < _widths(prop.mesh)[int(up * WIDTH_STEPS)] * prop.upright.x.length():
			return true
	return false


## Đất có che `target` không: khi đó cây không làm xấu hơn được.
func _behind_ground(field: TerrainField, eye: Vector3, target: Vector3) -> bool:
	for i in range(1, int(eye.distance_to(target)) - 1):
		var at := target.move_toward(eye, i)
		if at.y < field.height_at(at.x, at.z):
			return true
	return false


## Nửa bề ngang của mô hình ở từng phần chiều cao, mét.
func _widths(mesh: Mesh) -> PackedFloat32Array:
	if mesh not in _known_widths:
		var widths := PackedFloat32Array()
		widths.resize(WIDTH_STEPS)
		var faces := mesh.get_faces()
		var high := mesh.get_aabb().end.y
		for i in range(0, faces.size(), 3):
			var out := 0.0
			var low := INF
			var top := -INF
			for corner in 3:
				var at := faces[i + corner]
				out = maxf(out, Vector2(at.x, at.z).length())
				low = minf(low, at.y)
				top = maxf(top, at.y)
			for k in range(clampi(int(low / high * WIDTH_STEPS), 0, WIDTH_STEPS - 1), clampi(int(top / high * WIDTH_STEPS), 0, WIDTH_STEPS - 1) + 1):
				widths[k] = maxf(widths[k], out)
		_known_widths[mesh] = widths
	return _known_widths[mesh]


## Bán kính tán, mét.
func _crown(prop: PropsView.Prop) -> float:
	return maxf(prop.box.size.x, prop.box.size.z) * 0.5 * prop.upright.x.length()


## Rừng chừa đường nhìn theo góc camera chép từ main.gd; góc đó đổi thì ở đây phải đổi theo.
func test_sight_uses_the_turn_camera(t: Checks) -> void:
	var used := (load("res://scripts/main.gd") as Script).get_script_constant_map()
	t.ok(used.LOOK_HEIGHT == Vector3.UP * PropsLayout.LOOK_HEIGHT, "camera ngắm cao %s" % used.LOOK_HEIGHT)
	t.ok(used.LOOK_PITCH == PropsLayout.LOOK_PITCH, "camera chúi %.0f độ" % used.LOOK_PITCH)


## Từ camera đầu lượt của mười máy, cây không che thân máy địch hay máy phe mình nhiều hơn trước
## khi trồng rừng (bố trí cũ: OLD_HIDDEN); camera không nằm trong tán.
func test_trees_keep_the_view(t: Checks) -> void:
	var main := await GameDriver.open()
	var field: TerrainField = main.flow.field
	var trees: Array = main._board._props.props.filter(func(prop: PropsView.Prop) -> bool: return prop.kind in TREES)
	# Máy phe mình, máy địch.
	var hidden: Array[int] = [0, 0]
	var seen: Array[int] = [0, 0]
	for side: MachineState.Side in [GameDriver.BLUE, GameDriver.RED]:
		if side == GameDriver.RED:
			GameDriver.end_turn(main)
		for number in range(1, 6):
			var machine := GameDriver.machine(main, side, number)
			main._select(machine)
			GameDriver.rest_camera(main)
			var camera: Camera3D = main.get_viewport().get_camera_3d()
			var eye := camera.position
			t.ok(not trees.any(func(prop: PropsView.Prop) -> bool:
				return eye.y < prop.ground + prop.height + 1.0 and prop.at.distance_to(Vector2(eye.x, eye.z)) < _crown(prop) + 1.0),
				"%s: camera không nằm trong tán" % machine.label())
			for other: MachineState in main.flow.state.machines:
				var body: Vector3 = main._board.machine_view(other).position
				var line := Vector2(body.x - eye.x, body.z - eye.z)
				var near := trees.filter(func(prop: PropsView.Prop) -> bool:
					var off: Vector2 = prop.at - Vector2(eye.x, eye.z)
					return absf(off.cross(line.normalized())) < 9.0 and off.dot(line) > 0.0 and off.length() < line.length())
				var who := 0 if other.side == side else 1
				for across: float in [-2.0, 0.0, 2.0]:
					for up: float in [1.5, 4.0, 7.0]:
						var target := body + camera.basis.x * across + Vector3.UP * up
						if not _behind_ground(field, eye, target):
							seen[who] += 1
							hidden[who] += 1 if _hides(near, eye, target) else 0
	for who in 2:
		t.ok(seen[who] >= 300 and hidden[who] <= OLD_HIDDEN[who],
			"%s: %d trên %d điểm bị cây che" % [["máy phe mình", "máy địch"][who], hidden[who], seen[who]])
	main.free()


func test_crater_removes_props(t: Checks) -> void:
	var made := _made()
	var field: TerrainField = made[0]
	var view: PropsView = made[2]
	var at := _thickest(made[1])
	var before := view.standing_count()
	var radius := field.dig_crater(at, 190000.0, c)
	view.clear_crater(at, radius)
	var inside := 0
	var gone := 0
	for prop in view.props:
		if prop.state == PropsView.State.GONE:
			gone += 1
			t.ok(prop.at.distance_to(at) <= radius, "chỉ vật trong hố mới mất")
		elif prop.at.distance_to(at) <= radius:
			inside += 1
	t.ok(inside == 0 and gone >= 3, "còn %d vật trong hố, mất %d" % [inside, gone])
	t.ok(view.standing_count() == before - gone, "đếm lại số vật đứng")
	view.refresh(field.take_changed())
	t.ok(view.props.filter(func(prop: PropsView.Prop) -> bool: return prop.state == PropsView.State.GONE).size() == gone,
		"vẽ lại đất không làm vật đã mất hiện lại")
	view.free()


## Mỗi cây có bản nhìn gần, nhìn xa và đổ bóng, và không hai cây nào chung một chỗ trong lô:
## cây đổ hay mất thì mọi bản cùng theo.
func test_trees_have_every_version(t: Checks) -> void:
	var view: PropsView = _made()[2]
	var seen: Dictionary[Array, bool] = {}
	var wrong := 0
	for prop in view.props:
		wrong += 0 if prop.batches.size() == (3 if prop.kind in TREES else 1) else 1
		for batch in prop.batches:
			wrong += 0 if prop.slot < batch.instance_count and [batch, prop.slot] not in seen else 1
			seen[[batch, prop.slot]] = true
	t.ok(wrong == 0, "%d vật thiếu bản hoặc trùng chỗ" % wrong)
	t.ok(view.props[0].batches[1].mesh == ModelLibrary.mesh(view.props[0].kind, "Far"), "bản thứ hai là bản nhìn xa")
	view.free()


## Các bản của một lô có chung hộp bao đủ chỗ cho cây đứng lẫn cây đổ: Godot đo tầm nhìn tới giữa hộp,
## nên hộp khác nhau thì có lúc cả lô không bản nào hiện.
func test_versions_of_a_batch_share_one_box(t: Checks) -> void:
	var made := _made()
	var field: TerrainField = made[0]
	var view: PropsView = made[2]
	var boxes: Dictionary[MultiMesh, AABB] = {}
	var ends: Dictionary[MultiMesh, Array] = {}
	for node: MultiMeshInstance3D in view.get_children():
		var box := node.custom_aabb
		t.ok(boxes.get(node.multimesh, box) == box, "hai nút vẽ cùng lô có cùng hộp")
		boxes[node.multimesh] = box
		if node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			ends.get_or_add(node.multimesh, []).append([node.visibility_range_begin, node.visibility_range_end])
	var at := _thickest(made[1])
	view.clear_crater(at, field.dig_crater(at, 190000.0, c))
	_settle(field)
	view.refresh(field.take_changed())
	var wrong := 0
	for prop in view.props:
		if prop.kind not in TREES:
			continue
		var box := boxes[prop.batches[0]]
		for batch in prop.batches:
			wrong += 0 if boxes[batch] == box and box.has_volume() else 1
		if prop.state != PropsView.State.GONE:
			wrong += 0 if box.encloses(prop.pose * prop.box) else 1
		# Từ gần tới xa luôn có đúng một bản (không kể bóng): hết bản này là tới bản kia.
		var ranges: Array = []
		for batch in prop.batches:
			ranges.append_array(ends.get(batch, []))
		ranges.sort()
		for i in ranges.size():
			var from: float = ranges[i - 1][1] if i > 0 else 0.0
			wrong += 0 if ranges[i][0] == from else 1
		wrong += 0 if ranges[-1][1] == 0.0 else 1
	t.ok(wrong == 0, "%d chỗ sai" % wrong)
	view.free()


## Đất tơi dưới gốc không giữ nổi cây, dù độ cao chưa đổi; đá và khối thành thì không sao.
func test_trees_fall_on_loose_soil(t: Checks) -> void:
	var made := _made()
	var field: TerrainField = made[0]
	var view: PropsView = made[2]
	var castles := CastleView.new()
	castles.build(field)
	field.looseness.fill(PropsView.LOOSE_FALL - 0.05)
	var all := Rect2i(0, 0, TerrainField.SIZE_X, TerrainField.SIZE_Z)
	view.refresh(all)
	t.ok(view.standing_count() == view.props.size(), "đất hơi tơi thì cây vẫn đứng")
	field.looseness.fill(1.0)
	view.refresh(all)
	castles.refresh(all)
	t.ok(view.props.all(func(prop: PropsView.Prop) -> bool:
		return (prop.state == PropsView.State.STANDING) == (prop.kind in ROCKS)), "cây đổ, đá đứng")
	t.ok(view.standing_count() == PropsLayout.ROCKS, "còn đứng: %d" % view.standing_count())
	t.ok(castles.standing_count() == castles.props.size(), "thành đứng nguyên")
	view.free()
	castles.free()


func test_props_follow_ground(t: Checks) -> void:
	var made := _made()
	var field: TerrainField = made[0]
	var view: PropsView = made[2]
	var at := _thickest(made[1])
	for i in 5:
		var radius := field.dig_crater(at, 190000.0, c)
		view.clear_crater(at, radius)
		_settle(field)
		view.refresh(field.take_changed())
		t.ok(_worst_gap(field, view) < 0.3, "hố %d: gốc lệch đất %.3f m" % [i + 1, _worst_gap(field, view)])
	view.free()


## Đất dưới gốc đổi quá 1 m thì cây nằm xuôi dốc; đá chỉ đi theo đất.
func test_trees_fall_downhill_and_rocks_do_not(t: Checks) -> void:
	for change: float in [-1.5, 1.5, -0.8]:
		var field := TerrainField.new()
		var view := PropsView.new()
		view.setup(field, [
			{"kind": &"pine_a", "at": Vector2(100.5, 100.5), "yaw": 30.0, "size": 1.0},
			{"kind": &"rock_a", "at": Vector2(104.5, 100.5), "yaw": 30.0, "size": 1.0}] as Array[Dictionary])
		# Dốc xuống về phía +x, độ cao ở gốc cây đổi đúng `change`.
		for z in range(80, 121):
			for x in range(80, 121):
				field.heights[z * TerrainField.SIZE_X + x] = change - 0.3 * (x - 100.5)
		view.refresh(Rect2i(80, 80, 41, 41))
		var tree := view.props[0]
		var rock := view.props[1]
		var up := tree.pose.basis.y.normalized()
		if absf(change) > 1.0:
			t.ok(tree.state == PropsView.State.FALLEN, "đổi %s: cây đổ" % change)
			t.ok(up.x > 0.8 and absf(up.z) < 0.05, "nằm về phía dốc xuống: %s" % up)
			var tip := tree.pose * Vector3(0, 6, 0)
			t.ok(tip.y >= field.height_at(tip.x, tip.z), "ngọn không chìm trong đất")
		else:
			t.ok(tree.state == PropsView.State.STANDING and up.y > 0.999, "đổi %s: cây vẫn đứng" % change)
		t.ok(rock.state == PropsView.State.STANDING and rock.pose.basis.y.normalized().y > 0.999, "đá không đổ")
		t.near(rock.pose.origin.y, change - 1.2, 1e-3, "đá theo đất")
		t.ok(view.standing_count() == (1 if absf(change) > 1.0 else 2), "đếm vật đứng")
		view.free()


func test_refresh_touches_only_the_area(t: Checks) -> void:
	var made := _made()
	var field: TerrainField = made[0]
	var view: PropsView = made[2]
	var before := view.props.map(func(prop: PropsView.Prop) -> Transform3D: return prop.pose)
	for i in field.heights.size():
		field.heights[i] -= 0.5
	var area := Rect2i(100, 60, 80, 50)
	view.refresh(area)
	var moved := 0
	var wrong := 0
	for i in view.props.size():
		var prop := view.props[i]
		# Độ cao tại một điểm lấy từ bốn điểm lưới quanh nó.
		var touched := Rect2(area).grow(1.0).has_point(prop.at)
		var inside := prop.at.x >= 100.0 and prop.at.x < 179.0 and prop.at.y >= 60.0 and prop.at.y < 109.0
		if prop.pose != before[i]:
			moved += 1
			wrong += 0 if touched else 1
		elif inside:
			wrong += 1
	t.ok(moved > 10 and wrong == 0, "%d vật đổi, %d vật sai" % [moved, wrong])
	# Đất đổi thêm mà vùng đưa vào rỗng thì không vật nào được đặt lại.
	before = view.props.map(func(prop: PropsView.Prop) -> Transform3D: return prop.pose)
	for i in field.heights.size():
		field.heights[i] -= 0.5
	view.refresh(Rect2i())
	t.ok(view.props.map(func(prop: PropsView.Prop) -> Transform3D: return prop.pose) == before, "vùng rỗng không đổi vật nào")
	view.free()


func _changed_outside(field: TerrainField, before: PackedFloat32Array, area: Rect2i) -> int:
	var outside := 0
	for i in before.size():
		if field.heights[i] != before[i] and not area.has_point(Vector2i(i % TerrainField.SIZE_X, i / TerrainField.SIZE_X)):
			outside += 1
	return outside


func test_take_changed(t: Checks) -> void:
	var field := BattleMap.build(c)
	t.ok(not field.take_changed().has_area(), "đất mới dựng chưa có gì đổi")

	var before := field.heights.duplicate()
	field.press(Vector2(63, 66), 0.0, 0.4)
	field.dig_crater(Vector2(90, 90), 190000.0, c)
	var area := field.take_changed()
	t.ok(area.has_area() and _changed_outside(field, before, area) == 0, "phủ cả hố và chỗ máy lún")
	t.ok(not field.take_changed().has_area(), "gọi lần hai thì rỗng")
	t.ok(field.dirty.has_area(), "không đụng vùng chờ sụt")

	# Sườn dốc đứng để đất tràn ra ngoài vùng ban đầu.
	before = field.heights.duplicate()
	for z in range(140, 160):
		for x in range(240, 260):
			before[z * TerrainField.SIZE_X + x] += 11.0
	field.heights = before.duplicate()
	field.dirty = Rect2i(240, 140, 20, 20)
	var settler := SoilSettler.new(field, c)
	settler.begin()
	settler.step(0.0, 3)
	var first := field.take_changed()
	t.ok(first.has_area() and _changed_outside(field, before, first) == 0, "phủ mọi điểm bị sụt trong ba vòng đầu")
	before = field.heights.duplicate()
	settler.finish(5000.0)
	var rest := field.take_changed()
	t.ok(rest.grow(-1).encloses(Rect2i(240, 140, 20, 20)), "đất tràn ra ngoài khối: %s" % rest)
	t.ok(_changed_outside(field, before, rest) == 0, "phủ mọi điểm bị sụt về sau")
	t.ok(not field.take_changed().has_area(), "đã yên thì rỗng")


func test_copy_marks_everything(t: Checks) -> void:
	var field := TerrainField.new()
	field.copy_from(BattleMap.build(c))
	t.ok(field.take_changed() == Rect2i(0, 0, TerrainField.SIZE_X, TerrainField.SIZE_Z), "chép đất khác vào là đổi cả bản đồ")


## Qua cảnh thật: bắn, vật trong hố mất, vật quanh hố theo đất.
func test_shot_moves_props_on_the_board(t: Checks) -> void:
	var main := await GameDriver.open()
	var props: PropsView = main._board._props
	var before := props.standing_count()
	t.ok(before == PropsLayout.build(main.flow.field, main.flow.state.machines).size(), "đầu trận đủ vật: %d" % before)
	GameDriver.aim_at(main, GameDriver.machine(main, GameDriver.RED, 4))
	# Giảm lực dần tới khi điểm rơi nằm ngay cạnh một vật.
	var aim: AimState = main.flow.state.selected.aim
	for i in 40:
		aim.nudge(-0.01, 0, 0)
		var target: Vector3 = main.flow.director.predict(main.flow.state.selected, Vector3.ZERO).end_position
		if props.props.any(func(prop: PropsView.Prop) -> bool:
				return prop.at.distance_to(Vector2(target.x, target.z)) < c.crater_radius_min):
			break
	GameDriver.shoot(main)
	var end: Vector3 = main.flow.director.last_flight.end_position
	var gone := props.props.filter(func(prop: PropsView.Prop) -> bool: return prop.state == PropsView.State.GONE)
	t.ok(not gone.is_empty(), "phát rơi ở %s không trúng vật nào" % end)
	for prop in props.props:
		if prop.at.distance_to(Vector2(end.x, end.z)) < c.crater_radius_min:
			t.ok(prop.state == PropsView.State.GONE, "vật giữa hố đã mất")
	t.ok(_worst_gap(main.flow.field, props) < 0.3, "gốc lệch đất %.3f m" % _worst_gap(main.flow.field, props))
	t.ok(not main.flow.field.take_changed().has_area(), "bàn đã nhận hết vùng đổi")
	main.free()


func test_restart_restores_props(t: Checks) -> void:
	var main := await GameDriver.open()
	var field: TerrainField = main.flow.field
	var before: int = main._board._props.standing_count()
	var at := _thickest(PropsLayout.build(field, main.flow.state.machines))
	GameDriver.press(main, KEY_SPACE)
	GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.director.phase == ShotDirector.Phase.SETTLING, "đất đang sụt")
	main._board.burst(Vector3(at.x, 0, at.y), field.dig_crater(at, 190000.0, c), Vector3.ZERO)
	main._process(0.05)
	t.ok(main._board._props.standing_count() < before, "đã mất vật")
	GameDriver.press(main, KEY_F5)
	GameDriver.press(main, KEY_F5)
	var props: PropsView = main._board._props
	t.ok(main.flow.director.phase == ShotDirector.Phase.AIMING, "đã chơi lại")
	t.ok(props.standing_count() == before, "đủ vật như đầu: %d" % props.standing_count())
	t.ok(_worst_gap(field, props) < 0.001, "vật nằm trên đất mới")
	t.ok(not field.take_changed().has_area(), "không còn vùng đổi của trận cũ")
	main.free()


## [đất trận đấu, CastleView đã dựng].
func _castles() -> Array:
	var field := BattleMap.build(c)
	var view := CastleView.new()
	view.build(field)
	field.take_changed()
	return [field, view]


func _castle_of(block: PropsView.Prop) -> Vector2:
	return BattleMap.CASTLE if block.at.x < 256.0 else BattleMap.mirror(BattleMap.CASTLE)


func _lost(view: PropsView) -> Array:
	return view.props.filter(func(prop: PropsView.Prop) -> bool: return prop.state == PropsView.State.GONE)


func _dig(field: TerrainField, view: PropsView, at: Vector2) -> void:
	view.clear_crater(at, field.dig_crater(at, 190000.0, c))
	_settle(field)
	view.refresh(field.take_changed())


func test_castles_stand_clear_of_machines(t: Checks) -> void:
	var made := _castles()
	var field: TerrainField = made[0]
	var view: CastleView = made[1]
	t.ok(view.props.size() == 20, "mỗi phe mười khối: %d" % view.props.size())
	var closest := INF
	for block in view.props:
		var box := block.pose * block.box
		var ground := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		t.ok(field.bounds().encloses(ground), "%s nằm trọn trong bản đồ" % block.kind)
		t.ok(Rect2(_castle_of(block), Vector2.ZERO).grow(12.01).encloses(ground), "%s nằm trong ô rộng 24 m" % block.kind)
		for machine in BattleMap.machines(field, c):
			closest = minf(closest, machine.xz.distance_to(machine.xz.clamp(ground.position, ground.end)))
	for path in BattleMap.PATHS:
		for at in path:
			t.ok(not Rect2(BattleMap.CASTLE, Vector2.ZERO).grow(11.0).has_point(at), "đường mòn bắt đầu ngoài cổng, không đi trong thành: %s" % at)
	t.ok(closest >= 30.0, "máy gần thành nhất cách %.1f m" % closest)
	for i in 10:
		var twin := view.props[i + 10]
		t.ok(twin.kind == view.props[i].kind and twin.at.distance_to(BattleMap.mirror(view.props[i].at)) < 0.01
			and twin.pose.basis.x.dot(view.props[i].pose.basis.x) < -0.99, "%s: thành Đỏ quay ngược lại" % twin.kind)
	view.free()


## Khoảng hở lớn nhất giữa đáy khối đứng và đất, dò dọc mép đáy.
func _worst_hole(field: TerrainField, view: CastleView) -> float:
	var worst := -INF
	for block in view.props:
		if block.state != PropsView.State.STANDING:
			continue
		for i in 9:
			for k in 9:
				var foot := block.pose * (block.box.position + block.box.size * Vector3(i / 8.0, 0, k / 8.0))
				worst = maxf(worst, foot.y - field.height_at(foot.x, foot.z))
	return worst


## Nhiều hố liền nhau quanh thành: khối nào còn đứng thì móng vẫn chạm đất khắp đáy.
func test_standing_blocks_never_float(t: Checks) -> void:
	var made := _castles()
	var field: TerrainField = made[0]
	var view: CastleView = made[1]
	t.ok(_worst_hole(field, view) < -3.0, "đầu trận móng ngập trong đất: %.2f m" % _worst_hole(field, view))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 14:
		_dig(field, view, BattleMap.CASTLE + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(17.0, 22.0))
		t.ok(_worst_hole(field, view) <= 0.0, "hố %d: đáy hở %.2f m" % [i + 1, _worst_hole(field, view)])
	t.ok(view.props.any(func(block: PropsView.Prop) -> bool: return block.state == PropsView.State.STANDING and _castle_of(block) == BattleMap.CASTLE),
		"còn khối đứng để so")
	view.free()


func test_castles_carry_their_side(t: Checks) -> void:
	var made := _castles()
	var view: CastleView = made[1]
	for i in 20:
		var side := MachineState.Side.BLUE if i < 10 else MachineState.Side.RED
		var block := view.props[i]
		t.ok((block.at.x < 256.0) == (side == MachineState.Side.BLUE), "%s ở nửa bàn của phe mình" % block.kind)
		var last := block.mesh.get_surface_count() - 1
		if block.kind in [&"Tower3", &"Tower4", &"Keep", &"Gate"]:
			var cloth := block.mesh.surface_get_material(last) as ShaderMaterial
			t.ok(cloth != null and cloth.get_shader_parameter("tone") == BoardView.PENNANTS[side], "%s mang màu phe" % block.kind)
	view.show_wind(Vector3(3, 1, -4))
	for cloth: ShaderMaterial in view.cloths.values():
		t.ok(cloth.get_shader_parameter("wind") == Vector3(3, 1, -4), "cờ thành bay theo gió của trận")
	view.free()


## Qua cảnh thật: camera sau từng máy ở đầu lượt không nằm trong khối nào, và không khối nào chắn
## máy địch, chấm ngắm hay vệt bay.
func test_castles_stay_out_of_default_views(t: Checks) -> void:
	var main := await GameDriver.open()
	for side: MachineState.Side in [GameDriver.BLUE, GameDriver.RED]:
		if side == GameDriver.RED:
			GameDriver.end_turn(main)
		for number in range(1, 6):
			var machine := GameDriver.machine(main, side, number)
			main._select(machine)
			t.ok(main.flow.state.selected == machine, "chọn được %s" % machine.label())
			GameDriver.rest_camera(main)
			var eye: Vector3 = main.get_viewport().get_camera_3d().position
			var seen: Array[Vector3] = []
			for enemy: MachineState in main.flow.state.machines:
				if enemy.side != side:
					var view: Machine = main._board.machine_view(enemy)
					seen.append_array([view.position + Vector3.UP, view.top()])
					# Vệt bay tới hai máy địch ở hai mép; các máy khác nằm giữa.
					if enemy.number not in [1, 3]:
						continue
					GameDriver.aim_at(main, enemy)
					for point: Vector3 in main.flow.director.predict(machine, Vector3.ZERO).points:
						seen.append(point)
			var hidden := 0
			for block: PropsView.Prop in main._board._castles.props:
				var box := (block.pose * block.box).grow(1.0)
				t.ok(not box.has_point(eye), "%s: camera nằm trong %s" % [machine.label(), block.kind])
				for at in seen:
					hidden += 1 if box.intersects_segment(eye, at) != null else 0
			t.ok(seen.size() > 100 and hidden == 0, "%s: %d trên %d điểm bị thành che" % [machine.label(), hidden, seen.size()])
	main.free()


## Hố cạnh thành không làm khối nào mất hay đổ; chơi lại thì thành nguyên vẹn.
func test_craters_do_not_take_castle_blocks(t: Checks) -> void:
	var main := await GameDriver.open()
	var castles: CastleView = main._board._castles
	var field: TerrainField = main.flow.field
	var at := BattleMap.CASTLE + Vector2(0, 17)
	main._board.burst(Vector3(at.x, 0, at.y), field.dig_crater(at, 190000.0, c), Vector3.ZERO)
	main._board.show_ground()
	t.ok(castles.standing_count() == 20, "còn đủ khối: %d" % castles.standing_count())
	main.flow.state.castles[0].take_damage(200.0)
	main._board.show_castles(main.flow.state.castles)
	t.ok(castles.standing_count() < 20, "mất độ bền thì sụp")
	GameDriver.press(main, KEY_F5)
	GameDriver.press(main, KEY_F5)
	t.ok(castles.standing_count() == 20, "chơi lại thì thành nguyên vẹn")
	for block in castles.props:
		t.ok(absf(block.pose.origin.y - field.height_at(block.at.x, block.at.y)) < 0.001, "%s nằm trên đất mới" % block.kind)
	main.free()
