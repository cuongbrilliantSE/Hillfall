extends RefCounted
## Màn chắn che thành, và kíp vừa bắn trúng thành thì mệt nên dễ bị phản pháo.

const BLUE := MachineState.Side.BLUE
const RED := MachineState.Side.RED

var c := Tuning.new()


func _flow() -> MatchFlow:
	var flow := MatchFlow.new(c)
	flow.start(5)
	flow.state.wind.current = Vector3.ZERO
	return flow


## Máy đang chọn bắn trúng thành địch; đạn vừa rời máy. `react` được gọi ở mỗi bước bay.
func _siege(flow: MatchFlow, react: Callable, shell := Shell.Kind.STONE_100) -> void:
	var shooter := flow.state.selected
	var castle := flow.state.castle_of(flow.defender())
	shooter.aim.pick_shell(shell)
	shooter.aim.nudge(-1.0, 45.0 - shooter.aim.elevation, 0)
	shooter.aim.nudge(0, 0, wrapf(rad_to_deg((castle.xz - shooter.xz).angle()) - shooter.yaw, -180.0, 180.0))
	for i in 101:
		if flow.director.castle_hit_by(flow.director.predict(shooter, Vector3.ZERO)) == castle:
			break
		shooter.aim.nudge(0.01, 0, 0)
	flow.fire()
	flow.director.reaction.pilot = react
	while not flow.at_rest(): flow.director.skip()


func _raise(reaction: Reaction) -> void:
	reaction.raise_shield()


func _nothing(_reaction: Reaction) -> void:
	pass


func test_screen_halves_the_damage(t: Checks) -> void:
	var flow := _flow()
	var castle := flow.state.castle_of(RED)
	_siege(flow, _raise)
	t.near(castle.health, 295.0, 0.01, "đá 100 chỉ trừ 5")
	t.ok(castle.screens_left == c.castle_screens - 1, "mất một tấm")
	t.ok(flow.director.last_report.text().contains("Màn chắn đỡ cho thành Đỏ, trừ 5"), flow.director.last_report.text())


func test_screens_run_out(t: Checks) -> void:
	var flow := _flow()
	var castle := flow.state.castle_of(RED)
	castle.screens_left = 0
	_siege(flow, _raise)
	t.near(castle.health, 290.0, 0.01, "hết màn chắn thì chịu trọn")
	t.ok(castle.screens_left == 0 and not flow.director.reaction.pending(), "không đỡ được nữa")


func test_late_screen_does_not_help(t: Checks) -> void:
	var flow := _flow()
	var castle := flow.state.castle_of(RED)
	var ticks := [0]
	_siege(flow, func(reaction: Reaction) -> void:
		ticks[0] += 1
		if ticks[0] * c.time_step > flow.director.last_flight.time - 1.0:
			reaction.raise_shield())
	t.near(castle.health, 290.0, 0.01, "chưa căng xong")
	t.ok(castle.screens_left == c.castle_screens, "không đỡ phát nào thì tấm còn nguyên")


func test_only_stones_that_hurt_raise_the_alarm(t: Checks) -> void:
	var flow := _flow()
	flow.select(flow.machine(BLUE, 2))
	flow.state.selected.move_to(Vector2(190, 160))
	_siege(flow, _raise, Shell.Kind.STONE_40)
	t.ok(flow.director.reaction.castle == null, "đá 40 không hại được thành")


func test_the_castle_is_defended_by_a_human(t: Checks) -> void:
	var flow := _flow()
	var seen := [false, "", false]
	_siege(flow, func(reaction: Reaction) -> void:
		if not seen[0]:
			seen[0] = flow.defending() and flow.defender_may_react()
			seen[1] = flow.alarm_text()
		reaction.raise_shield()
		seen[2] = seen[2] or flow.alarm_text().contains("màn chắn đã căng"))
	t.ok(seen[0], "người chơi được phản ứng")
	t.ok(seen[1].contains("Thành Đỏ bị nhắm") and seen[1].contains("Đá 100") and seen[1].contains("còn 2"), seen[1])
	t.ok(seen[2], "báo đã căng xong")


## Một máy và thành cùng bị nhắm: Tab đổi qua lại, và chỉ che được một thứ.
func test_choose_between_machine_and_castle(t: Checks) -> void:
	var flow := _flow()
	var castle := flow.state.castle_of(RED)
	var machine := flow.machine(RED, 4)
	var reaction := Reaction.new(flow.rules, [machine] as Array[MachineState], 1, c, castle)
	t.ok(reaction.machine == machine and not reaction.guarding, "máy trước")
	t.ok(reaction.pick_next() and reaction.guarding and reaction.machine == null, "Tab sang thành")
	t.ok(not reaction.steer(Vector2.DOWN), "thành không né được")
	t.ok(reaction.pick_next() and reaction.machine == machine and not reaction.guarding, "Tab về máy")
	reaction.pick_castle()
	t.ok(reaction.raise_shield() and reaction.kind == Reaction.Kind.SCREEN and not reaction.pick(machine), "đã căng thì thôi đổi")
	for i in 260: reaction.tick(1.0 / 120.0)
	t.ok(reaction.screens(castle) and not reaction.shields(machine), "chỉ che thành")
	castle.screens_left = 0
	t.ok(not Reaction.new(flow.rules, [machine] as Array[MachineState], 1, c, castle).pick_next(), "hết màn chắn thì không chọn được thành")


## Mỗi phe mệt đúng một lượt đáp trả của địch, dù đi trước hay đi sau.
func test_a_siege_shot_tires_the_crew(t: Checks) -> void:
	var flow := _flow()
	for side: MachineState.Side in [BLUE, RED]:
		var shooter := flow.state.selected
		_siege(flow, _nothing)
		t.ok(flow.director.last_report.text().contains("Kíp %s mệt" % shooter.label()), flow.director.last_report.text())
		flow.end_turn()
		t.ok(not _may_dodge(flow, shooter), "%s không né được phát đáp trả" % shooter.label())
		flow.advance(1.0)
		flow.end_turn()
		flow.advance(1.0)
		t.ok(flow.state.side == side, "lại tới lượt mình")
		flow.end_turn()
		flow.advance(1.0)
		t.ok(_may_dodge(flow, shooter), "%s: tới lượt sau thì khỏe lại" % shooter.label())


func _may_dodge(flow: MatchFlow, machine: MachineState) -> bool:
	return Reaction.new(flow.rules, [machine] as Array[MachineState], flow.state.round_number, c).can_dodge(machine)


func test_other_shots_do_not_tire(t: Checks) -> void:
	var flow := _flow()
	flow.select(flow.machine(BLUE, 2))
	var shooter := flow.state.selected
	shooter.move_to(Vector2(190, 160))
	_siege(flow, _nothing, Shell.Kind.STONE_40)
	t.ok(shooter.tired_until == 0, "đá không hại được thành thì kíp không mệt")
