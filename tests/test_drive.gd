extends RefCounted
## Kéo máy đi trong lượt: quãng đường, chỗ cấm, tốn sức theo đất, và luật mỗi lượt một máy.

const STEP := 1.0 / 60.0

var c := Tuning.new()


func _flow() -> MatchFlow:
	var flow := MatchFlow.new(c)
	flow.start(5)
	return flow


## Đất phẳng, một máy ở giữa, không cây không nhà.
func _flat(more: Array[Vector2] = []) -> Array:
	var field := TerrainField.new()
	field.set_bedrock(12.0)
	var machines: Array[MachineState] = [MachineState.new(Vector2(256, 60), 0.0, field, c)]
	for at in more:
		machines.append(MachineState.new(at, 180.0, field, c, MachineState.Kind.TREBUCHET, MachineState.Side.RED))
	return [DriveRules.new(field, machines, [], c), machines[0], field]


## Giữ phím theo `way` trong `seconds` giây.
func _hold(flow: MatchFlow, way: Vector2, seconds: float) -> void:
	for i in roundi(seconds / STEP):
		flow.drive(way, STEP)
		flow.advance(STEP)


func test_grass_reach(t: Checks) -> void:
	var made := _flat()
	var went: Vector2 = made[0].move(made[1], Vector2.RIGHT, 100.0, 25.0)
	t.near(went.x, 25.0, 0.01, "đi được")
	t.near(went.y, 25.0, 0.01, "tốn")
	t.near(made[1].xz.x, 281.0, 0.01, "chỗ mới")


func test_loose_soil_and_uphill_cost_double(t: Checks) -> void:
	var made := _flat()
	made[2].looseness.fill(1.0)
	t.near(made[0].move(made[1], Vector2.RIGHT, 100.0, 25.0).x, 12.5, 0.01, "đất tơi")
	made = _flat()
	for i in made[2].heights.size():
		made[2].heights[i] = 0.15 * (i % TerrainField.SIZE_X)
	t.near(made[0].move(made[1], Vector2.RIGHT, 100.0, 25.0).x, 12.5, 0.01, "lên dốc")
	t.near(made[0].move(made[1], Vector2.LEFT, 100.0, 25.0).x, 25.0, 0.01, "xuống dốc")


func test_trail_and_woods(t: Checks) -> void:
	var flow := _flow()
	var trail := BattleMap.PATHS[0][BattleMap.PATHS[0].size() - 10]
	t.near(flow.rules.cost_at(trail, Vector2.ZERO), 0.7, 1e-5, "đường mòn")
	var items := PropsLayout.build(flow.field, flow.state.machines)
	var pine: Dictionary = items.filter(func(item: Dictionary) -> bool: return item.kind == &"pine_a")[0]
	t.near(flow.rules.cost_at(pine.at, Vector2.ZERO), 2.0, 1e-5, "rừng")


func test_stops_before_machines_and_the_edge(t: Checks) -> void:
	var made := _flat([Vector2(276, 60)])
	made[0].move(made[1], Vector2.RIGHT, 100.0, 25.0)
	t.near(made[1].xz.x, 266.0, 0.26, "cách máy khác 10 m")
	made = _flat()
	made[1].move_to(Vector2(15, 60))
	made[0].move(made[1], Vector2.LEFT, 100.0, 25.0)
	t.near(made[1].xz.x, 6.0, 0.26, "cách mép 6 m")


func test_never_onto_steep_ground(t: Checks) -> void:
	var made := _flat()
	var field: TerrainField = made[2]
	for i in field.heights.size():
		field.heights[i] = maxf(0.0, (i % TerrainField.SIZE_X) - 266.0) * tan(deg_to_rad(20.0))
	made[0].move(made[1], Vector2.RIGHT, 100.0, 25.0)
	t.ok(made[1].xz.x > 260.0 and made[1].xz.x < 268.0, "dừng ở chân dốc: %.1f" % made[1].xz.x)
	t.ok(rad_to_deg(atan(made[1].ground_gradient().length())) <= 12.01, "chưa quá 12 độ")


## Đất dưới chân đã dốc hơn mức cho phép thì vẫn thoát được về chỗ thoải hơn.
func test_can_leave_a_steep_spot(t: Checks) -> void:
	var made := _flat()
	var field: TerrainField = made[2]
	for i in field.heights.size():
		field.heights[i] = maxf(0.0, (i % TerrainField.SIZE_X) - 254.0) * tan(deg_to_rad(12.6))
	made[1].move_to(Vector2(258, 60))
	t.ok(rad_to_deg(atan(made[1].ground_gradient().length())) > 12.0, "đang đứng chỗ quá dốc")
	made[0].move(made[1], Vector2.LEFT, 10.0, 25.0)
	t.near(made[1].xz.x, 248.0, 0.3, "ra được chỗ phẳng")


func test_village_and_castle_block(t: Checks) -> void:
	var flow := _flow()
	var machine := flow.machine(MachineState.Side.BLUE, 2)
	t.ok(not flow.rules.can_stand(machine, BattleMap.CASTLE), "trong thành")
	t.ok(not flow.rules.can_stand(machine, BattleMap.CASTLE + Vector2(14, 0)), "sát tường thành")
	for item in VillageLayout.build(flow.field):
		if item.kind in VillageLayout.HOUSES:
			t.ok(not flow.rules.can_stand(machine, item.at), "trong nhà %s" % item.kind)


func test_every_machine_can_leave_its_start(t: Checks) -> void:
	var flow := _flow()
	for machine in flow.state.machines:
		var start := machine.xz
		var free := 0
		for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			free += int(flow.rules.move(machine, way, 5.0, 25.0).x > 4.9)
			machine.move_to(start)
		# Đỉnh đồi hẹp: phía địch là sườn dốc, nhưng hai bên và phía sau phải thoáng để còn né.
		t.ok(free >= 3, "%s đi được 5 m về %d phía" % [machine.label(), free])


## Đi thì mất phần chêm cũ, máy nghiêng theo đất chỗ mới.
func test_moving_drops_the_shim(t: Checks) -> void:
	var made := _flat()
	for i in made[2].heights.size():
		made[2].heights[i] = 0.05 * (i % TerrainField.SIZE_X)
	t.ok(made[1].level() and made[1].is_balanced(), "đã kê")
	made[0].move(made[1], Vector2.LEFT, 2.0, 25.0)
	t.ok(made[1].shim == Vector2.ZERO and not made[1].is_balanced(), "đi rồi thì nghiêng theo đất")


func test_one_machine_each_turn(t: Checks) -> void:
	var flow := _flow()
	flow.select(flow.machine(MachineState.Side.BLUE, 2))
	t.near(flow.drive_left(), 25.0, 1e-4, "đầu lượt đủ quãng")
	_hold(flow, Vector2.RIGHT, 1.0)
	var second := flow.state.selected
	t.near(second.xz.x, 40.0 + c.drive_speed, 0.05, "đi theo tốc độ kéo")
	t.ok(flow.can_act(), "đi rồi vẫn bắn được")
	flow.select(flow.machine(MachineState.Side.BLUE, 5))
	t.ok(not flow.drive(Vector2.RIGHT, STEP) and flow.drive_left() == 0.0, "máy thứ hai không đi được")
	flow.select(second)
	_hold(flow, Vector2.RIGHT, 30.0)
	t.near(flow.drive_left(), 0.0, 1e-3, "hết quãng")
	var stopped := second.xz
	flow.fire()
	flow.drive(Vector2.LEFT, STEP)
	t.ok(second.xz == stopped, "bắn rồi thì thôi đi")
	while not flow.at_rest(): flow.director.skip()
	flow.advance(MatchFlow.TURN_GUARD_SECONDS)
	flow.end_turn(); flow.advance(1.0); flow.end_turn()
	t.ok(flow.state.side == MachineState.Side.BLUE and is_equal_approx(flow.drive_left(), 25.0), "lượt sau có lại đủ quãng")


func test_hurt_machine_crawls(t: Checks) -> void:
	var flow := _flow()
	var machine := flow.machine(MachineState.Side.BLUE, 2)
	flow.select(machine)
	machine.health = 39.0
	t.near(flow.drive_left(), 10.0, 1e-4, "gãy bánh")
	machine.health = 40.0
	t.near(flow.drive_left(), 25.0, 1e-4, "còn lành")


## Đi rồi thì F5 phải hỏi lại; chưa bắn thì lượt không tự chuyển.
func test_driving_counts_as_play_but_not_as_the_action(t: Checks) -> void:
	var flow := _flow()
	flow.select(flow.machine(MachineState.Side.BLUE, 2))
	_hold(flow, Vector2.RIGHT, 0.5)
	t.ok(not flow.ask_restart(), "F5 hỏi lại")
	_hold(flow, Vector2.ZERO, 8.0)
	t.ok(flow.state.side == MachineState.Side.BLUE, "chưa bắn thì còn lượt")


func test_reach_matches_driving(t: Checks) -> void:
	var made := _flat()
	var cells: Dictionary[Vector2i, float] = made[0].reach(made[1], 25.0)
	var far := 0.0
	for cell in cells:
		far = maxf(far, (Vector2(cell) * DriveRules.CELL).distance_to(made[1].xz))
	t.ok(far > 22.0 and far < 27.0, "vòng tới được: %.1f m" % far)
