extends RefCounted
## Bàn chơi mười máy: dựng, ngã, khói, đạn và dựng lại.

const KIND := MachineState.Kind
const BLUE := Color("2f62b5")
const RED := Color("b5342a")

var c := Tuning.new()


## [BoardView trong cây cảnh, đất, mười máy].
func _board() -> Array:
	var field := BattleMap.build(c)
	var machines := BattleMap.machines(field, c)
	var board := BoardView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(board)
	board.setup(field, machines)
	return [board, field, machines]


func _views(board: BoardView) -> Array[Machine]:
	var views: Array[Machine] = []
	for child in board.get_children():
		if child is Machine:
			views.append(child)
	return views


func _all_nodes(node: Node) -> int:
	return node.find_children("*", "", true, false).size()


func _pennant(machine: Machine) -> Color:
	var cloth: MeshInstance3D = machine.flag.get_child(0)
	return ((cloth.mesh as PrimitiveMesh).material as StandardMaterial3D).albedo_color


## Bề ngang lớn nhất của các phần cứng, không tính cờ.
func _solid_box(machine: Machine) -> AABB:
	var box := AABB()
	for node: MeshInstance3D in machine._shape.find_children("*", "MeshInstance3D", true, false):
		var pose := node.transform
		var parent := node.get_parent()
		while parent != machine._shape:
			pose = (parent as Node3D).transform * pose
			parent = parent.get_parent()
		box = box.merge(pose * node.get_aabb())
	return box


func test_ten_machines_with_kind_and_colour(t: Checks) -> void:
	var made := _board()
	var board: BoardView = made[0]
	var machines: Array[MachineState] = made[2]
	t.ok(_views(board).size() == 10, "mười máy")
	for state in machines:
		var view := board.machine_view(state)
		t.ok(view.kind == state.kind, "%s đúng loại" % state.label())
		t.ok(_pennant(view) == (BLUE if state.side == MachineState.Side.BLUE else RED), "%s đúng màu cờ" % state.label())
		t.ok(view.basis.is_equal_approx(state.basis()), "%s quay đúng hướng" % state.label())
		t.near(view.position.distance_to(Vector3(state.xz.x, state.ground_height(), state.xz.y)), 0.0, 1e-3, "%s đúng chỗ" % state.label())
	board.free()


## Ballista thấp và ngang, trebuchet cao và hẹp.
func test_kinds_have_different_outlines(t: Checks) -> void:
	var tall := Machine.new(KIND.TREBUCHET, BLUE)
	var low := Machine.new(KIND.BALLISTA, BLUE)
	# Hai tời thấp chìa ra hai bên; dáng nhìn từ xa là cái khung.
	var tall_box := (tall._shape.get_node(^"Model/Frame") as MeshInstance3D).get_aabb()
	var low_box := _solid_box(low)
	t.ok(low_box.size.z > tall_box.size.z * 1.4, "cánh cung rộng: %s, %s" % [low_box, tall_box])
	t.ok(low.top().y < tall.top().y - 3.0, "ballista thấp hơn hẳn")
	tall.free()
	low.free()


## Phần chêm lúc đầu ván (máy đứng thẳng trên đất dốc) nhân tầm chân là khoảng hở có sẵn; ngoài ra chỉ còn đất vặn.
func test_feet_touch_the_ground(t: Checks) -> void:
	var made := _board()
	var board: BoardView = made[0]
	var field: TerrainField = made[1]
	for state: MachineState in made[2]:
		var foot := Vector2(MachineState.FOOT_ALONG, MachineState.FOOT_ACROSS)
		if state.kind == KIND.BALLISTA:
			foot = Vector2(2.3, 1.2)
		var worst := 0.0
		for along: float in [-foot.x, foot.x]:
			for across: float in [-foot.y, foot.y]:
				var p := board.machine_view(state).transform * Vector3(along, 0, across)
				worst = maxf(worst, absf(p.y - field.height_at(p.x, p.z)))
		t.near(worst, 0.0, state.shim.length() * foot.length() + 0.1, "%s chân chạm đất" % state.label())
		t.ok(worst < 0.4, "%s hở %f" % [state.label(), worst])
	board.free()


func test_top_is_above_the_machine(t: Checks) -> void:
	var made := _board()
	for state: MachineState in made[2]:
		var view: Machine = made[0].machine_view(state)
		var above := view.top() - view.position
		t.ok(above.x == 0.0 and above.z == 0.0 and above.y > 5.0, "%s: %s" % [state.label(), above])
	made[0].free()


func test_ballista_rail_follows_elevation_and_string_moves(t: Checks) -> void:
	var made := _board()
	var state: MachineState = made[2][3]
	var view: Machine = made[0].machine_view(state)
	for deg: float in [-5.0, 30.0]:
		state.aim.nudge(0, deg - state.aim.elevation, 0)
		made[0].show_machines()
		var rail: Node3D = view._shape.rail
		t.near(rad_to_deg(rail.rotation.z), deg, 0.01, "máng theo góc bắn")
	var slider: Node3D = view._shape.slider
	view.set_swing(0.0)
	var drawn := slider.position.x
	view.set_swing(0.5)
	var half := slider.position.x
	view.set_swing(1.0)
	t.ok(drawn < half and half < slider.position.x and drawn < slider.position.x - 1.5, "dây bật về trước")
	made[0].free()


func test_only_fallen_machines_drop_and_once(t: Checks) -> void:
	var made := _board()
	var board: BoardView = made[0]
	var machines: Array[MachineState] = made[2]
	var down: Array[MachineState] = [machines[1], machines[3], machines[9]]
	for state in down:
		state.standing = false
	board.drop_fallen(Vector2.RIGHT)
	for view in _views(board): view._process(Machine.FALL_TIME)
	for state in machines:
		t.ok((board.machine_view(state).basis.y.y > 0.9) == state.standing, "%s đứng hay nằm đúng" % state.label())
	var pose := board.machine_view(down[1]).transform
	board.drop_fallen(Vector2.LEFT)
	board.show_machines()
	t.ok(board.machine_view(down[1]).transform.is_equal_approx(pose), "không ngã lần hai")
	board.free()


## Máy nằm chạm đất, không treo, không chìm; đất dưới nó sụt thì hạ theo.
func test_lying_machines_rest_on_the_ground(t: Checks) -> void:
	for kind: MachineState.Kind in [KIND.TREBUCHET, KIND.BALLISTA]:
		for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
			var field := TerrainField.new()
			var state := MachineState.new(Vector2(100, 100), 0.0, field, c, kind)
			var view := Machine.new(kind, BLUE)
			view.apply(state, field)
			view.fall(direction)
			view._process(Machine.FALL_TIME)
			t.near(_clearance(view, field), 0.0, 0.02, "loại %d ngã về %s" % [kind, direction])
			var pose := view.transform
			view.apply(state, field)
			t.ok(view.transform == pose, "đất yên thì hình yên")
			for i in field.heights.size(): field.heights[i] -= 1.5
			view.apply(state, field)
			t.near(_clearance(view, field), 0.0, 0.02, "hạ theo đất")
			t.near(pose.origin.y - view.position.y, 1.5, 0.02, "hạ đúng bằng đất")
			# Gờ đất chỉ dâng ở đầu xa, bốn chân không đổi.
			for z in range(95, 106):
				for x in range(95, 106):
					if (Vector2(x, z) - state.xz).dot(direction) > 4.0:
						field.heights[z * TerrainField.SIZE_X + x] += 1.5
			view.apply(state, field)
			t.near(_clearance(view, field), 0.0, 0.02, "đất dâng dưới đầu máy thì máy không chìm")
			view.set_swing(0.3)
			t.near(_clearance(view, field), 0.0, 0.02, "tay đòn máy đã đổ không động đậy")
			view.free()


func _clearance(machine: Machine, field: TerrainField) -> float:
	var lowest := INF
	for point in machine._shape.contact_points():
		var p := machine.transform * point
		lowest = minf(lowest, p.y - field.height_at(p.x, p.z))
	return lowest


## Dốc thì ngã xuống dốc, phẳng thì ngã theo hướng bắn.
func test_falling_direction(t: Checks) -> void:
	for slope: float in [0.0, 0.2]:
		var field := TerrainField.new()
		for z in TerrainField.SIZE_Z:
			for x in TerrainField.SIZE_X:
				field.heights[z * TerrainField.SIZE_X + x] = slope * z
		var states: Array[MachineState] = [
			MachineState.new(Vector2(100, 100), 0.0, field, c),
			MachineState.new(Vector2(200, 100), 0.0, field, c, KIND.BALLISTA)]
		var board := BoardView.new()
		board.setup(field, states)
		for state in states:
			state.standing = false
		board.drop_fallen(Vector2.RIGHT)
		for state in states:
			var view := board.machine_view(state)
			view._process(Machine.FALL_TIME)
			var up := view.basis.y
			var wanted := Vector2.RIGHT if slope == 0.0 else Vector2.UP
			t.ok(Vector2(up.x, up.z).dot(wanted) > 0.5, "dốc %s ngã về %s: %s" % [slope, wanted, up])
		board.free()


func test_second_setup_leaves_nothing_behind(t: Checks) -> void:
	var made := _board()
	var board: BoardView = made[0]
	var count := _all_nodes(board)
	var machines: Array[MachineState] = made[2]
	board.show_wind(Vector3(0, 0, 5))
	board.show_smokes([{"at": Vector2(200, 100), "side": MachineState.Side.BLUE}])
	board.show_shell(Vector3(1, 50, 1), Shell.Kind.BOLT, Vector3.RIGHT)
	board.show_last_trail(PackedVector3Array([Vector3.ZERO, Vector3.ONE]))
	machines[0].standing = false
	board.drop_fallen(Vector2.RIGHT)
	var old := board.machine_view(machines[0])
	var field := BattleMap.build(c)
	var fresh := BattleMap.machines(field, c)
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	board.setup(field, fresh)
	t.ok(not is_instance_valid(old), "máy cũ mất ngay, không đợi khung hình sau")
	t.ok(_views(board).size() == 10 and _all_nodes(board) == count, "không thừa nút nào")
	t.ok(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "không có nút mồ côi")
	t.ok(board.machine_view(fresh[0]).basis.y.y > 0.99, "máy mới đứng")
	t.ok(board.machine_view(fresh[0]).flag.global_basis.x.is_equal_approx(Vector3(0, 0, 1)), "cờ máy mới theo gió hiện tại")
	t.ok(board._terrain._field == field, "vẽ mảnh đất mới")
	t.ok(_shown_shells(board) == 0 and board._last_trail._dots.multimesh.instance_count == 0, "dọn đạn và vệt")
	board.free()


func test_smokes_follow_the_list(t: Checks) -> void:
	var made := _board()
	var board: BoardView = made[0]
	var first := {"at": Vector2(200, 100), "side": MachineState.Side.BLUE}
	var second := {"at": Vector2(210, 105), "side": MachineState.Side.RED}
	board.show_smokes([first])
	t.ok(board._smoke.get_child_count() == 1, "một đám")
	var cloud: Node3D = board._smoke.get_child(0)
	t.near(cloud.position.y, made[1].height_at(200, 100), 1e-3, "nằm trên đất")
	board._smoke._process(0.3)
	var size := cloud.scale
	board.show_smokes([first.duplicate(), second])
	t.ok(board._smoke.get_child_count() == 2 and board._smoke.get_child(0) == cloud, "đám cũ còn nguyên")
	t.ok(cloud.scale == size, "không bùng lại từ đầu")
	board.show_smokes([second])
	t.ok(board._smoke.get_child_count() == 1 and not is_instance_valid(cloud), "đám hết hạn mất ngay")
	board.show_smokes([])
	t.ok(board._smoke.get_child_count() == 0, "hết khói")
	board.free()


## Phủ cả vòng tròn khói kể cả sát mép, và không quá 40 hạt.
func test_smoke_covers_the_radius(t: Checks) -> void:
	t.ok(SmokeView.PUFFS <= 40, "tối đa 40 hạt")
	for step in 32:
		for part: float in [0.3, 0.6, 0.9, 1.0]:
			var at := Vector2.from_angle(TAU * step / 32.0) * c.smoke_radius * part
			var layers := 0
			for i in SmokeView.PUFFS:
				if SmokeView.puff_spot(i, c.smoke_radius).distance_to(at) < SmokeView.PUFF_SIZE * 0.5:
					layers += 1
			t.ok(layers >= (1 if part == 1.0 else 2), "hướng %d, %.0f%% bán kính: %d hạt" % [step, part * 100.0, layers])


func _shown_shells(board: BoardView) -> int:
	return board._shells.values().filter(func(shell: Node3D) -> bool: return shell.visible).size()


func test_shell_by_kind(t: Checks) -> void:
	var board := BoardView.new()
	t.ok(_shown_shells(board) == 0, "chưa bắn thì không có đạn")
	var widths := {}
	for kind: Shell.Kind in Shell.Kind.values():
		board.show_shell(Vector3(5, 6, 7), kind, Vector3.ZERO)
		t.ok(_shown_shells(board) == 1 and board._shells[kind].visible, "chỉ hiện đúng loại")
		t.ok(board._shells[kind].position == Vector3(5, 6, 7), "đúng chỗ")
		widths[kind] = board._shells[kind].get_aabb().size
	t.near(widths[Shell.Kind.STONE_100].y, 1.26, 1e-3, "đá 100 như cũ")
	t.ok(widths[Shell.Kind.STONE_40].y < 1.0, "đá 40 nhỏ hơn")
	var bolt: Vector3 = widths[Shell.Kind.BOLT]
	t.ok(bolt.x > maxf(bolt.y, bolt.z) * 6.0, "mũi tên dài và mảnh")
	for direction: Vector3 in [Vector3(3, 4, 0), Vector3.LEFT * 9.0, Vector3.DOWN, Vector3(1, -2, 5)]:
		board.show_shell(Vector3.ZERO, Shell.Kind.BOLT, direction)
		t.ok(board._shells[Shell.Kind.BOLT].basis.x.is_equal_approx(direction.normalized()), "mũi tên chỉ theo %s" % direction)
	board.hide_shell()
	t.ok(_shown_shells(board) == 0, "ẩn đạn")
	board.free()


func test_burst_and_trails(t: Checks) -> void:
	var made := _board()
	var board: BoardView = made[0]
	board.burst(Vector3(9, 9, 9), 0.0, Vector3.ZERO)
	t.ok(not board._dust._particles.emitting, "không có hố thì không có bụi")
	board.burst(Vector3(1, 2, 3), 5.0, Vector3(4, 0, 0))
	t.ok(board._dust._particles.emitting and board._dust._particles.position == Vector3(1, 2, 3), "bụi ở chỗ rơi")
	t.ok(board._dust._particles.gravity.x > 0.0, "bụi trôi theo gió")
	var points := PackedVector3Array()
	for i in 60: points.append(Vector3(i, 0, 0))
	board.show_preview(points)
	board.show_last_trail(points)
	t.ok(board._preview._dots.multimesh.instance_count > 1 and board._last_trail._dots.multimesh.instance_count > 1, "có hai vệt")
	board.show_preview(PackedVector3Array())
	t.ok(board._preview._dots.multimesh.instance_count == 0, "không có điểm thì xóa vệt")
	board.free()


## Không có hướng (đạn rơi thẳng đứng, đất phẳng) thì máy ngã về phía trước của chính nó.
func test_fall_without_a_direction(t: Checks) -> void:
	var field := TerrainField.new()
	var states: Array[MachineState] = [MachineState.new(Vector2(100, 100), 90.0, field, c)]
	var board := BoardView.new()
	board.setup(field, states)
	states[0].standing = false
	board.drop_fallen(Vector2.ZERO)
	var view := board.machine_view(states[0])
	view._process(Machine.FALL_TIME)
	t.ok(view.transform.is_finite() and view.basis.y.z > 0.5, "ngã về +z: %s" % view.basis.y)
	board.free()


## Cờ và bóng của máy trong khói ẩn đi, hết khói thì hiện lại.
func test_smoke_hides_flag_and_shadow(t: Checks) -> void:
	var made := _board()
	var board: BoardView = made[0]
	var states: Array[MachineState] = made[2]
	board.show_smokes([{"at": states[4].xz + Vector2(0, 14), "side": MachineState.Side.RED}])
	for state in states:
		var hidden := state == states[4]
		var view := board.machine_view(state)
		t.ok(view.flag.visible != hidden, "%s: cờ" % state.label())
		for mesh: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
			t.ok((mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) == hidden, "%s: bóng" % state.label())
	board.show_smokes([])
	t.ok(board.machine_view(states[4]).flag.visible, "tan khói thì hiện lại")
	board.free()


func test_smoke_follows_the_settled_ground(t: Checks) -> void:
	var made := _board()
	var board: BoardView = made[0]
	var field: TerrainField = made[1]
	board.show_smokes([{"at": Vector2(200, 100), "side": MachineState.Side.BLUE}])
	board._smoke._process(5.0)
	var cloud: MultiMeshInstance3D = board._smoke.get_child(0)
	var before := cloud.position.y
	for i in field.heights.size(): field.heights[i] -= 3.0
	board.settle_smokes()
	t.near(before - cloud.position.y, 3.0, 1e-3, "đám khói hạ theo đất")
	t.near(cloud.scale.x, 1.0, 1e-5, "không phồng lại từ đầu")
	board.free()
