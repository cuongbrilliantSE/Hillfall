extends RefCounted
## Kíp ba người: chân trên đất, tay trên nan, một viên đá, bị giục, bỏ chạy, và không đụng tới trận.

const BLUE := MachineState.Side.BLUE
const FRAME := 1.0 / 60.0
const Stage := MachineShape.Stage
## Bề dày của thân người khi xét va vào khung máy.
const BODY := 0.12


## Một máy với kíp của nó, không có cảnh chính.
class Rig:
	var field := TerrainField.new()
	var state: MachineState
	var machine := Machine.new(MachineState.Kind.TREBUCHET, Color.BLUE)
	var crew := CrewView.new()

	## Đất dốc `slope_deg` độ theo hướng `along`.
	func _init(slope_deg := 0.0, along := Vector2.RIGHT, yaw := 0.0) -> void:
		for z in TerrainField.SIZE_Z:
			for x in TerrainField.SIZE_X:
				field.heights[z * TerrainField.SIZE_X + x] = 60.0 + tan(deg_to_rad(slope_deg)) * (Vector2(x, z) - Vector2(100, 100)).dot(along)
		state = MachineState.new(Vector2(100, 100), 0.0, field, Tuning.new())
		state.aim.nudge(0, 0, yaw)
		machine.apply(state, field)
		crew.setup(machine, field)

	func frame(delta := FRAME) -> void:
		machine._process(delta)
		crew.step(delta)

	func run(seconds: float) -> void:
		for i in roundi(seconds / FRAME):
			frame()

	## Vung, thả đá, đợi `rest` giây rồi bắt đầu lên đạn. `seen` chạy sau mỗi khung.
	func shoot(rest: float, seen := func() -> void: pass) -> void:
		for i in 72:
			machine.set_swing((i + 1) / 72.0)
			frame()
			seen.call()
		for i in roundi(rest / FRAME):
			frame()
			seen.call()
		machine.start_reload()

	func free_all() -> void:
		crew.free()
		machine.free()


## Chỗ của một xương trên bàn.
func _bone(person: PersonView, bone: StringName, offset := Vector3.ZERO) -> Vector3:
	return person.transform * (person.skeleton.get_bone_pose(person.skeleton.find_bone(bone)) * offset)


func _palms(person: PersonView) -> Array[Vector3]:
	var out := Vector3(0, PersonView.FOREARM, 0)
	return [_bone(person, &"ForearmR", out), _bone(person, &"ForearmL", out)]


## Mũi bàn chân, chỗ còn chạm đất cả khi nhấc gót.
func _balls(person: PersonView) -> Array[Vector3]:
	var under := Vector3(0, PersonView.BALL, PersonView.ANKLE)
	return [_bone(person, &"FootR", under), _bone(person, &"FootL", under)]


## Những viên đá sắp nạp đang hiện.
func _stones(machine: Machine) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for node: MeshInstance3D in machine.find_children("*", "MeshInstance3D", true, false):
		if node.mesh is SphereMesh and node.is_visible_in_tree() == node.visible and node.visible:
			found.append(machine.transform * node.position)
	return found


## Điểm này có nằm trong khung, máng, chân tời hoặc đĩa nan không.
func _inside_frame(machine: Machine, at: Vector3) -> bool:
	var p := machine.transform.affine_inverse() * at
	for box: AABB in [AABB(Vector3(-4.1, -1, -1.9), Vector3(8.2, 3.6, 3.8)), AABB(Vector3(-4.9, -1, -0.62), Vector3(6, 1.7, 1.24)),
			AABB(Vector3(-4.35, -1, -2.3), Vector3(1.7, 2.4, 1.6)), AABB(Vector3(-4.35, -1, 0.7), Vector3(1.7, 2.4, 1.6))]:
		if box.grow(-0.02).has_point(p):
			return true
	return Vector2(p.x + 3.5, p.y - 1.35).length() < 1.0 and absf(absf(p.z) - 2.48) < 0.16


## Lên đạn có thể bắt đầu ngay lúc đá rời máy (người chơi bỏ qua đường bay) hoặc nhiều giây sau.
func test_feet_on_the_ground(t: Checks) -> void:
	for wait: float in [0.0, 2.0, 4.0, 6.0]:
		for slope: Array in [[10.0, Vector2.RIGHT, 0.0], [10.0, Vector2.UP, 0.0], [10.0, Vector2(-0.7, 0.7), 40.0], [0.0, Vector2.RIGHT, -60.0]]:
			_check_feet(t, slope, wait)


func test_feet_at_every_aim(t: Checks) -> void:
	for wait: float in [0.0, 2.0, 4.0, 6.0]:
		for yaw: float in [0.0, 26.0, -26.0, 60.0, -60.0]:
			_check_feet(t, [10.0, Vector2.RIGHT, yaw], wait)


## `slope` là [độ dốc, hướng dốc, hướng ngắm]; lên đạn `wait` giây sau khi thả đá.
func _check_feet(t: Checks, slope: Array, wait: float) -> void:
	var rig := Rig.new(slope[0], slope[1], slope[2])
	# [chân thấp nhất cách đất nhiều nhất, chân chìm sâu nhất, chân trụ trượt nhiều nhất, người nhảy xa nhất].
	var worst := [0.0, 0.0, 0.0, 0.0]
	var through := []
	var fastest := [""]
	var before: Array[Array] = []
	var spots: Array[Vector3] = []
	var check := func() -> void:
		for i in 3:
			var person := rig.crew.people()[i]
			var lifts := PackedFloat32Array()
			var balls := _balls(person)
			for ball in balls:
				lifts.append(ball.y - rig.field.height_at(ball.x, ball.z))
			worst[0] = maxf(worst[0], minf(lifts[0], lifts[1]))
			worst[1] = maxf(worst[1], -minf(lifts[0], lifts[1]))
			if spots.size() == 3:
				# Lúc nào cũng có một chân đứng yên trên đất.
				var moved := INF
				for k in 2:
					if lifts[k] < 0.02:
						moved = minf(moved, balls[k].distance_to(before[i][k]))
				worst[2] = maxf(worst[2], moved)
				if person.position.distance_to(spots[i]) > worst[3]:
					worst[3] = person.position.distance_to(spots[i])
					fastest[0] = "người %d mốc %.2f" % [i, rig.machine.reload_progress()]
			for bone: StringName in [&"Hips", &"Chest", &"Head", &"ShinR", &"ShinL", &"FootR", &"FootL"]:
				var at := _bone(person, bone)
				var out := Vector3(at.x - rig.machine.position.x, 0, at.z - rig.machine.position.z).normalized()
				if _inside_frame(rig.machine, at - out * (BODY if bone in [&"Hips", &"Chest", &"Head"] else 0.05)):
					through.append("%s người %d mốc %.2f" % [bone, i, rig.machine.reload_progress()])
		before.assign(rig.crew.people().map(_balls))
		spots.assign(rig.crew.people().map(func(p: PersonView) -> Vector3: return p.position))
	rig.run(1.0)
	rig.shoot(wait, check)
	while rig.machine.reload_progress() < 1.0:
		rig.frame()
		check.call()
	for i in 180:
		rig.frame()
		check.call()
	t.ok(worst[0] < 0.15 and worst[1] < 0.15, "dốc %s, đợi %d giây: chân trụ hở %.3f m, chìm %.3f m" % [slope, wait, worst[0], worst[1]])
	t.ok(worst[2] < 0.02, "dốc %s, đợi %d giây: chân trụ trượt %.3f m một khung" % [slope, wait, worst[2]])
	t.ok(worst[3] < 0.12, "dốc %s, đợi %d giây: %s nhảy %.3f m một khung" % [slope, wait, fastest[0], worst[3]])
	t.ok(through.is_empty(), "dốc %s, đợi %d giây: xuyên khung: %s" % [slope, wait, through.slice(0, 4)])
	rig.free_all()


## Cả vòng lên đạn không ai đi xuyên qua ai, và không bị giục thì người nạp không phải chạy, kể cả lúc bê đá.
func test_crew_keeps_apart_and_does_not_run(t: Checks) -> void:
	for slope: float in [0.0, 10.0]:
		for yaw: float in [0.0, 26.0, -26.0, 60.0, -60.0]:
			for wait: float in [0.0, 4.0]:
				var rig := Rig.new(slope, Vector2.RIGHT, yaw)
				rig.run(1.0)
				rig.shoot(wait)
				# [hai người gần nhau nhất, lúc nào; người nạp nhanh nhất, m/s, lúc nào].
				var worst := [INF, 0.0, 0.0, 0.0]
				var before := rig.crew.people()[2].position
				while rig.machine.reload_progress() < 1.0:
					rig.frame()
					var people := rig.crew.people()
					for pair: Array in [[0, 1], [0, 2], [1, 2]]:
						var apart := people[pair[0]].position.distance_to(people[pair[1]].position)
						if apart < worst[0]:
							worst[0] = apart
							worst[1] = rig.machine.reload_progress()
					var speed := people[2].position.distance_to(before) / FRAME
					if speed > worst[2]:
						worst[2] = speed
						worst[3] = rig.machine.reload_progress()
					before = people[2].position
				var name := "dốc %d, ngắm %d, đợi %d giây" % [slope, yaw, wait]
				t.ok(worst[0] >= 0.5, "%s: hai người cách nhau %.2f m ở mốc %.2f" % [name, worst[0], worst[1]])
				t.ok(worst[2] <= 4.5, "%s: người nạp đi %.1f m/s ở mốc %.2f" % [name, worst[2], worst[3]])
				rig.free_all()


## Lúc đá rời máy không ai đứng trong đường quét của dây văng: ngắm hướng nào cũng vậy, và cả khi chỉnh
## thêm vài độ rồi bắn ngay, đúng lúc người nạp đang đổi từ bên này sang bên kia máy.
func test_nobody_in_the_path_of_the_sling(t: Checks) -> void:
	for yaw: float in [0.0, 10.0, 12.0, 14.0, 26.0, -26.0, 40.0, -40.0, 60.0, -60.0]:
		for turn: float in [0.0, 5.0, -5.0]:
			for wait: float in [0.0, 1.0, 2.0]:
				var rig := Rig.new(0.0, Vector2.RIGHT, yaw)
				rig.run(0.5)
				rig.state.aim.nudge(0, 0, turn)
				rig.machine.apply(rig.state, rig.field)
				rig.run(wait)
				var near := INF
				for i in 72:
					rig.machine.set_swing((i + 1) / 72.0)
					rig.frame()
					if i >= 60:
						for person in rig.crew.people():
							near = minf(near, absf((rig.machine.transform.affine_inverse() * person.position).z))
				t.ok(near > 1.0, "ngắm %d chỉnh %d, đợi %d giây: cách mặt phẳng dây văng %.2f m" % [yaw, turn, wait, near])
				rig.free_all()


## Khoảng cách từ `at` tới nan gần nhất của bánh `wheel`.
func _to_spoke(machine: Machine, wheel: Node3D, at: Vector3) -> float:
	var p := (machine.transform * wheel.transform).affine_inverse() * at
	var nearest := INF
	for k in 8:
		var shift := Vector3(0, 0, 0.12 if k % 2 == 0 else -0.12)
		var tip := Vector3.RIGHT.rotated(Vector3.BACK, TAU * k / 8.0)
		nearest = minf(nearest, p.distance_to(Geometry3D.get_closest_point_to_segment(p, shift, tip + shift)))
	return nearest


## Hai tay thay nhau bắt nan: tay đang bám thì đi liền với nan, tay kia với lên nan kế.
func test_hands_reach_the_spokes(t: Checks) -> void:
	for slope: Array in [[0.0, Vector2.RIGHT], [10.0, Vector2(0.6, 0.8)], [10.0, Vector2.RIGHT], [10.0, Vector2.LEFT]]:
		var rig := Rig.new(slope[0], slope[1], 25.0)
		rig.run(0.5)
		rig.shoot(3.5)
		var worst := 0.0
		var frames := 0
		var held := [0, 0]
		var jump := 0.0
		var before := [[], []]
		while rig.machine.reload_progress() < TrebuchetShape.WIND_TO:
			rig.frame()
			if rig.machine.reload_progress() < TrebuchetShape.WIND_FROM + 0.03:
				continue
			frames += 1
			for i in 2:
				var palms := _palms(rig.crew.people()[i])
				var gaps := palms.map(func(at: Vector3) -> float: return _to_spoke(rig.machine, rig.machine.wheels()[i], at))
				worst = maxf(worst, minf(gaps[0], gaps[1]))
				for k in 2:
					held[k] += 1 if gaps[k] < 0.12 else 0
					if not before[i].is_empty():
						jump = maxf(jump, palms[k].distance_to(before[i][k]))
				before[i] = palms
		t.ok(frames > 100, "kéo %d khung" % frames)
		t.ok(worst < 0.12, "dốc %s: tay đang bám cách nan %.3f m" % [slope, worst])
		t.ok(held[0] > frames * 1.2 and held[1] > frames * 1.2, "dốc %s: mỗi tay bám nan hơn 60%% thời gian: %s trên %d" % [slope, held, frames * 2])
		t.ok(jump < 0.13, "dốc %s: tay không nhảy: %.3f m một khung" % [slope, jump])
		rig.free_all()


func test_stone_changes_hands(t: Checks) -> void:
	for kind: Shell.Kind in [Shell.Kind.STONE_100, Shell.Kind.STONE_40, Shell.Kind.LIGHT]:
		var rig := Rig.new(6.0, Vector2(0.3, -0.9), -20.0)
		rig.state.aim.pick_shell(kind)
		rig.machine.apply(rig.state, rig.field)
		t.ok(_stones(rig.machine).size() == 1, "sẵn sàng: một viên trong túi")
		rig.run(0.5)
		rig.shoot(3.0)
		var last := Vector3.INF
		var seen := 0
		var hung := 0.0
		var jump := 0.0
		while rig.machine.reload_progress() < 1.0:
			rig.frame()
			var stones := _stones(rig.machine)
			t.ok(stones.size() <= 1 and (last == Vector3.INF or stones.size() == 1), "mốc %.2f: %d viên" % [rig.machine.reload_progress(), stones.size()])
			if stones.is_empty():
				continue
			seen += 1
			var at := stones[0]
			var palms := _palms(rig.crew.people()[2])
			var held := maxf(palms[0].distance_to(at), palms[1].distance_to(at))
			var on_pile := at.distance_to(rig.machine.spare_stone())
			hung = maxf(hung, minf(minf(held - 0.3, on_pile - 0.1), at.distance_to(rig.machine.pouch())))
			if last != Vector3.INF:
				jump = maxf(jump, at.distance_to(last))
			last = at
		t.ok(seen > 200, "thấy đá trong %d khung" % seen)
		t.ok(hung < 0.05, "đá rời tay, túi và đống %.3f m" % hung)
		t.ok(jump < 0.12, "đá nhảy %.3f m một khung" % jump)
		t.near(last.distance_to(rig.machine.pouch()), 0.0, 0.01, "cuối vòng nằm trong túi")
		rig.free_all()


## Ba người như của một kíp chưa bắn lần nào.
func _as_new(t: Checks, rig: Rig, name: String) -> void:
	var fresh := Rig.new(0.0, Vector2.RIGHT, rig.state.aim.yaw)
	fresh.run(0.1)
	for i in 3:
		var person := rig.crew.people()[i]
		var other := fresh.crew.people()[i]
		t.near(person.position.distance_to(other.position), 0.0, 0.05, "%s: người %d về chỗ" % [name, i])
		t.near(angle_difference(person.rotation.y, other.rotation.y), 0.0, 0.05, "%s: người %d quay đúng hướng" % [name, i])
		var stands := _balls(person)
		for k in 2:
			t.near(stands[k].distance_to(_balls(other)[k]), 0.0, 0.05, "%s: chân người %d" % [name, i])
		t.ok(_bone(person, &"Hips").y - person.position.y > 0.8, "%s: người %d đứng thẳng" % [name, i])
		for palm in _palms(person):
			t.ok(palm.y - person.position.y < 1.2, "%s: tay người %d đã buông" % [name, i])
	t.ok(_stones(rig.machine).size() == 1 and _stones(rig.machine)[0].is_equal_approx(fresh.machine.pouch()), "%s: một viên trong túi" % name)
	fresh.free_all()


func test_rushed_reload(t: Checks) -> void:
	for tenth in 10:
		for rest: float in [0.0, 3.0]:
			var rig := Rig.new()
			rig.shoot(rest)
			while rig.machine.reload_progress() < tenth * 0.1:
				rig.frame()
			rig.machine.finish_reload()
			for i in 24:
				rig.frame()
				t.ok(_stones(rig.machine).size() <= 1, "không có hai viên")
			_as_new(t, rig, "nghỉ %s giây, giục ở mốc %.1f" % [rest, tenth * 0.1])
			rig.free_all()


## Bị giục rồi bắn luôn, nhiều lần liền: không ai kẹt lại.
func test_shooting_again_and_again(t: Checks) -> void:
	var rig := Rig.new()
	for i in 4:
		rig.shoot(0.2 * i)
		rig.run(0.05 + 0.9 * i)
	rig.run(12.0)
	_as_new(t, rig, "sau bốn phát")
	rig.free_all()


## Lúc bắn thì lùi khỏi máy và ngẩng nhìn theo đá.
func test_crew_steps_back_and_looks_up(t: Checks) -> void:
	var rig := Rig.new()
	rig.run(1.0)
	var near := rig.crew.people().map(func(p: PersonView) -> float: return p.position.distance_to(rig.machine.position))
	rig.shoot(0.4)
	for i in 3:
		var person := rig.crew.people()[i]
		t.ok(person.position.distance_to(rig.machine.position) > near[i] + 0.2, "người %d lùi ra" % i)
		var face := person.skeleton.get_bone_pose(person.skeleton.find_bone(&"Head")).basis.z
		t.ok(face.y > 0.15, "người %d ngẩng đầu: %.2f" % [i, face.y])
	rig.free_all()


func test_crew_ducks(t: Checks) -> void:
	for far: bool in [false, true]:
		var rig := Rig.new()
		rig.run(0.5)
		rig.crew.duck(Vector2(100, 100) + Vector2(30 if far else 20, 0))
		rig.run(0.5)
		for i in 3:
			var high := _bone(rig.crew.people()[i], &"Head").y - rig.crew.people()[i].position.y
			t.ok(high > 1.35 if far else high < 1.25, "đá rơi cách %d m: đầu người %d cao %.2f m" % [30 if far else 20, i, high])
		rig.run(3.0)
		t.ok(_bone(rig.crew.people()[0], &"Head").y - rig.crew.people()[0].position.y > 1.35, "rồi đứng lên")
		rig.free_all()


func _crew(main: Node, state: MachineState) -> CrewView:
	return main._board._crews[state]


func _frame(main: Node, delta := FRAME) -> void:
	main._process(delta)
	for state: MachineState in main.flow.state.machines:
		main._board.machine_view(state)._process(delta)
	for crew: CrewView in main._board._crews.values():
		crew.step(delta)


func test_only_trebuchets_have_crews(t: Checks) -> void:
	var main := await GameDriver.open()
	for state: MachineState in main.flow.state.machines:
		t.ok(main._board._crews.has(state) == (state.kind == MachineState.Kind.TREBUCHET), state.label())
	t.ok(_crew(main, main.flow.state.selected).people().size() == 3, "mỗi máy ba người")
	main.free()


## Máy nào đổ, lúc nào, đất ra sao thì ba người cũng chạy thoát rồi ngồi xuống.
func test_crew_flees(t: Checks) -> void:
	var main := await GameDriver.open()
	var homes := {}
	for state: MachineState in main._board._crews:
		homes[state.label()] = _crew(main, state).people().map(func(p: PersonView) -> Vector3: return p.position)
	var i := 0
	for state: MachineState in main._board._crews:
		# Mỗi máy đổ ở một mốc: lúc chờ, vừa bắn xong, đang kéo, đang bê, đang đẩy đá.
		var view: Machine = main._board.machine_view(state)
		if i > 0:
			view.set_swing(1.0)
		if i > 1:
			view.start_reload()
			for k in roundi([0.0, 0.0, 0.3, 0.45, 0.56, 0.74][i] * 6.0 / FRAME):
				view._process(FRAME)
				_crew(main, state).step(FRAME)
		main.flow.field.dig_crater(state.xz + Vector2(3, 2), 2.0e6, main.c)
		i += 1
	GameDriver.knock_out(main._board._crews.keys())
	main._board.show_ground()
	main._board.drop_fallen(Vector2.RIGHT)
	var bounds: Rect2 = main.flow.field.bounds()
	for k in 600:
		_frame(main)
	for state: MachineState in main._board._crews:
		t.ok(_stones(main._board.machine_view(state)).is_empty(), "%s: không còn viên đá nào" % state.label())
		var castle := PropsLayout.castles().filter(func(block: Dictionary) -> bool: return block.side == state.side)[0].at as Vector2
		for person in _crew(main, state).people():
			var at := Vector2(person.position.x, person.position.z)
			t.ok(at.distance_to(state.xz) > 20.0, "%s: chạy được %.1f m" % [state.label(), at.distance_to(state.xz)])
			t.ok(bounds.has_point(at), "%s: còn trong bản đồ %s" % [state.label(), at])
			t.ok(at.distance_to(castle) < state.xz.distance_to(castle), "%s: chạy về phía thành" % state.label())
			t.ok(_bone(person, &"Hips").y - person.position.y < 0.4, "%s: đã ngồi" % state.label())
	for k in 2: GameDriver.press(main, KEY_F5)
	_frame(main)
	for state: MachineState in main._board._crews:
		for k in 3:
			var at := _crew(main, state).people()[k].position
			t.ok(at.distance_to(homes[state.label()][k]) < 0.05, "%s: chơi lại thì người %d về chỗ cũ" % [state.label(), k])
	t.ok(main._board.get_children().filter(func(n: Node) -> bool: return n is CrewView).size() == 6, "không còn kíp của ván trước")
	main.free()


## Máy trong khói thì cả kíp mất, kể cả người đang đi ở ngoài; người của máy khác đi vào khói cũng vậy.
func test_smoke_hides_people(t: Checks) -> void:
	var main := await GameDriver.open()
	var state: MachineState = main.flow.state.selected
	var crew := _crew(main, state)
	var radius: float = main.c.smoke_radius
	var smokes: Array[Dictionary] = [{"at": state.xz + Vector2(radius - 0.5, 0), "side": BLUE}]
	main._board.show_smokes(smokes)
	_frame(main)
	for person in crew.people():
		t.ok(not person.visible, "máy trong khói")
	var first := Vector2(crew.people()[0].position.x, crew.people()[0].position.z)
	smokes = [{"at": first + (first - state.xz).normalized() * (radius - 0.3), "side": BLUE}]
	t.ok(state.xz.distance_to(smokes[0].at) > radius, "máy ở ngoài khói")
	main._board.show_smokes(smokes)
	_frame(main)
	t.ok(not crew.people()[0].visible and crew.people()[1].visible, "chỉ người đứng trong khói mất")
	# Đá đang bê không được bay một mình.
	smokes = [{"at": state.xz, "side": BLUE}]
	main._board.show_smokes(smokes)
	var view: Machine = main._board.machine_view(state)
	view.set_swing(1.0)
	view.start_reload()
	while view.reload_progress() < 0.45:
		view._process(FRAME)
		crew.step(FRAME)
	t.ok(_stones(view).is_empty(), "không thấy đá trong tay người vô hình")
	main._board.show_smokes([] as Array[Dictionary])
	_frame(main)
	t.ok(crew.people().all(func(p: PersonView) -> bool: return p.visible) and _stones(view).size() == 1, "khói tan thì hiện lại")
	main.free()


## Máy ngã làm gốc của nó dời đi mấy mét; khói vẫn xét theo chỗ của máy trong trận, như lá cờ.
func test_smoke_hides_the_crew_of_a_fallen_machine(t: Checks) -> void:
	var main := await GameDriver.open()
	var state: MachineState = main.flow.state.selected
	var crew := _crew(main, state)
	GameDriver.knock_out([state])
	main._board.drop_fallen(Vector2.RIGHT)
	for i in 600:
		_frame(main)
	var view: Machine = main._board.machine_view(state)
	var moved := Vector2(view.position.x, view.position.z) - state.xz
	t.ok(moved.length() > 3.0, "gốc máy dời %.1f m" % moved.length())
	var radius: float = main.c.smoke_radius
	var smokes: Array[Dictionary] = [{"at": state.xz - moved.normalized() * (radius - 1.0), "side": BLUE}]
	main._board.show_smokes(smokes)
	_frame(main)
	t.ok(crew.people().all(func(p: PersonView) -> bool: return Vector2(p.position.x, p.position.z).distance_to(smokes[0].at) > radius or not p.visible), "ai trong khói cũng mất")
	t.ok(crew.people().any(func(p: PersonView) -> bool: return Vector2(p.position.x, p.position.z).distance_to(smokes[0].at) > radius), "có người đã ra ngoài khói")
	t.ok(crew.people().all(func(p: PersonView) -> bool: return not p.visible), "máy ngã trong khói thì cả kíp mất")
	main.free()


## Đánh bốn lượt bằng phím thật, có hoặc không có kíp, rồi lấy hết dữ liệu trận.
func _play(with_crews: bool) -> Array:
	var main := await GameDriver.open()
	main.next_seed = 11
	for i in 2: GameDriver.press(main, KEY_F5)
	if not with_crews:
		for crew: CrewView in main._board._crews.values():
			crew.free()
		main._board._crews.clear()
	for turn in 4:
		main.flow.state.selected.aim.nudge(0.1 * turn, 0, 8.0 * turn - 10.0)
		GameDriver.press(main, KEY_SPACE)
		for i in 90: _frame(main)
		while main.flow.director.phase != ShotDirector.Phase.LANDED:
			GameDriver.press(main, KEY_SPACE)
			_frame(main)
		for i in 60 * turn: _frame(main)
		GameDriver.press(main, KEY_ENTER)
		for i in 40: _frame(main)
	var state: MatchState = main.flow.state
	var result := [state.side, state.round_number, state.wind.current, main.flow.field.heights.duplicate(), main.flow.field.looseness.duplicate()]
	for machine in state.machines:
		result.append([machine.health, machine.standing, machine.shots, machine.aim.yaw, machine.tilt()])
	main.free()
	return result


func test_crew_does_not_touch_the_match(t: Checks) -> void:
	var with_crews := await _play(true)
	var without := await _play(false)
	t.ok(with_crews.size() == 15 and with_crews[1] > 1, "đã đánh qua một vòng")
	for i in with_crews.size():
		t.ok(with_crews[i] == without[i], "mục %d giống nhau" % i)


## Bốn dáng người chung một bộ xương, đúng giới hạn tam giác, dáng nghỉ trùng dáng trong mô hình.
func test_person_model(t: Checks) -> void:
	for look in PersonView.LOOKS:
		for prefix: Array in [["Near", 1500], ["Far", 300]]:
			var mesh := ModelLibrary.mesh("person", "%s%d" % [prefix[0], look])
			var count := 0
			for surface in mesh.get_surface_count():
				count += (mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			t.ok(count > 100 and count <= prefix[1], "%s%d: %d tam giác" % [prefix[0], look, count])
	var person := PersonView.new()
	person.setup(0, BLUE)
	person.show_pose({"hip": PersonView.HIP, "neck": PersonView.NECK, "knees": 0.0, "heading": [0.0, 0.0],
		"feet": [Vector3(-PersonView.HIP_SIDE, 0, 0), Vector3(PersonView.HIP_SIDE, 0, 0)]})
	for bone: StringName in PersonView.BONES:
		var i := person.skeleton.find_bone(bone)
		if bone.begins_with("Arm") or bone.begins_with("Fore"):
			continue
		var rest := person.skeleton.get_bone_rest(i)
		var pose := person.skeleton.get_bone_pose(i)
		t.ok(rest.origin.distance_to(pose.origin) < 0.06 and rest.basis.y.dot(pose.basis.y) > 0.98 and rest.basis.x.dot(pose.basis.x) > 0.98, "%s khớp mô hình" % bone)
	person.free()


## Bước đều theo quãng đường thì chân trụ đứng yên trên đất.
func test_walk_pose_does_not_slide(t: Checks) -> void:
	for carrying: bool in [false, true]:
		var slid := 0.0
		var before: Array = []
		for i in 200:
			var gone := i * 0.02
			var pose := PersonView.walk_pose(gone, carrying)
			var feet: Array = pose.feet.map(func(foot: Vector3) -> Vector3: return foot + Vector3(0, 0, gone))
			if not before.is_empty():
				slid = maxf(slid, minf(feet[0].distance_to(before[0]), feet[1].distance_to(before[1])))
			before = feet
		t.ok(slid < 1e-4, "chân trụ trượt %f m" % slid)
