extends RefCounted
## Đối thủ máy: đánh đúng luật, căn lại khi mục tiêu dời chỗ, mức khó khác nhau rõ rệt.

const BLUE := MachineState.Side.BLUE
const RED := MachineState.Side.RED
const EASY := Opponent.Level.EASY
const MEDIUM := Opponent.Level.MEDIUM
const HARD := Opponent.Level.HARD
const FRAME := 1.0 / 60.0

var c := Tuning.new()


func _flow(seed_value := 5) -> MatchFlow:
	var flow := MatchFlow.new(c)
	flow.computer = [true, true]
	flow.start(seed_value)
	return flow


## Đánh trọn trận giữa hai mức. Trả {"flow", "turns"}.
func _play(seed_value: int, blue: Opponent.Level, red: Opponent.Level) -> Dictionary:
	var flow := _flow(seed_value)
	var players: Array[Opponent] = [Opponent.new(flow, BLUE, blue, seed_value, c), Opponent.new(flow, RED, red, seed_value, c)]
	var turns := 0
	while flow.state.outcome() == MatchState.Outcome.PLAYING and turns < 41:
		players[flow.state.side].play_turn()
		while not flow.at_rest(): flow.skip()
		flow.advance(MatchFlow.TURN_GUARD_SECONDS)
		flow.end_turn()
		turns += 1
	return {"flow": flow, "turns": turns}


func test_match_ends(t: Checks) -> void:
	var played := _play(3, MEDIUM, MEDIUM)
	t.ok(played.flow.state.outcome() != MatchState.Outcome.PLAYING and played.turns <= 40, "xong sau %d lượt" % played.turns)


func test_same_seed_same_match(t: Checks) -> void:
	var a := _play(8, MEDIUM, HARD)
	var b := _play(8, MEDIUM, HARD)
	var health := func(played: Dictionary) -> Array:
		return played.flow.state.machines.map(func(machine: MachineState) -> Array: return [machine.xz, machine.health])
	t.ok(a.turns == b.turns and health.call(a) == health.call(b), "%d và %d lượt" % [a.turns, b.turns])


## Mỗi lượt kéo đúng một máy trong quãng cho phép và không máy nào đứng ở chỗ cấm.
func test_hauls_by_the_rules(t: Checks) -> void:
	var flow := _flow()
	var player := Opponent.new(flow, BLUE, MEDIUM, 5, c)
	var siege := flow.machine(BLUE, 2)
	var start := siege.xz
	for turn in 5:
		var before := flow.state.machines.map(func(machine: MachineState) -> Vector2: return machine.xz)
		player.play_turn()
		var moved := 0
		for i in 10:
			var machine := flow.state.machines[i]
			var went: float = before[i].distance_to(machine.xz)
			moved += 1 if went > 0.01 else 0
			t.ok(went <= c.drive_metres / c.drive_trail + 0.1, "%s đi %.1f m" % [machine.label(), went])
			t.ok(went < 0.01 or flow.rules.can_stand(machine, machine.xz), "%s đứng được" % machine.label())
		t.ok(moved <= 1, "kéo %d máy" % moved)
		while not flow.at_rest(): flow.skip()
		for i in 2:
			flow.advance(MatchFlow.TURN_GUARD_SECONDS)
			flow.end_turn()
	t.ok(siege.xz.x > start.x + 90.0, "pháo công thành tiến lên: %s → %s" % [start, siege.xz])


func test_aim_starts_over_when_the_target_moves(t: Checks) -> void:
	var flow := _flow()
	var player := Opponent.new(flow, BLUE, MEDIUM, 5, c)
	var shooter := flow.machine(BLUE, 1)
	var target := flow.machine(RED, 1)
	player._memory[target] = {"error": 4.0, "at": target.xz, "from": shooter.xz, "shooter": shooter}
	t.ok(player._next_error(target, shooter) < 4.0, "đứng yên thì càng bắn càng sát")
	var still := player._expected_error(target, shooter)
	target.move_to(target.xz + Vector2(0, 6))
	t.ok(player._expected_error(target, shooter) > still + 1.0, "dời một chút thì kém sát đi")
	target.move_to(target.xz + Vector2(0, 60))
	t.ok(player._next_error(target, shooter) >= 9.0, "dời xa thì căn lại từ đầu")


## Lúc chơi: từ đầu lượt tới lúc bắn không quá 6 giây, và máy được kéo, xoay từ từ.
func test_turn_is_quick_and_visible(t: Checks) -> void:
	var flow := _flow()
	var player := Opponent.new(flow, BLUE, MEDIUM, 5, c)
	for turn in 3:
		var seconds := 0.0
		var hauled := 0
		var biggest := 0.0
		while player.busy() and seconds < 10.0:
			var yaw: float = flow.state.selected.aim.yaw
			var selected := flow.state.selected
			player.advance(FRAME)
			hauled += 1 if player.hauling() != null else 0
			if flow.state.selected == selected:
				biggest = maxf(biggest, absf(selected.aim.yaw - yaw))
			seconds += FRAME
		t.ok(seconds <= 6.0, "lượt %d: bắn sau %.1f giây" % [turn, seconds])
		t.ok(hauled > 20, "thấy máy được kéo trong %d khung" % hauled)
		t.ok(biggest < 6.0, "mỗi khung xoay tối đa %.1f độ" % biggest)
		while not flow.at_rest(): flow.skip()
		for i in 2:
			flow.advance(MatchFlow.TURN_GUARD_SECONDS)
			flow.end_turn()


func test_it_reacts_to_a_good_shot(t: Checks) -> void:
	var saved := 0
	for seed_value in 8:
		var flow := _flow(seed_value + 1)
		flow.state.wind.current = Vector3.ZERO
		var _red := Opponent.new(flow, RED, HARD, seed_value, c)
		var target := flow.machine(RED, 1 + seed_value % 5)
		MatchPlayer.new(flow, seed_value)._aim(flow.state.selected, target.xz, Shell.Kind.STONE_100)
		flow.fire()
		while not flow.at_rest(): flow.skip()
		saved += 1 if target.standing else 0
	t.ok(saved >= 3, "mức Khó thoát %d/8" % saved)


func test_hard_beats_easy(t: Checks) -> void:
	var wins := 0
	for seed_value in 3:
		wins += 1 if _play(20 + seed_value, HARD, EASY).flow.state.outcome() == MatchState.Outcome.BLUE_WINS else 0
	t.ok(wins >= 2, "Khó thắng %d/3" % wins)


func _run(main: Node, seconds: float) -> void:
	for i in ceili(seconds / FRAME): main._process(FRAME)


## Trong game: Đỏ tự chơi lượt của mình, người chơi không điều khiển được máy của nó.
func test_red_plays_itself(t: Checks) -> void:
	var main := await GameDriver.open(false, true)
	GameDriver.end_turn(main)
	var state: MatchState = main.flow.state
	t.ok(state.side == RED and main._hud._message.text.contains("Đối thủ ĐỎ"), main._hud._message.text)
	t.ok(main._hud._fire.disabled and main._hud._end_turn.disabled, "nút của người chơi khóa lại")
	t.ok(main._hud._drive.text == "Lượt của đối thủ", main._hud._drive.text)
	var aim := Vector3(state.selected.aim.power, state.selected.aim.elevation, state.selected.aim.yaw)
	var picked := state.selected
	for key: Key in [KEY_SPACE, KEY_ENTER, KEY_E, KEY_W, KEY_X, KEY_K, KEY_TAB, KEY_4, KEY_UP]:
		GameDriver.press(main, key)
	t.ok(state.side == RED and main.flow.can_act() and state.selected == picked and state.driven == null, "phím không ăn")
	t.ok(aim == Vector3(picked.aim.power, picked.aim.elevation, picked.aim.yaw), "không chỉnh ngắm hộ được")
	main._held_keys.clear()
	var hauled := false
	for i in 480:
		main._process(FRAME)
		hauled = hauled or main._hauling
		if not main.flow.can_act(): break
	t.ok(not main.flow.can_act() and hauled, "Đỏ kéo máy rồi bắn trong 8 giây")
	_run(main, 25.0)
	t.ok(state.side == BLUE and state.round_number == 2, "rồi tự trả lượt: %s, vòng %d" % [state.side, state.round_number])
	t.ok(not main._hud._fire.disabled, "người chơi bắn được")
	main.free()


func test_players_and_level_keys(t: Checks) -> void:
	var main := await GameDriver.open(false, true)
	GameDriver.press(main, KEY_F4)
	t.ok(main._opponent.level == HARD and main._hud._hint.text.contains("Khó"), main._hud._hint.text)
	GameDriver.press(main, KEY_F4)
	t.ok(main._opponent.level == EASY, "vòng lại Dễ")
	GameDriver.press(main, KEY_F2)
	t.ok(main._opponent == null and not main.flow.computer[RED] and main._hud._hint.text.contains("Hai người"), "chưa chơi thì đổi ngay")
	GameDriver.no_reactions(main.flow)
	GameDriver.shoot(main)
	var state: MatchState = main.flow.state
	GameDriver.press(main, KEY_F2)
	t.ok(main.flow.state == state and main._opponent == null, "giữa trận thì hỏi lại")
	GameDriver.press(main, KEY_F2)
	t.ok(main.flow.state != state and main._opponent != null and main._opponent.level == EASY, "bấm lần nữa thì chơi lại với máy")
	main.free()


## Đá 200 thì mức Khó căng màn chắn; đá 100 lúc thành còn khỏe thì để dành.
func test_it_saves_screens_for_heavy_stones(t: Checks) -> void:
	for shell: Shell.Kind in [Shell.Kind.STONE_200, Shell.Kind.STONE_100]:
		var used := 0
		for seed_value in 6:
			var flow := _flow(seed_value + 1)
			flow.state.wind.current = Vector3.ZERO
			var _red := Opponent.new(flow, RED, HARD, seed_value, c)
			var castle := flow.state.castle_of(RED)
			flow.select(flow.machine(BLUE, 2))
			flow.state.selected.move_to(Vector2(190, 160))
			MatchPlayer.new(flow, seed_value)._aim(flow.state.selected, castle.xz, shell)
			flow.fire()
			while not flow.at_rest(): flow.skip()
			used += c.castle_screens - castle.screens_left
		t.ok(used >= 4 if shell == Shell.Kind.STONE_200 else used == 0, "đạn %d: dùng %d tấm trong 6 phát" % [shell, used])
