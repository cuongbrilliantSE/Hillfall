extends RefCounted
## Đánh trọn một trận bằng người chơi giả, từ một số gốc cố định.

const SEED := 13


func test_match_reaches_an_outcome(t: Checks) -> void:
	var flow := _start()
	var player := MatchPlayer.new(flow, SEED)
	var fallen: Dictionary[MachineState, int] = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var turns := 0
	while flow.state.outcome() == MatchState.Outcome.PLAYING and turns < 60:
		var name := "Lượt %d" % (turns + 1)
		var soil: Dictionary[MachineState, PackedFloat32Array] = {}
		for machine in flow.state.machines:
			soil[machine] = _soil_around(flow.field, machine)
		if player.act():
			# Người chơi có thể đã xoay máy nào đó rồi mới bắn bằng máy khác.
			for machine in flow.state.machines:
				if machine != flow.state.selected:
					machine.aim.nudge(0, 0, rng.randf_range(-60.0, 60.0) - machine.aim.yaw)
			player.skip_to_rest()
			for hit in flow.director.last_report.hits:
				t.ok(hit.cause != ShotReport.Cause.SLIDE or soil[hit.machine] != _soil_around(flow.field, hit.machine),
					"%s: báo đất sụt làm đổ %s mà đất quanh chân không đổi" % [name, hit.machine.label()])
		_check_ground(t, flow.field, name)
		for machine in flow.state.machines:
			t.ok(machine.health >= 0.0 and machine.health <= 100.0,
				"%s: %s có độ bền %f" % [name, machine.label(), machine.health])
			if fallen.has(machine):
				t.ok(not machine.standing and machine.shots == fallen[machine],
					"%s: %s đã đổ mà còn hành động" % [name, machine.label()])
			elif not machine.standing:
				fallen[machine] = machine.shots
		player.end_turn()
		turns += 1
		if not fallen.is_empty():
			var down: MachineState = fallen.keys()[0]
			t.ok(not flow.select(down) and not down.level() and not flow.director.fire(down, Vector3.ZERO),
				"%s: %s đã đổ mà vẫn được chọn, kê hoặc bắn" % [name, down.label()])
	t.ok(flow.state.outcome() != MatchState.Outcome.PLAYING, "Trận chưa kết thúc sau %d lượt" % turns)
	t.ok(flow.winner_text() != "", "Hết trận mà không báo kết quả")
	t.ok(not flow.fire() and not flow.end_turn(), "Hết trận mà vẫn bắn hoặc chuyển lượt được")


func test_same_seed_same_match(t: Checks) -> void:
	var first := _play()
	var second := _play()
	t.ok(first.turns == second.turns, "Số lượt: %d và %d" % [first.turns, second.turns])
	t.ok(first.outcome == second.outcome, "Kết quả khác nhau")
	t.ok(first.health == second.health, "Độ bền: %s và %s" % [first.health, second.health])
	t.ok(first.heights == second.heights, "Mặt đất cuối trận khác nhau")


func _start() -> MatchFlow:
	var flow := MatchFlow.new(Tuning.new())
	flow.start(SEED)
	return flow


func _play() -> Dictionary:
	var flow := _start()
	var player := MatchPlayer.new(flow, SEED)
	var turns := 0
	while flow.state.outcome() == MatchState.Outcome.PLAYING and turns < 60:
		player.act()
		player.skip_to_rest()
		player.end_turn()
		turns += 1
	var health := flow.state.machines.map(func(machine: MachineState) -> float: return machine.health)
	return {"turns": turns, "outcome": flow.state.outcome(), "health": health, "heights": flow.field.heights}


## Độ cao đất trong 4 m quanh máy, đủ trùm bốn chân dù máy quay hướng nào.
func _soil_around(field: TerrainField, machine: MachineState) -> PackedFloat32Array:
	var heights := PackedFloat32Array()
	for z in range(floori(machine.xz.y) - 4, floori(machine.xz.y) + 6):
		for x in range(floori(machine.xz.x) - 4, floori(machine.xz.x) + 6):
			heights.append(field.heights[z * TerrainField.SIZE_X + x])
	return heights


## Mọi độ cao phải hữu hạn và không dưới đá gốc.
func _check_ground(t: Checks, field: TerrainField, name: String) -> void:
	var bad := 0
	for i in field.heights.size():
		if not is_finite(field.heights[i]) or field.heights[i] < field.bedrock[i] - 0.001:
			bad += 1
	t.ok(bad == 0, "%s: %d điểm đất hỏng hoặc dưới đá gốc" % [name, bad])
