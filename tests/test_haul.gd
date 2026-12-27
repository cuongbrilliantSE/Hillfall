extends RefCounted
## Phím mũi tên trong cảnh chính: máy, kíp, cây, vệt bánh và camera cùng đi.

const BLUE := MachineState.Side.BLUE
const FRAME := 1.0 / 60.0


static func hold(main: Node, key: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	main.get_viewport().push_input(event)


func _run(main: Node, seconds: float) -> void:
	for i in roundi(seconds / FRAME):
		main._process(FRAME)
		main._camera_rig._process(FRAME)
		for crew: CrewView in main._board._crews.values():
			crew.step(FRAME)


func test_arrows_follow_the_camera(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.press(main, KEY_2)
	GameDriver.rest_camera(main)
	var machine: MachineState = main.flow.state.selected
	var start := machine.xz
	hold(main, KEY_UP)
	_run(main, 1.0)
	hold(main, KEY_UP, false)
	t.ok(machine.xz.x > start.x + 3.0 and absf(machine.xz.y - start.y) < 0.5, "tiến: %s → %s" % [start, machine.xz])
	start = machine.xz
	_run(main, 0.5)
	t.ok(machine.xz == start, "thả phím thì dừng")
	hold(main, KEY_RIGHT)
	_run(main, 1.0)
	hold(main, KEY_RIGHT, false)
	t.ok(machine.xz.y > start.y + 3.0 and absf(machine.xz.x - start.x) < 0.5, "sang phải: %s → %s" % [start, machine.xz])
	main._camera_rig.orbit(Vector2(90.0 / CameraRig.DEG_PER_PIXEL, 0))
	start = machine.xz
	hold(main, KEY_UP)
	_run(main, 0.5)
	hold(main, KEY_UP, false)
	t.ok(machine.xz.y > start.y + 1.0, "xoay camera thì tiến theo camera")
	main.free()


func test_picture_follows(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.press(main, KEY_2)
	GameDriver.rest_camera(main)
	var machine: MachineState = main.flow.state.selected
	var view: Machine = main._board.machine_view(machine)
	var turned: float = view._shape.road_wheels[0].rotation.z
	var pivot: Vector3 = main._camera_rig.pivot
	var start := machine.xz
	hold(main, KEY_UP)
	_run(main, 2.0)
	var crew: CrewView = main._board._crews[machine]
	for person in crew.people():
		var away := Vector2(person.position.x, person.position.z).distance_to(machine.xz)
		t.ok(away > 2.0 and away < 9.0, "người đi cùng máy: cách %.1f m" % away)
	hold(main, KEY_UP, false)
	_run(main, 0.2)
	var went := machine.xz.x - start.x
	t.ok(Vector2(view.position.x, view.position.z).distance_to(machine.xz) < 0.01, "hình đúng chỗ")
	t.near(turned - view._shape.road_wheels[0].rotation.z, went / view._shape.road_radius, 0.02, "bánh lăn đúng quãng")
	t.near(main._camera_rig.pivot.x - pivot.x, went, 0.01, "camera theo máy")
	var worn: int = main._board._terrain._worn[(roundi(start.y + 1.9) * TerrainField.SIZE_X + roundi(start.x + went * 0.5)) * 2 + 1]
	t.ok(worn > 100, "vệt bánh trên cỏ: %d" % worn)
	_run(main, 6.0)
	for person in crew.people():
		t.ok(Vector2(person.position.x, person.position.z).distance_to(machine.xz) < 7.5, "xong thì về chỗ quanh máy")
	t.ok(main._hud._drive.text.contains("m"), main._hud._drive.text)
	main.free()


## Cây trên lối đi bị xô đổ, cây ở xa đứng nguyên.
func test_trees_fall_aside(t: Checks) -> void:
	var main := await GameDriver.open()
	var props: PropsView = main._board._props
	var tree: PropsView.Prop = props.props.filter(func(prop: PropsView.Prop) -> bool: return prop.kind == &"pine_a")[0]
	var before := props.standing_count()
	props.push_over(tree.at + Vector2(1.0, 0.0), 4.0, Vector2.RIGHT)
	t.ok(tree.state == PropsView.State.FALLEN, "cây đổ")
	t.ok(tree.lean.x < 0.7, "không đổ đè lên máy")
	t.ok(before - props.standing_count() < 40, "chỉ cây gần: %d" % (before - props.standing_count()))
	main.free()


## Giữ phím qua lúc chuyển lượt thì máy phe kia không tự chạy.
func test_held_arrow_stops_at_the_turn(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.press(main, KEY_2)
	hold(main, KEY_UP)
	_run(main, 0.3)
	GameDriver.press(main, KEY_ENTER)
	var red: MachineState = main.flow.state.selected
	var start := red.xz
	_run(main, 1.0)
	t.ok(main.flow.state.side == MachineState.Side.RED and red.xz == start, "Đỏ đứng yên")
	main.free()


func test_second_machine_is_refused_with_a_reason(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.press(main, KEY_2)
	hold(main, KEY_UP); _run(main, 0.2); hold(main, KEY_UP, false)
	GameDriver.press(main, KEY_5)
	hold(main, KEY_UP); _run(main, 0.2); hold(main, KEY_UP, false)
	t.ok(main._hud._message.text.contains("Mỗi lượt chỉ kéo được một máy"), main._hud._message.text)
	main.free()
