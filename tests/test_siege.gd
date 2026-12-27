extends RefCounted
## Thành có độ bền, Đá 200 và quyết chiến.

const BLUE := MachineState.Side.BLUE
const RED := MachineState.Side.RED

var c := Tuning.new()


func _flow() -> MatchFlow:
	var flow := MatchFlow.new(c)
	flow.start(5)
	flow.state.wind.current = Vector3.ZERO
	GameDriver.no_reactions(flow)
	return flow


## Bắn trúng thành địch của máy đang chọn. Trả false nếu không với tới.
func _hit_castle(flow: MatchFlow, shell: Shell.Kind) -> bool:
	var shooter := flow.state.selected
	var castle := flow.state.castle_of((1 - shooter.side) as MachineState.Side)
	shooter.aim.pick_shell(shell)
	shooter.aim.nudge(-1.0, 45.0 - shooter.aim.elevation, 0)
	shooter.aim.nudge(0, 0, wrapf(rad_to_deg((castle.xz - shooter.xz).angle()) - shooter.yaw, -180.0, 180.0))
	for i in 101:
		if flow.director.castle_hit_by(flow.director.predict(shooter, Vector3.ZERO)) == castle:
			flow.fire()
			while not flow.at_rest(): flow.director.skip()
			flow.end_turn()
			return true
		shooter.aim.nudge(0.01, 0, 0)
	return false


func test_two_castles(t: Checks) -> void:
	var flow := _flow()
	t.ok(flow.state.castles.size() == 2 and flow.state.castle_of(RED).xz == BattleMap.mirror(BattleMap.CASTLE), "hai thành")
	t.ok(flow.state.castle_of(BLUE).health == 300.0 and flow.state.castle_of(BLUE).label() == "thành Xanh", "độ bền đầu trận")


func test_stone_100_reaches_the_castle_from_home(t: Checks) -> void:
	for number: int in [1, 2, 3]:
		var flow := _flow()
		flow.select(flow.machine(BLUE, number))
		t.ok(_hit_castle(flow, Shell.Kind.STONE_100), "Xanh %d với tới" % number)
		t.near(flow.state.castle_of(RED).health, 290.0, 0.01, "trừ 10")
		t.ok(flow.director.last_report.text().contains("Trúng thành Đỏ, trừ 10"), flow.director.last_report.text())
		var end := flow.director.last_flight.end_position
		t.ok(flow.field.looseness_at(end.x, end.z) == 0.0, "trúng tường thì không đào hố")


func test_heavy_stone(t: Checks) -> void:
	var shell := Shell.make(Shell.Kind.STONE_200, c)
	var speed := Ballistics.launch_speed(c.counterweight_max, shell.mass, c)
	var far := Ballistics.fly(Vector3(0, 0.001, 0), Ballistics.direction(45, 0) * speed, Vector3.ZERO, shell.drag_k,
		func(_x, _z): return 0.0, Rect2(-10, -500, 900, 1000), c).end_position.x
	t.ok(far > 290.0 and far < 350.0, "bay xa nhất %.0f m" % far)
	var flow := _flow()
	flow.select(flow.machine(BLUE, 2))
	t.ok(not _hit_castle(flow, Shell.Kind.STONE_200), "từ nhà thì không tới")
	flow.state.selected.move_to(Vector2(190, 160))
	t.ok(_hit_castle(flow, Shell.Kind.STONE_200), "tiến lên thì tới")
	t.near(flow.state.castle_of(RED).health, 200.0, 0.01, "trừ 100")


func test_other_shells_do_nothing(t: Checks) -> void:
	for shell: Shell.Kind in [Shell.Kind.STONE_40, Shell.Kind.LIGHT]:
		var flow := _flow()
		flow.select(flow.machine(BLUE, 2))
		flow.state.selected.move_to(Vector2(190, 160))
		t.ok(_hit_castle(flow, shell), "trúng")
		t.near(flow.state.castle_of(RED).health, 300.0, 0.0, "đạn %d không hại được thành" % shell)
		t.ok(flow.director.last_report.text().contains("Thành Đỏ không hề hấn"), flow.director.last_report.text())


func test_showdown_makes_stones_count_more(t: Checks) -> void:
	var flow := _flow()
	flow.state.round_number = c.showdown_round
	t.ok(flow.state.showdown() and flow.turn_text().begins_with("QUYẾT CHIẾN"), flow.turn_text())
	t.ok(_hit_castle(flow, Shell.Kind.STONE_100), "trúng")
	t.near(flow.state.castle_of(RED).health, 285.0, 0.01, "gấp rưỡi")
	flow.state.round_number = c.showdown_round - 1
	t.ok(not flow.state.showdown(), "vòng 11 thì chưa")


func test_losing_the_castle_loses_the_match(t: Checks) -> void:
	var flow := _flow()
	flow.state.castle_of(RED).health = 10.0
	t.ok(_hit_castle(flow, Shell.Kind.STONE_100), "trúng")
	t.ok(flow.is_over() and flow.state.outcome() == MatchState.Outcome.BLUE_WINS, "thắng ngay dù Đỏ còn đủ máy")
	t.ok(flow.director.last_report.text().contains("Thành Đỏ sụp đổ!"), flow.director.last_report.text())


## Hết vòng cuối: thành trước, rồi số máy, rồi tổng độ bền.
func test_last_round_compares_castles_first(t: Checks) -> void:
	var flow := _flow()
	flow.state.round_number = c.round_limit + 1
	t.ok(c.round_limit == 20 and flow.state.outcome() == MatchState.Outcome.DRAW, "ngang nhau")
	flow.machine(BLUE, 1).health = 50.0
	t.ok(flow.state.outcome() == MatchState.Outcome.RED_WINS and flow.limit_text().contains("độ bền máy hơn"), flow.limit_text())
	flow.machine(RED, 1).standing = false
	t.ok(flow.state.outcome() == MatchState.Outcome.BLUE_WINS and flow.limit_text().contains("nhiều máy hơn"), flow.limit_text())
	flow.state.castle_of(BLUE).health = 299.0
	t.ok(flow.state.outcome() == MatchState.Outcome.RED_WINS and flow.limit_text().contains("thành Đỏ vững hơn"), flow.limit_text())


## Bắn hụt mà gần thành hơn gần máy thì báo sai lệch so với thành.
func test_miss_text_names_the_castle(t: Checks) -> void:
	var flow := _flow()
	var shooter := flow.machine(BLUE, 2)
	flow.select(shooter)
	MatchPlayer.new(flow, 1)._aim(shooter, flow.state.castle_of(RED).xz + Vector2(-20, 0), Shell.Kind.STONE_100)
	flow.fire()
	while not flow.at_rest(): flow.director.skip()
	t.ok(flow.director.last_report.text().contains("Cách thành Đỏ"), flow.director.last_report.text())


## Khối thành sụp dần theo độ bền, hết độ bền thì không còn khối nào đứng.
func test_blocks_fall_with_health(t: Checks) -> void:
	var field := BattleMap.build(c)
	var view := CastleView.new()
	view.build(field)
	var before := 20
	for health: float in [280.0, 225.0, 150.0, 75.0, 5.0]:
		view.show_health(RED, health / 300.0)
		view._process(2.0)
		var now := view.standing_count()
		t.ok(now <= before and now > 10, "còn %.0f: %d khối đứng" % [health, now])
		before = now
	t.ok(before <= 14, "gần hết thì hỏng nặng: %d" % before)
	view.show_health(RED, 0.0)
	view._process(2.0)
	t.ok(view.standing_count() == 10, "thành Đỏ sụp hết, thành Xanh nguyên")
	for block in view.props:
		if block.state == PropsView.State.FALLEN:
			t.ok(block.pose.basis.y.normalized().y < 0.6, "%s nằm xuống: %.2f" % [block.kind, block.pose.basis.y.normalized().y])
	view.free()


## Bắn thành trong cảnh thật: thanh độ bền tụt, hết trận thì báo thắng.
func test_siege_on_screen(t: Checks) -> void:
	var main := await GameDriver.open()
	var castle: CastleState = main.flow.state.castle_of(RED)
	castle.health = 10.0
	main._hud.show_match(main.flow.state)
	t.near(main._hud._match.castle_part(RED), 10.0 / 300.0, 1e-4, "thanh thành")
	t.ok(main._hud._labels.items.any(func(item: Dictionary) -> bool: return item.name == "Thành"), "có nhãn trên thành")
	var shooter: MachineState = main.flow.state.selected
	shooter.aim.nudge(-1.0, 0, wrapf(rad_to_deg((castle.xz - shooter.xz).angle()) - shooter.yaw, -180.0, 180.0))
	for i in 101:
		if main.flow.director.castle_hit_by(main.flow.director.predict(shooter, Vector3.ZERO)) == castle:
			break
		shooter.aim.nudge(0.01, 0, 0)
	GameDriver.shoot(main)
	main._board._castles._process(2.0)
	t.ok(main._hud._title.text == "XANH THẮNG!", main._hud._title.text)
	t.ok(main._board._castles.standing_count() == 10, "thành Đỏ sụp")
	main.free()
