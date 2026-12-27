extends RefCounted
## Bắn nhiều phát liền như một buổi chơi; sau mỗi phát đất và hình phải còn đúng.

## Lực, góc, hướng, gió. Rải khắp bản đồ.
const SHOTS := [
	[0.5, 45.0, 0.0, Vector3(3, 0, 1)],
	[0.42, 45.0, 5.0, Vector3.ZERO],
	[0.0, 70.0, -60.0, Vector3(-12, -2, 0)],
	[0.43, 45.0, 5.0, Vector3(0, 0, 2)],
	[1.0, 30.0, 20.0, Vector3(5, 1, -5)],
	[0.3, 60.0, -20.0, Vector3(0, 2, 12)],
	[0.44, 45.0, 5.0, Vector3(1, 0, 0)],
	[1.0, 70.0, 5.0, Vector3(-4, 0, 3)],
	[0.42, 45.0, 6.0, Vector3.ZERO],
	[0.0, 30.0, 0.0, Vector3(-6, 0, -6)],
	[0.45, 45.0, 5.0, Vector3.ZERO],
	[1.0, 45.0, -10.0, Vector3(8, -1, 0)],
]
## Độ dốc được phép vượt giới hạn, m trên mỗi mét ngang.
const MARGIN := 0.05


func test_twelve_shots_keep_the_world_sound(t: Checks) -> void:
	var main := await GameDriver.open()
	var fresh: PackedFloat32Array = main.flow.field.heights.duplicate()
	var changed := 0
	for i in SHOTS.size():
		var shot: Array = SHOTS[i]
		var state: MatchState = main.flow.state
		# Lần lượt mọi máy: hai phe thay phiên, mỗi phe Tab sang máy kế.
		if i >= 2: GameDriver.press(main, KEY_TAB)
		var shooter := state.selected
		shooter.aim.nudge(shot[0] - shooter.aim.power, shot[1] - shooter.aim.elevation, shot[2] - shooter.aim.yaw)
		state.wind.current = shot[3]
		GameDriver.press(main, KEY_SPACE)
		t.ok(main.flow.director.phase == ShotDirector.Phase.RELEASING, "phát %d bắn được" % i)
		for step in 2: GameDriver.press(main, KEY_SPACE)
		changed += _check_ground(t, main.flow.field, fresh, "phát %d" % i)
		for machine in state.machines:
			var view: Machine = main._board.machine_view(machine)
			view._process(Machine.FALL_TIME)
			var drawn_standing: bool = view.basis.y.y > cos(deg_to_rad(main.c.topple_deg + 5.0))
			t.ok(drawn_standing == machine.standing, "phát %d: %s đứng hay nằm đúng dữ liệu" % [i, machine.label()])
		GameDriver.end_turn(main)
		t.ok(state.side == (i + 1) % 2, "phát %d: đổi lượt" % i)
		if i % 6 == 5:
			GameDriver.press(main, KEY_K)
			t.ok(not main.flow.is_over(), "phát %d: kê lại không làm hỏng trận" % i)
			for step in 2: GameDriver.end_turn(main)
	t.ok(changed > 1000, "có đất đổi để kiểm, %d điểm" % changed)
	for step in 2: GameDriver.press(main, KEY_F5)
	t.ok(main.flow.field.heights == fresh, "chơi lại trên đất mới")
	main.free()


## Kiểm mọi điểm đã đổi và các cặp hàng xóm của nó. Trả số điểm đã đổi.
func _check_ground(t: Checks, f: TerrainField, fresh: PackedFloat32Array, label: String) -> int:
	var heights := f.heights
	var changed := 0
	var infinite := 0
	var too_low := 0
	var too_steep := 0
	var c := Tuning.new()
	var tan_grass := tan(deg_to_rad(c.angle_grass))
	var tan_loose := tan(deg_to_rad(c.angle_loose))
	for i in heights.size():
		if heights[i] == fresh[i]:
			continue
		changed += 1
		if not is_finite(heights[i]):
			infinite += 1
			continue
		if heights[i] < f.bedrock[i] - 1e-3:
			too_low += 1
		var x := i % TerrainField.SIZE_X
		var z := i / TerrainField.SIZE_X
		for dz in range(maxi(z - 1, 0), mini(z + 2, TerrainField.SIZE_Z)):
			for dx in range(maxi(x - 1, 0), mini(x + 2, TerrainField.SIZE_X)):
				var j := dz * TerrainField.SIZE_X + dx
				if j == i:
					continue
				var top := i if heights[i] > heights[j] else j
				var length := sqrt(2.0) if dx != x and dz != z else 1.0
				var limit := lerpf(tan_grass, tan_loose, f.looseness[top]) + MARGIN
				# Đá gốc lộ ra thì dốc bao nhiêu cũng đứng.
				if absf(heights[i] - heights[j]) > limit * length and heights[top] - f.bedrock[top] > 0.01:
					too_steep += 1
	t.ok(infinite == 0, "%s: %d điểm không hữu hạn" % [label, infinite])
	t.ok(too_low == 0, "%s: %d điểm dưới đá gốc" % [label, too_low])
	t.ok(too_steep == 0, "%s: %d cặp quá dốc" % [label, too_steep])
	return changed
