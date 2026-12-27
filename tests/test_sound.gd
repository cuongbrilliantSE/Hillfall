extends RefCounted
## Tiếng động: đủ file, không vỡ, nối liền; mỗi sự kiện phát đúng tiếng; tiếng lặp không kéo dài.

const BLUE := MachineState.Side.BLUE
const RED := MachineState.Side.RED
const FRAME := 1.0 / 60.0
const FOLDER := "res://assets/sounds/"

var c := Tuning.new()


func _samples(name: StringName) -> PackedFloat32Array:
	var bytes := FileAccess.get_file_as_bytes(FOLDER + name + ".wav")
	var result := PackedFloat32Array()
	result.resize((bytes.size() - 44) / 2)
	for i in result.size():
		result[i] = bytes.decode_s16(44 + i * 2) / 32768.0
	return result


func test_files(t: Checks) -> void:
	var bytes := 0
	for name: StringName in SoundBoard.ONCE.keys() + SoundBoard.LOOPS.keys():
		var file := FileAccess.open(FOLDER + name + ".wav", FileAccess.READ)
		t.ok(file != null, "có file %s" % name)
		bytes += file.get_length()
		var samples := _samples(name)
		var peak := 0.0
		var step := 0.0
		for i in samples.size():
			peak = maxf(peak, absf(samples[i]))
			if i > 0: step = maxf(step, absf(samples[i] - samples[i - 1]))
		var db := linear_to_db(peak)
		t.ok(db > -12.0 and db < -1.0, "%s đỉnh %.1f dB" % [name, db])
		if name in SoundBoard.LOOPS:
			t.ok(absf(samples[0] - samples[-1]) <= step, "%s nối liền" % name)
	t.ok(bytes < 3000000, "tổng %d byte" % bytes)


func test_loops_fade_and_stop(t: Checks) -> void:
	var board := SoundBoard.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(board)
	board.set_loop(&"slide", 1.0)
	board._process(1.0)
	t.ok(board.looping(&"slide"), "đang lặp")
	board.set_loop(&"slide", 0.0)
	board._process(1.0)
	t.ok(not board.looping(&"slide"), "tắt")
	board.set_wind(12.0)
	board._process(3.0)
	var strong := board.loop_level(&"wind")
	board.set_wind(1.0)
	board._process(3.0)
	t.ok(strong > board.loop_level(&"wind") and board.looping(&"wind"), "gió to thì kêu to")
	board.stop_all()
	t.ok(not board.looping(&"wind") and board.last_played == &"", "im hẳn")
	board.free()


func _heard(main: Node) -> Array[StringName]:
	return main._sounds.history


func _run(main: Node, seconds: float) -> void:
	for i in ceili(seconds / FRAME):
		main._process(FRAME)
		main._sounds._process(FRAME)


func test_events_in_the_game(t: Checks) -> void:
	var main := await GameDriver.open()
	t.ok(main._sounds.looping(&"wind") or main.flow.state.wind.current.length() < 0.1, "có tiếng gió nền")
	GameDriver.aim_at(main, GameDriver.machine(main, RED, 1))
	GameDriver.press(main, KEY_SPACE)
	t.ok(_heard(main)[-1] == &"creak", str(_heard(main)))
	_run(main, 2.0)
	t.ok(main._sounds.looping(&"whoosh"), "đá bay vù vù")
	GameDriver.press(main, KEY_SPACE)
	main._process(FRAME)
	main._sounds._process(1.0)
	for name: StringName in [&"thud", &"crack", &"fall"]:
		t.ok(name in _heard(main), "%s: %s" % [name, _heard(main)])
	t.ok(not main._sounds.looping(&"whoosh"), "chạm rồi thì hết vù")
	GameDriver.press(main, KEY_SPACE)
	main._process(FRAME)
	main._sounds._process(1.0)
	t.ok(not main._sounds.looping(&"slide"), "xem nhanh thì hết tiếng đất sụt")
	GameDriver.end_turn(main)
	t.ok(_heard(main)[-1] == &"turn", "đổi lượt")
	GameDriver.click(main, main._hud._restore)
	t.ok(_heard(main)[-1] == &"click", "bấm nút")
	GameDriver.press(main, KEY_4)
	GameDriver.press(main, KEY_SPACE)
	_run(main, 2.0)
	t.ok(&"twang" in _heard(main), "ballista bật dây")
	GameDriver.press(main, KEY_F5)
	GameDriver.press(main, KEY_F5)
	t.ok(not main._sounds.looping(&"whoosh") and not main._sounds.looping(&"slide"), "chơi lại thì tắt hết tiếng lặp")
	main.free()


func test_smoke_siege_and_showdown(t: Checks) -> void:
	var main := await GameDriver.open()
	main.flow.state.selected.aim.pick_shell(Shell.Kind.LIGHT)
	GameDriver.shoot(main)
	t.ok(&"puff" in _heard(main) and not &"thud" in _heard(main), str(_heard(main)))
	main.flow.state.round_number = c.showdown_round - 1
	GameDriver.end_turn(main)
	GameDriver.end_turn(main)
	t.ok(&"drums" in _heard(main), "vào quyết chiến thì nổi trống: %s" % str(_heard(main)))
	main._board.show_castles(main.flow.state.castles)
	main.flow.state.castle_of(RED).health = 0.0
	main._board.show_castles(main.flow.state.castles)
	t.ok(&"crumble" in _heard(main), "thành sụp")
	main._show_result("")
	t.ok(_heard(main)[-1] == &"win", str(_heard(main)))
	main.free()


func test_alarm_haul_and_shield(t: Checks) -> void:
	var main := await GameDriver.open(true)
	GameDriver.aim_at(main, GameDriver.machine(main, RED, 1))
	GameDriver.press(main, KEY_SPACE)
	_run(main, 1.6)
	t.ok(_heard(main).count(&"alarm") == 1, "chuông báo đúng một lần")
	main.free()
	main = await GameDriver.open()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_DOWN
	key.pressed = true
	main.get_viewport().push_input(key)
	_run(main, 0.5)
	t.ok(main._sounds.looping(&"haul"), "kéo máy thì bánh lăn")
	main._held_keys.clear()
	_run(main, 1.0)
	t.ok(not main._sounds.looping(&"haul"), "dừng thì im")
	main.free()


## Đấu với máy mà thua thì không thổi kèn mừng.
func test_losing_sounds_sad(t: Checks) -> void:
	var main := await GameDriver.open(false, true)
	main.flow.state.castle_of(BLUE).health = 0.0
	main._show_result("")
	t.ok(_heard(main)[-1] == &"lose", str(_heard(main)))
	main.free()


## Hòa thì không mừng cũng không buồn.
func test_draw_sounds_neutral(t: Checks) -> void:
	var main := await GameDriver.open(false, true)
	main.flow.state.round_number = c.round_limit + 1
	t.ok(main.flow.state.outcome() == MatchState.Outcome.DRAW, "hai bên ngang nhau thì hòa")
	main._show_result("")
	t.ok(_heard(main)[-1] == &"turn", str(_heard(main)))
	main.free()
