extends RefCounted
## Mô hình dựng từ Blender: đủ phần, đúng điểm xoay, không quá nhiều tam giác.

const KIND := MachineState.Kind
## Tên phần theo tên mô hình.
const PARTS: Dictionary[String, Array] = {
	"trebuchet": ["Frame", "Gear", "WheelLeft", "WheelRight", "Arm", "Arm/Weight", "Stones", "Stakes", "Far", "Arm/FarArm"],
	"ballista": ["Frame", "Rail", "Rail/Slider", "Rail/BowLeft", "Rail/BowRight", "Stakes", "Far"],
}
const CASTLE_BLOCKS: Array[String] = ["Tower1", "Tower2", "Tower3", "Tower4", "Wall1", "Wall2", "Wall3", "Wall4", "Keep", "Gate"]


func test_machine_parts(t: Checks) -> void:
	for model in PARTS:
		var root := ModelLibrary.instance(model)
		for path: String in PARTS[model]:
			t.ok(root.get_node_or_null(path) is MeshInstance3D, "%s có %s" % [model, path])
			t.ok(ModelLibrary.mesh(model, path.get_file()) != null, "%s có lưới %s" % [model, path])
		var pivot: Node3D = root.get_node("Arm" if model == "trebuchet" else "Rail")
		t.near(pivot.position.y, 5.0 if model == "trebuchet" else 2.4, 0.01, "%s: độ cao điểm xoay" % model)
		root.free()


## Bản đủ và bản nhẹ, đếm theo đúng những gì hiện ra khi nhìn gần và nhìn xa.
func test_machine_budget(t: Checks) -> void:
	for shape: MachineShape in [TrebuchetShape.new(), BallistaShape.new()]:
		var near := 0
		var far := 0
		var replaced := 0
		for node: MeshInstance3D in shape.get_node(^"Model").find_children("*", "MeshInstance3D", true, false):
			if node is RopeView:
				continue
			var count := _triangles(node.mesh)
			if node.visibility_range_begin > 0.0:
				t.near(node.visibility_range_begin, 140.0, 0.01, "%s: hiện từ 140 m" % node.name)
				far += count
				continue
			near += count
			if node in shape.light_of:
				replaced += 1
			else:
				far += count
		t.ok(near >= 5000 and near <= 25000, "bản đủ %d tam giác" % near)
		t.ok(far > 0 and far <= 5000 and replaced >= 2, "bản nhẹ %d tam giác" % far)
		shape.free()


func _triangles(mesh: Mesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		count += (mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return count


## Mọi mặt lưới của máy mang chất liệu chung, không máy nào giữ bản riêng.
func test_machines_share_surfaces(t: Checks) -> void:
	for shape: MachineShape in [TrebuchetShape.new(), BallistaShape.new()]:
		for node: MeshInstance3D in shape.get_node(^"Model").find_children("*", "MeshInstance3D", true, false):
			if node is RopeView:
				continue
			for surface in node.mesh.get_surface_count():
				var name := StringName(node.mesh.surface_get_material(surface).resource_name)
				t.ok(node.get_active_material(surface) == Surfaces.material(name), "%s: %s" % [node.name, name])
		shape.free()


func test_castle_blocks(t: Checks) -> void:
	var root := ModelLibrary.instance("castle")
	var names := root.get_children().map(func(node: Node) -> String: return node.name)
	names.sort()
	var wanted := CASTLE_BLOCKS.duplicate()
	wanted.sort()
	t.ok(names == wanted, "đúng các khối: %s" % [names])
	var box := AABB()
	for block in CASTLE_BLOCKS:
		var node: MeshInstance3D = root.get_node(block)
		box = box.merge(node.transform * node.mesh.get_aabb())
		t.ok(node.mesh.get_aabb().position.y <= -4.0, "%s: móng sâu %.1f m" % [block, -node.mesh.get_aabb().position.y])
	t.ok(box.size.x <= 24.0 and box.size.z <= 24.0, "rộng %.1f × %.1f m" % [box.size.x, box.size.z])
	var count := ModelLibrary.triangles(root)
	t.ok(count > 2000 and count <= 25000, "thành: %d tam giác" % count)
	root.free()


## Khung ôm khít bàn, và không vật nào trên mặt bàn cao tới đường nhìn của camera thấp nhất, xa nhất.
func test_table_never_hides_the_board(t: Checks) -> void:
	var board := BattleMap.build(Tuning.new()).bounds()
	var table := TableView.new()
	t.ok(ModelLibrary.triangles(table) <= 10000, "bàn: %d tam giác" % ModelLibrary.triangles(table))
	t.ok(table.find_children("*", "Light3D", true, false).is_empty(), "nến không phải nguồn sáng")
	var frame := _world_box(table, "Frame")
	t.ok(Rect2(frame.position.x, frame.position.z, frame.size.x, frame.size.z).encloses(board.grow(9.0)), "khung ôm quanh bàn: %s" % frame)
	t.ok(frame.end.y <= 3.01, "mép khung cao %.2f m" % frame.end.y)
	var steepest := tan(deg_to_rad(CameraRig.PITCH_MIN))
	var things := 0
	for node: MeshInstance3D in table.find_children("*", "MeshInstance3D", true, false):
		if node.name in ["Frame", "Metal", "Top"]:
			continue
		things += 1
		for surface in node.mesh.get_surface_count():
			for vertex: Vector3 in node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var at := _in_table(table, node) * vertex
				var spot := Vector2(at.x, at.z)
				var away := spot.distance_to(spot.clamp(board.position, board.end))
				if away < 12.0 or at.y > away * steepest:
					t.ok(false, "%s: điểm %s cách bàn %.1f m che đường nhìn" % [node.name, at, away])
					break
	t.ok(things >= 3, "%d vật trên mặt bàn" % things)
	table.free()


func _in_table(table: Node3D, node: Node3D) -> Transform3D:
	var pose := node.transform
	var above := node.get_parent() as Node3D
	while above != table:
		pose = above.transform * pose
		above = above.get_parent()
	return pose


func _world_box(table: Node3D, part: String) -> AABB:
	var node: MeshInstance3D = table.find_child(part, true, false)
	return _in_table(table, node) * node.mesh.get_aabb()


func test_machine_fits_hit_box(t: Checks) -> void:
	var c := Tuning.new()
	var boxes: Dictionary[String, Vector3] = {"trebuchet": c.trebuchet_box, "ballista": c.ballista_box}
	for model in boxes:
		var size := ModelLibrary.mesh(model, "Frame").get_aabb().size
		t.near(size.x, boxes[model].x, 0.5, "%s: bề dọc" % model)
		t.near(size.z, boxes[model].z, 0.5, "%s: bề ngang" % model)


func test_weight_hangs(t: Checks) -> void:
	var shape := TrebuchetShape.new()
	var weight: Node3D = shape.find_child("Weight", true, false)
	var arm: Node3D = weight.get_parent()
	for progress: float in [0.0, 0.5, 1.0]:
		shape.set_swing(progress)
		var up := (arm.transform * weight.transform).basis.y
		t.ok(rad_to_deg(up.angle_to(Vector3.UP)) < 1.0, "vung %s: thùng đá treo theo %s" % [progress, up])
	shape.free()


## Cọc che khe hở dưới chân máy đứng; máy đổ thì cọc không được chĩa ra ngoài.
func test_stakes_only_under_a_standing_machine(t: Checks) -> void:
	var field := TerrainField.new()
	for kind: MachineState.Kind in [KIND.TREBUCHET, KIND.BALLISTA]:
		var machine := Machine.new(kind, Color.BLUE)
		machine.apply(MachineState.new(Vector2(100, 100), 0.0, field, Tuning.new(), kind), field)
		var stakes: MeshInstance3D = machine.find_child("Stakes", true, false)
		t.ok(stakes.visible, "máy đứng có cọc")
		t.ok(stakes.get_aabb().position.y < -1.4, "cọc cắm sâu dưới chân máy")
		machine.fall(Vector2.RIGHT)
		t.ok(not stakes.visible, "máy đổ thì giấu cọc")
		machine.free()


## Hình nằm trong cảnh con vẫn phải tắt bóng khi máy ở trong khói.
func test_model_shadows_hide_in_smoke(t: Checks) -> void:
	for kind: MachineState.Kind in [KIND.TREBUCHET, KIND.BALLISTA]:
		var machine := Machine.new(kind, Color.BLUE)
		var frame: MeshInstance3D = machine.find_child("Frame", true, false)
		machine.set_in_smoke(true)
		# Bắn rồi lên đạn trong khói cũng không làm lộ ra phần nào có bóng.
		machine.set_swing(1.0)
		machine.start_reload()
		machine._process(5.0)
		for node: MeshInstance3D in machine.find_children("*", "MeshInstance3D", true, false):
			t.ok(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: trong khói không có bóng" % node.name)
		machine.set_in_smoke(false)
		t.ok(frame.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "ra khỏi khói có bóng lại")
		machine.free()


## Mọi đỉnh của máy đã đổ, trên đất phẳng, không chìm quá 15 cm và không treo.
func test_fallen_models_lie_on_the_ground(t: Checks) -> void:
	var field := TerrainField.new()
	for kind: MachineState.Kind in [KIND.TREBUCHET, KIND.BALLISTA]:
		# Góc bắn chỉ đổi hình của nỏ; 20 là góc mặc định.
		for elevation: float in [-5.0, 0.0, 20.0, 30.0]:
			for swing: float in [0.0, 0.5, 1.0]:
				for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
					var machine := Machine.new(kind, Color.BLUE)
					machine.apply(MachineState.new(Vector2(100, 100), 0.0, field, Tuning.new(), kind), field)
					machine.set_swing(swing)
					machine._shape.set_elevation(elevation)
					machine.fall(direction)
					machine._process(Machine.FALL_TIME)
					var lowest := _lowest_vertex(machine)
					t.ok(absf(lowest) <= 0.15, "loại %d, góc %s, vung %s, ngã về %s: điểm thấp nhất %f" % [kind, elevation, swing, direction, lowest])
					machine.free()


func _lowest_vertex(machine: Machine) -> float:
	var lowest := INF
	for node: MeshInstance3D in machine._shape.find_children("*", "MeshInstance3D", true, false):
		var pose := Transform3D.IDENTITY
		var shown := true
		var at: Node3D = node
		while at != machine:
			pose = at.transform * pose
			shown = shown and at.visible
			at = at.get_parent()
		if not shown:
			continue
		pose = machine.transform * pose
		for surface in node.mesh.get_surface_count():
			for vertex: Vector3 in node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				lowest = minf(lowest, (pose * vertex).y)
	return lowest
