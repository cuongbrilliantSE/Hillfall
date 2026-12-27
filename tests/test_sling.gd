extends RefCounted
## Dây văng, cú vung, viên đá nhập vào đường bay và máy tự lên đạn.

const BLUE := MachineState.Side.BLUE
const FRAME := 1.0 / 60.0
const RELEASING := ShotDirector.Phase.RELEASING
const FLYING := ShotDirector.Phase.FLYING
const LANDED := ShotDirector.Phase.LANDED


## Cú vung với `fps` khung hình mỗi giây; `seen` nhận dây văng sau mỗi khung.
func _swing(fps: int, seen := func(_sling: Sling) -> void: pass) -> Sling:
	var sling := Sling.new()
	sling.setup(TrebuchetShape.tip_at(TrebuchetShape.swing_angle(0.0)), TrebuchetShape.POUCH_REST)
	seen.call(sling)
	var frames := roundi(ShotDirector.RELEASE_TIME * fps)
	for i in frames:
		sling.step(TrebuchetShape.tip_at(TrebuchetShape.swing_angle(float(i + 1) / frames)), 1.0 / fps)
		seen.call(sling)
	return sling


func _length(points: PackedVector2Array) -> float:
	var total := 0.0
	for i in points.size() - 1:
		total += points[i].distance_to(points[i + 1])
	return total


func test_sling_keeps_its_length(t: Checks) -> void:
	# [lệch chiều dài nhiều nhất, điểm chìm sâu nhất so với mặt máng hoặc chân máy].
	var worst := [0.0, 0.0]
	var watch := func(sling: Sling) -> void:
		var points := sling.points()
		worst[0] = maxf(worst[0], absf(_length(points) - 3.3))
		for point in points:
			var floor_height := 0.6 if point.x > -4.9 and point.x < 1.2 else 0.0
			worst[1] = maxf(worst[1], floor_height - point.y)
	for fps: int in [30, 60, 144]:
		var sling := _swing(fps, watch)
		sling.release()
		for i in fps * 4:
			sling.step(TrebuchetShape.tip_at(TrebuchetShape.free_angle(float(i + 1) / fps)), 1.0 / fps)
			watch.call(sling)
	t.ok(worst[0] <= 3.3 * 0.03, "dài lệch nhiều nhất %.3f m" % worst[0])
	t.ok(worst[1] <= 0.0, "chìm sâu nhất %.3f m" % worst[1])


func test_sling_throws_forward(t: Checks) -> void:
	var sling := _swing(60)
	var speed := sling.velocity()
	var at := sling.points()[-1]
	t.ok(speed.x > 5.0 and speed.y > 5.0, "tốc độ lúc thả %s" % speed)
	t.ok(at.y > TrebuchetShape.PIVOT_HEIGHT + 2.0, "thả ở %s" % at)


func test_sling_is_repeatable(t: Checks) -> void:
	t.ok(_swing(60).points() == _swing(60).points(), "cùng nhịp thì cùng kết quả")
	var ends := [30, 60, 144].map(func(fps: int) -> Vector2: return _swing(fps).points()[-1])
	t.ok(ends[0].distance_to(ends[2]) < 0.5 and ends[1].distance_to(ends[2]) < 0.5, "chỗ thả %s" % [ends])


## Một khung hình của cả trận: điều khiển trước, máy sau, như trong cây cảnh.
func _frame(main: Node, delta := FRAME) -> void:
	main._process(delta)
	for state: MachineState in main.flow.state.machines:
		main._board.machine_view(state)._process(delta)


## Những viên đá đang vẽ của máy `view`: trong túi hoặc đang bay.
func _drawn_stones(main: Node, view: Machine) -> Array[Vector3]:
	var found: Array[Vector3] = []
	if view._shape._stone.visible:
		found.append(view.pouch())
	for shell: MeshInstance3D in main._board._shells.values():
		if shell.visible:
			found.append(shell.position)
	return found


func test_shell_joins_the_flight(t: Checks) -> void:
	for shot: Array in [[0.0, 30.0], [0.5, 45.0], [1.0, 70.0]]:
		var main := await GameDriver.open()
		var shooter: MachineState = main.flow.state.selected
		shooter.aim.nudge(shot[0] - shooter.aim.power, shot[1] - shooter.aim.elevation, 20)
		var view: Machine = main._board.machine_view(shooter)
		GameDriver.press(main, KEY_SPACE)
		var before := view.pouch()
		var longest := 0.0
		var flown := 0
		for i in 150:
			_frame(main)
			var stones := _drawn_stones(main, view)
			t.ok(stones.size() == 1, "khung %d: vẽ %d viên" % [i, stones.size()])
			longest = maxf(longest, before.distance_to(stones[0]))
			before = stones[0]
			if main.flow.director.phase == FLYING:
				flown += 1
				if flown * FRAME > 0.3 + FRAME:
					t.near(stones[0].distance_to(main.flow.director.stone_position()), 0.0, 1e-3, "nhập vào đường bay")
		t.ok(flown > 40, "đã bay %d khung" % flown)
		t.ok(longest <= 2.5, "lực %s, góc %s: nhảy xa nhất %.2f m" % [shot[0], shot[1], longest])
		main.free()


## Tay đòn, hai tời và dây không nhảy: từ lúc sẵn sàng, qua lúc bắn, tới lúc lên đạn xong.
func test_reload_moves_without_jumps(t: Checks) -> void:
	for hurry_at: float in [2.0, 0.0, 0.3, 0.75, 0.95]:
		var view := _shot_machine()
		view.start_reload()
		var hurried := false
		var tip := view.pouch()
		var arm: float = view._shape._arm.rotation.z
		var points: PackedVector2Array = view._shape._sling.points()
		var seconds := 0.0
		while view.reload_progress() < 1.0 and seconds < 10.0:
			if view.reload_progress() >= hurry_at and not hurried:
				hurried = true
				seconds = 0.0
				view.finish_reload()
			var was := view.reload_progress()
			view._process(FRAME)
			seconds += FRAME
			t.ok(view.reload_progress() > was, "luôn tiến")
			var now: PackedVector2Array = view._shape._sling.points()
			var step := 0.0
			for i in now.size():
				step = maxf(step, now[i].distance_to(points[i]))
			# Bị giục từ đầu thì đầu tay đòn đi 11 m trong một phần tư giây, dây quất còn nhanh hơn.
			t.ok(step < (3.0 if hurried else 0.3), "giục từ %s, mốc %.2f: dây nhảy %.2f m" % [hurry_at, view.reload_progress(), step])
			t.ok(absf(view._shape._arm.rotation.z - arm) < (0.35 if hurried else 0.05), "tay đòn không giật")
			points = now
			arm = view._shape._arm.rotation.z
			tip = view.pouch()
		if hurried:
			t.ok(seconds <= 0.4 + 1e-3, "giục ở %s thì xong sau %.2f giây" % [hurry_at, seconds])
		else:
			t.near(seconds, 6.0, 0.3, "tự kéo khoảng 6 giây")
		var fresh := Machine.new(MachineState.Kind.TREBUCHET, Color.BLUE)
		t.ok(points == fresh._shape._sling.points() and tip.is_equal_approx(view.transform * fresh.pouch()), "về đúng thế đã lên đạn")
		t.ok(is_equal_approx(arm, fresh._shape._arm.rotation.z) and view._shape._stone.visible, "tay đòn và đá như mới")
		fresh.free()
		view.free()


## Trebuchet vừa bắn xong, dây còn đung đưa.
func _shot_machine() -> Machine:
	var field := TerrainField.new()
	var view := Machine.new(MachineState.Kind.TREBUCHET, Color.BLUE)
	view.apply(MachineState.new(Vector2(100, 100), 0.0, field, Tuning.new()), field)
	view.set_swing(1.0)
	_run(view, 1.0)
	return view


func _run(view: Machine, seconds: float) -> void:
	for i in roundi(seconds / FRAME):
		view._process(FRAME)


func test_swinging_comes_to_rest(t: Checks) -> void:
	var view := _shot_machine()
	t.ok(view._shape.moving(), "vừa bắn thì còn đung đưa")
	_run(view, 14.0)
	t.ok(not view._shape.moving(), "rồi đứng yên, thôi tính dây")
	var still: PackedVector2Array = view._shape._sling.points()
	t.near(still[-1].x, still[0].x, 0.05, "túi treo thẳng dưới đầu tay đòn")
	_run(view, 0.5)
	t.ok(view._shape._sling.points() == still, "yên hẳn")
	view.free()


func test_reload_never_blocks(t: Checks) -> void:
	var main := await GameDriver.open()
	var first: MachineState = main.flow.state.selected
	var view: Machine = main._board.machine_view(first)
	GameDriver.shoot(main)
	t.ok(main.flow.director.phase == LANDED and view.reload_progress() == 0.0, "vừa bắn xong")
	# Đất yên là bấm được ngay, không đợi máy.
	GameDriver.end_turn(main)
	t.ok(main.flow.state.side != BLUE, "đã sang lượt Đỏ")
	_frame(main)
	t.ok(view.reload_progress() > 0.0 and view.reload_progress() < 0.1, "máy Xanh tự kéo tời")
	GameDriver.end_turn(main)
	t.ok(main.flow.state.selected == first and view.reload_progress() < 1.0, "Xanh chọn lại máy đang kéo")
	_frame(main, 0.1)
	GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.director.phase == RELEASING and view.reload_progress() < 1.0, "bắn được ngay")
	var seconds := 0.0
	while main.flow.director.phase == RELEASING:
		_frame(main)
		seconds += FRAME
		if seconds > 0.42 and seconds < 1.1:
			t.ok(view.reload_progress() == 1.0, "kéo xong trong 0,4 giây rồi vung")
	t.near(seconds, ShotDirector.RELEASE_TIME, FRAME * 1.5, "đạn rời máy đúng lúc")
	t.ok(view._shape._sling.velocity().x > 5.0, "cú vung gấp vẫn ném về trước")
	# Từ lúc chạm tới lúc bấm được Kết thúc lượt: chỉ do luật quyết định.
	GameDriver.press(main, KEY_SPACE)
	GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.director.phase == LANDED, "đất yên")
	t.ok(main.flow.end_turn(), "kết thúc lượt được ngay")
	# Phát sau, khi máy đã tự lên đạn xong: vung từ khung đầu, không còn đợi như phát bị giục.
	_frame(main, 0.6)
	for i in 420: view._process(FRAME)
	t.ok(view.reload_progress() == 1.0, "tự lên đạn xong")
	GameDriver.end_turn(main)
	t.ok(main.flow.state.selected == first, "lại tới máy đó")
	GameDriver.press(main, KEY_SPACE)
	for i in 12: _frame(main)
	var wanted := TrebuchetShape.swing_angle(main.flow.director.phase_progress())
	t.near(rad_to_deg(view._shape._arm.rotation.z), wanted, 0.01, "phát sau vung đúng nhịp thường")
	for i in 2: GameDriver.press(main, KEY_F5)
	for state: MachineState in main.flow.state.machines:
		var fresh: Machine = main._board.machine_view(state)
		t.ok(fresh.reload_progress() == 1.0 and not fresh._shape.moving(), "%s đã lên đạn" % state.label())
	main.free()


## Từ lúc chạm tới lúc Enter kết thúc được lượt là việc của luật; hình ảnh không được kéo dài nó.
func test_time_from_impact_to_end_turn(t: Checks) -> void:
	var main := await GameDriver.open()
	main.next_seed = 7
	for i in 2: GameDriver.press(main, KEY_F5)
	var aim: AimState = main.flow.state.selected.aim
	aim.nudge(0.62 - aim.power, 0, 10)
	GameDriver.press(main, KEY_SPACE)
	while main.flow.director.phase in [RELEASING, FLYING]:
		_frame(main)
	var steps := 0
	while main.flow.state.side == BLUE and steps < 600:
		_frame(main)
		steps += 1
		GameDriver.press(main, KEY_ENTER)
	t.ok(steps == 4, "kết thúc được lượt sau %d nhịp" % steps)
	main.free()


## Bỏ qua ngay lúc đang vung hoặc đang kéo dở: không còn đá trong túi, máy coi như đã bắn.
func test_skip_leaves_nothing_half_done(t: Checks) -> void:
	for wait: float in [0.0, 0.1, 0.6]:
		var main := await GameDriver.open()
		var view: Machine = main._board.machine_view(main.flow.state.selected)
		GameDriver.shoot(main)
		for i in 2: GameDriver.end_turn(main)
		GameDriver.press(main, KEY_SPACE)
		if wait > 0.0: _frame(main, wait)
		GameDriver.press(main, KEY_SPACE)
		_frame(main)
		t.ok(not view._shape._stone.visible and view.reload_progress() == 0.0, "đợi %s: túi rỗng" % wait)
		t.near(_length(view._shape._sling.points()), 3.3, 0.1, "dây còn nguyên")
		main.free()


func test_ballista_reloads_too(t: Checks) -> void:
	var view := Machine.new(MachineState.Kind.BALLISTA, Color.BLUE)
	var drawn: float = view._shape.slider.position.x
	view.set_swing(1.0)
	t.ok(view.reload_progress() == 0.0 and not view._shape._bolt.visible, "vừa bắn")
	view.start_reload()
	_run(view, 3.0)
	t.ok(view._shape.slider.position.x > drawn and view.reload_progress() < 1.0, "đang kéo")
	view.finish_reload()
	_run(view, 0.4)
	t.ok(view.reload_progress() == 1.0 and view._shape._bolt.visible, "đã lên tên")
	t.near(view._shape.slider.position.x, drawn, 1e-5, "dây căng như cũ")
	view.free()


## Máy đổ lúc nào thì dây và viên đá cũng mất, và máy thôi kéo tời.
func test_fallen_machine_drops_its_ropes(t: Checks) -> void:
	for part: float in [0.0, 0.3, 0.9, 1.0]:
		var view := _shot_machine()
		view.start_reload()
		_run(view, 6.2 * part)
		view.fall(Vector2.RIGHT)
		view.finish_reload()
		var arm: float = view._shape._arm.rotation.z
		_run(view, 1.0)
		for node: MeshInstance3D in view._shape.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is RopeView or n == view._shape._stone):
			t.ok(not node.is_visible_in_tree() and not node.visible, "ngã ở mốc %s: %s mất" % [part, node.name])
		t.ok(view._shape._arm.rotation.z == arm, "tay đòn đứng im")
		view.free()


## Đống đá quay theo hướng ngắm cùng với máy, chỗ nào cũng nằm trên đất; máy đổ thì nó nằm yên.
func test_stone_pile_turns_with_the_machine(t: Checks) -> void:
	var main := await GameDriver.open()
	var state: MachineState = main.flow.state.selected
	var view: Machine = main._board.machine_view(state)
	var pile: Node3D = view._shape.pile
	var field: TerrainField = main.flow.field
	var from := view.transform.basis.x
	var start := view.stone_pile()
	for yaw: float in [0.0, 26.0, 60.0, -60.0]:
		state.aim.nudge(0, 0, yaw - state.aim.yaw)
		# Theo ngay trong lần chỉnh, không đợi khung hình sau.
		var at := view.stone_pile()
		t.near(pile.global_position.distance_to(at), 0.0, 1e-3, "ngắm %d: vẽ đúng chỗ" % yaw)
		t.near(at.y, field.height_at(at.x, at.z), 1e-3, "ngắm %d: nằm trên đất" % yaw)
		var turned := Vector2(start.x, start.z) - state.xz
		turned = turned.rotated(deg_to_rad(yaw))
		t.near((Vector2(at.x, at.z) - state.xz).distance_to(turned), 0.0, 1e-3, "ngắm %d: quay đúng bằng máy" % yaw)
	t.ok(view.transform.basis.x.angle_to(from) > 0.9, "máy có quay")
	var at := view.stone_pile()
	field.dig_crater(Vector2(at.x, at.z), 1.0e5, main.c)
	main._board.show_ground()
	at = view.stone_pile()
	t.near(at.y, field.height_at(at.x, at.z), 1e-3, "nằm trên đáy hố")
	view.fall(Vector2.DOWN)
	_run(view, 1.0)
	t.near(pile.global_position.distance_to(at), 0.0, 1e-3, "máy đổ thì đống đá không đổ theo")
	main.free()


## Hai tời quay theo tay đòn và về đúng góc cũ khi lên đạn xong.
func test_wheels_follow_the_arm(t: Checks) -> void:
	var view := Machine.new(MachineState.Kind.TREBUCHET, Color.BLUE)
	var wheels := view.wheels()
	t.ok(wheels.size() == 2 and wheels[0].position.z < -2.0 and wheels[1].position.z > 2.0, "trái trước, phải sau")
	var loaded := wheels[0].rotation.z
	view.set_swing(1.0)
	_run(view, 1.0)
	view.start_reload()
	_run(view, 2.0)
	var middle := view._shape._wheel_angle as float
	_run(view, 0.5)
	t.ok(view._shape._wheel_angle > middle, "kéo thì quay một chiều")
	_run(view, 4.0)
	t.near(angle_difference(wheels[0].rotation.z, loaded), 0.0, 1e-4, "về góc cũ")
	t.ok(wheels[0].rotation == wheels[1].rotation, "hai tời quay cùng nhau")
	view.free()
