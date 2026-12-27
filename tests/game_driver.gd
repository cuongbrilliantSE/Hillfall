class_name GameDriver
## Mở cảnh chính rồi đưa phím và chuột thật qua cửa sổ. Dùng chung cho các kiểm thử.

const BLUE := MachineState.Side.BLUE
const RED := MachineState.Side.RED
## Chỗ trống trên bản đồ, không có máy hay nút nào.
const MAP_POINT := Vector2(960, 700)


## Trận mới, lặng gió, camera đã đứng yên sau lưng Xanh 1. Không `reacting` thì kíp nào cũng mệt và hết khiên,
## để Space xem nhanh được ngay. Mặc định hai người chơi.
static func open(reacting := false, against_computer := false) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.size = Vector2i(1920, 1080)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.next_seed = 5
	main.settings_path = ""
	main.against_computer = against_computer
	tree.root.add_child(main)
	# Đợi giao diện xếp chỗ xong.
	await tree.process_frame
	await tree.process_frame
	main.flow.state.wind.current = Vector3.ZERO
	if not reacting:
		no_reactions(main.flow)
	rest_camera(main)
	return main


static func no_reactions(flow: MatchFlow) -> void:
	for state in flow.state.machines:
		state.tired_until = 99
		state.shield_left = false
	for castle in flow.state.castles:
		castle.screens_left = 0


static func rest_camera(main: Node) -> void:
	for i in 3: main._camera_rig._process(5.0)


static func press(main: Node, key: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	event.echo = echo
	main.get_viewport().push_input(event)


## Kết thúc lượt rồi đợi qua khoảng bỏ qua Enter ở đầu lượt mới.
static func end_turn(main: Node) -> void:
	press(main, KEY_ENTER)
	main._process(0.6)


static func button(main: Node, at: Vector2, pressed: bool, index := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = index
	event.pressed = pressed
	event.button_mask = (1 << (index - 1)) if pressed else 0
	main.get_viewport().push_input(event, true)


static func move(main: Node, from: Vector2, to: Vector2, mask := 1) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	event.global_position = to
	event.relative = to - from
	event.button_mask = mask
	main.get_viewport().push_input(event, true)


static func click_at(main: Node, at: Vector2) -> void:
	button(main, at, true)
	button(main, at, false)


static func click(main: Node, control: Control) -> void:
	click_at(main, control.get_global_rect().get_center())


static func machine(main: Node, side: MachineState.Side, number: int) -> MachineState:
	return main.flow.state.machines[side * 5 + number - 1]


## Điểm trên màn hình ở giữa thân máy.
static func on_screen(main: Node, state: MachineState) -> Vector2:
	var view: Machine = main._board.machine_view(state)
	return main.get_viewport().get_camera_3d().unproject_position(view.position + Vector3.UP * 3.0)


## Bắn rồi bấm Space tới khi đất yên; máy vẫn ở pha LANDED.
static func shoot(main: Node) -> void:
	for i in 3: press(main, KEY_SPACE)


## Cho đất dưới máy dốc `deg` độ theo trục x.
static func tilt_ground(main: Node, state: MachineState, deg: float) -> void:
	var field: TerrainField = main.flow.field
	for z in range(int(state.xz.y) - 10, int(state.xz.y) + 11):
		for x in range(int(state.xz.x) - 10, int(state.xz.x) + 11):
			field.heights[z * TerrainField.SIZE_X + x] = 30.0 + tan(deg_to_rad(deg)) * (x - state.xz.x)


static func knock_out(states: Array) -> void:
	for state: MachineState in states:
		state.take_damage(1000.0)


## Chỉnh máy đang chọn cho đạn trúng hộp của `target`. Trả false nếu không tìm được.
static func aim_at(main: Node, target: MachineState) -> bool:
	var shooter: MachineState = main.flow.state.selected
	var bearing := rad_to_deg((target.xz - shooter.xz).angle())
	shooter.aim.nudge(-1.0, 0, wrapf(bearing - shooter.yaw, -180.0, 180.0))
	for i in 101:
		var flight: FlightResult = main.flow.director.predict(shooter, main.flow.state.wind.current)
		if flight.outcome == FlightResult.Outcome.MACHINE and target.xz.distance_to(Vector2(flight.end_position.x, flight.end_position.z)) < 8.0:
			return true
		shooter.aim.nudge(0.01, 0, 0)
	return false
