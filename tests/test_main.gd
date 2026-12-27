extends RefCounted
## Bấm phím thật vào cảnh chính: lượt, chọn máy, đạn, kê lại, thắng thua, chơi lại.

const AIMING := ShotDirector.Phase.AIMING
const LANDED := ShotDirector.Phase.LANDED
const BLUE := MachineState.Side.BLUE
const RED := MachineState.Side.RED
const BLUE_TURN := "Lượt XANH: chọn máy, chọn đạn, căn rồi bắn"
const RED_TURN := "Lượt ĐỎ: chọn máy, chọn đạn, căn rồi bắn"
const END_HINT := "Sắp chuyển lượt, bấm Enter để sang ngay"
const ASK_AGAIN := "Bấm F5 lần nữa để chơi lại từ đầu"


func _text(main: Node) -> String:
	return main._hud._message.text


func test_match_opens(t: Checks) -> void:
	var main := await GameDriver.open()
	var state: MatchState = main.flow.state
	t.ok(state.machines.size() == 10 and main._board._views.size() == 10, "mười máy")
	t.ok(state.side == BLUE and state.selected.label() == "Xanh 1", "Xanh đi trước với máy 1")
	t.ok(_text(main) == BLUE_TURN, _text(main))
	t.ok(not main._hud._fire.disabled and not main._hud._restart.visible, "bắn được ngay")
	main.free()


func test_fire_and_report(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.director.phase == ShotDirector.Phase.RELEASING and main.flow.state.acted, "Space bắn, hết việc trong lượt")
	t.ok(_text(main) == "", "đang bay thì ẩn")
	GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.director.phase == ShotDirector.Phase.SETTLING and _text(main) == "", "đất còn trượt thì chưa báo")
	GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.director.phase == LANDED, "xem nhanh")
	var wanted: String = main.flow.director.last_report.text() + ". " + END_HINT
	t.ok(_text(main) == wanted, _text(main))
	main.flow.advance(2.1)
	main._process(0.0)
	t.ok(main.flow.director.phase == AIMING and _text(main) == wanted, "câu báo còn tới hết lượt")
	main.free()


func test_aim_keys(t: Checks) -> void:
	var main := await GameDriver.open()
	var aim: AimState = main.flow.state.selected.aim
	for key: Key in [KEY_W, KEY_D, KEY_E]:
		GameDriver.press(main, key)
	t.near(aim.elevation, 45.5, 1e-5, "W")
	t.near(aim.yaw, 0.5, 1e-5, "D lệch phải")
	t.near(aim.power, 0.51, 1e-5, "E")
	for key: Key in [KEY_S, KEY_A, KEY_Q, KEY_A]:
		GameDriver.press(main, key, true)
	t.near(aim.elevation, 45.0, 1e-5, "giữ S")
	t.near(aim.yaw, -0.5, 1e-5, "giữ A lệch trái")
	t.near(aim.power, 0.5, 1e-5, "giữ Q")
	t.ok(main._hud._yaw_label.text == "0,5° trái", main._hud._yaw_label.text)
	main.free()


## Đạn đang bay hoặc đất đang sụt thì mọi phím trừ Space đều vô hiệu, kể cả Enter.
func test_locked_until_the_ground_rests(t: Checks) -> void:
	var main := await GameDriver.open()
	var shooter: MachineState = main.flow.state.selected
	GameDriver.press(main, KEY_SPACE)
	for phase in [ShotDirector.Phase.RELEASING, ShotDirector.Phase.FLYING, ShotDirector.Phase.SETTLING]:
		if phase == ShotDirector.Phase.FLYING:
			main.flow.advance(ShotDirector.RELEASE_TIME)
		elif phase == ShotDirector.Phase.SETTLING:
			GameDriver.press(main, KEY_SPACE)
		t.ok(main.flow.director.phase == phase, "tới pha %d" % phase)
		var tilt := shooter.shim
		for key: Key in [KEY_W, KEY_X, KEY_R, KEY_K, KEY_2, KEY_TAB, KEY_ENTER, KEY_KP_ENTER]:
			GameDriver.press(main, key)
		t.ok(main.flow.state.side == BLUE and main.flow.state.selected == shooter, "pha %d: không đổi lượt, không đổi máy" % phase)
		t.ok(shooter.aim.elevation == 45.0 and shooter.aim.shell == Shell.Kind.STONE_100 and shooter.shim == tilt, "pha %d: khóa ngắm" % phase)
		t.ok(main._hud._end_turn.disabled, "pha %d: khóa nút kết thúc lượt" % phase)
	GameDriver.press(main, KEY_SPACE)
	GameDriver.end_turn(main)
	t.ok(main.flow.state.side == RED and main.flow.director.phase == AIMING, "đất yên thì Enter sang lượt ngay")
	main.free()


func test_held_keys_do_not_repeat_actions(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.press(main, KEY_SPACE, true)
	GameDriver.press(main, KEY_ENTER, true)
	t.ok(main.flow.director.phase == AIMING and main.flow.state.side == BLUE, "giữ phím không tự bắn, không tự hết lượt")
	main.free()


func test_one_shot_per_turn(t: Checks) -> void:
	var main := await GameDriver.open()
	var shooter: MachineState = main.flow.state.selected
	GameDriver.shoot(main)
	for i in 3: GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.director.phase == AIMING and shooter.shots == 1, "Space không bắn phát thứ hai")
	t.ok(main._hud._fire.disabled and main._hud._fire.text == "BẮN", "khóa nút bắn")
	t.ok(not main._hud._end_turn.disabled and main._hud._end_turn.theme_type_variation == &"Highlight", "nút kết thúc lượt nổi bật")
	for key: Key in [KEY_W, KEY_X, KEY_2, KEY_TAB, KEY_K]:
		GameDriver.press(main, key)
	t.ok(main.flow.state.selected == shooter and shooter.aim.elevation == 45.0 and shooter.aim.shell == Shell.Kind.STONE_100, "không ngắm, không đổi máy")
	t.ok(END_HINT in _text(main), "từ chối lặng lẽ, câu báo còn nguyên")
	t.ok(main._board._preview._dots.multimesh.instance_count == 0, "không còn vệt ngắm")
	GameDriver.end_turn(main)
	t.ok(main.flow.state.side == RED and _text(main) == RED_TURN, _text(main))
	t.ok(not main._hud._fire.disabled and main._hud._end_turn.theme_type_variation == &"", "lượt mới bắn được")
	GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.state.selected.shots == 1 and main.flow.state.selected.side == RED, "Đỏ bắn")
	main.free()


## Đất yên 4 giây thì tự sang phe kia; lúc đạn bay và đất trượt chưa tính giờ.
func test_turn_passes_by_itself_after_a_shot(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.shoot(main)
	for i in 39: main._process(0.1)
	t.ok(main.flow.state.side == BLUE and END_HINT in _text(main), "chưa đủ 4 giây: " + _text(main))
	for i in 2: main._process(0.1)
	t.ok(main.flow.state.side == RED and _text(main) == RED_TURN, "đủ 4 giây: " + _text(main))
	t.ok(main.flow.can_act() and not main._hud._fire.disabled, "Đỏ bắn được ngay")
	GameDriver.press(main, KEY_ENTER)
	main._process(1.3)
	GameDriver.press(main, KEY_ENTER)
	t.ok(main.flow.state.side == RED, "Enter bấm trễ không làm mất lượt Đỏ")
	for i in 200: main._process(0.1)
	t.ok(main.flow.state.side == RED, "chưa bắn thì không bị giục")
	GameDriver.press(main, KEY_SPACE)
	var waited := 0.0
	while not main.flow.at_rest() and waited < 80.0:
		main._process(0.1)
		waited += 0.1
	t.ok(waited > 4.0 and main.flow.state.side == RED, "đợi phát bắn xong hẳn, %.1f giây" % waited)
	for i in 41: main._process(0.1)
	t.ok(main.flow.state.side == BLUE and main.flow.state.round_number == 2, "tự về Xanh, vòng 2")
	main.free()


func test_turn_passes_by_itself_after_levelling(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.shoot(main)
	for i in 2: GameDriver.end_turn(main)
	GameDriver.press(main, KEY_K)
	t.ok(main.flow.state.acted and END_HINT in _text(main), _text(main))
	for i in 39: main._process(0.1)
	t.ok(main.flow.state.side == BLUE, "chưa đủ 4 giây")
	for i in 2: main._process(0.1)
	t.ok(main.flow.state.side == RED, "kê xong cũng tự chuyển")
	main.free()


## Đang hỏi F5 thì dừng đếm, kẻo câu hỏi biến mất giữa chừng; chơi lại thì bỏ giờ cũ.
func test_restart_question_holds_the_turn(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.shoot(main)
	for i in 35: main._process(0.1)
	GameDriver.press(main, KEY_F5)
	for i in 20: main._process(0.1)
	t.ok(main.flow.state.side == BLUE and _text(main) == ASK_AGAIN, _text(main))
	GameDriver.press(main, KEY_F5)
	for i in 100: main._process(0.1)
	t.ok(main.flow.state.side == BLUE and main.flow.can_act(), "trận mới không tự chuyển")
	main.free()


func test_turn_may_end_without_acting(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.end_turn(main)
	t.ok(main.flow.state.side == RED and main._hud._round.text == "Vòng 1/20", main._hud._round.text)
	GameDriver.press(main, KEY_KP_ENTER)
	t.ok(main.flow.state.side == BLUE and main._hud._round.text == "Vòng 2/20", main._hud._round.text)
	t.ok(_text(main) == BLUE_TURN, _text(main))
	main.free()


func test_wind_follows_the_round(t: Checks) -> void:
	var main := await GameDriver.open()
	for i in 2: GameDriver.end_turn(main)
	var wind: Vector3 = main.flow.state.wind.current
	t.ok(wind != Vector3.ZERO and main._board._wind == wind, "cờ theo gió mới")
	main._process(0.0)
	t.ok(main._hud._wind_label.text == Hud.wind_text(wind), "ô gió theo gió mới")
	main.free()


func test_restore_key(t: Checks) -> void:
	var main := await GameDriver.open()
	var aim: AimState = main.flow.state.selected.aim
	GameDriver.press(main, KEY_R)
	t.ok(aim.elevation == 45.0 and _text(main) == "Chưa có phát nào để lấy lại", _text(main))
	GameDriver.shoot(main)
	for i in 2: GameDriver.end_turn(main)
	GameDriver.press(main, KEY_W)
	GameDriver.press(main, KEY_X)
	GameDriver.press(main, KEY_R)
	t.ok(aim.elevation == 45.0 and aim.shell == Shell.Kind.STONE_100, "về phát trước của chính máy đó")
	main.free()


func test_levelling_uses_the_turn(t: Checks) -> void:
	var main := await GameDriver.open()
	var shooter: MachineState = main.flow.state.selected
	GameDriver.shoot(main)
	for i in 2: GameDriver.end_turn(main)
	t.ok(shooter.tilt_forward_deg() > 0.5, "bắn xong thì ngửa")
	GameDriver.press(main, KEY_K)
	t.near(shooter.tilt_forward_deg(), 0.0, 0.05, "K kê lại")
	t.ok(main.flow.state.acted and main._hud._fire.disabled and _text(main).ends_with(END_HINT), "hết việc trong lượt")
	t.ok(main._board.machine_view(shooter).basis.is_equal_approx(shooter.basis()), "hình cũng đứng thẳng")
	t.ok(main._hud._tilt.text == "Máy cân bằng", main._hud._tilt.text)
	GameDriver.press(main, KEY_SPACE)
	t.ok(shooter.shots == 1, "kê rồi thì không bắn nữa")
	main.free()


func test_levelling_refused(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.press(main, KEY_K)
	t.ok(_text(main) == "Máy đang cân bằng" and not main.flow.state.acted, _text(main))
	main._hud._process(3.1)
	t.ok(_text(main) == BLUE_TURN, "lời từ chối tự hết: " + _text(main))
	GameDriver.tilt_ground(main, main.flow.state.selected, 16.0)
	GameDriver.press(main, KEY_K)
	t.ok(_text(main) == "Đất quá dốc, không kê được" and not main.flow.state.acted, _text(main))
	GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.state.selected.shots == 1, "vẫn còn lượt để bắn")
	main.free()


func test_number_keys_and_tab(t: Checks) -> void:
	var main := await GameDriver.open()
	var state: MatchState = main.flow.state
	GameDriver.press(main, KEY_4)
	t.ok(state.selected.label() == "Xanh 4", state.selected.label())
	GameDriver.press(main, KEY_TAB)
	t.ok(state.selected.label() == "Xanh 5", state.selected.label())
	GameDriver.press(main, KEY_TAB)
	t.ok(state.selected.label() == "Xanh 1", "Tab vòng lại: " + state.selected.label())
	GameDriver.knock_out([GameDriver.machine(main, BLUE, 2)])
	GameDriver.press(main, KEY_2)
	t.ok(state.selected.label() == "Xanh 1", "không chọn được máy đã đổ")
	GameDriver.press(main, KEY_TAB)
	t.ok(state.selected.label() == "Xanh 3", "Tab bỏ qua máy đã đổ")
	GameDriver.end_turn(main)
	GameDriver.press(main, KEY_3)
	t.ok(state.selected.label() == "Đỏ 3", "phím số theo phe đang đi")
	main.free()


func test_shell_cards_follow_the_machine(t: Checks) -> void:
	var main := await GameDriver.open()
	var state: MatchState = main.flow.state
	var cards: ShellCards = main._hud._cards
	t.ok(cards.labels() == ["Đá 100", "Đá 40", "Nhẹ", "Đá 200"] and cards.chosen() == "Đá 100", "bốn thẻ trebuchet")
	var dots: MultiMesh = main._board._preview._dots.multimesh
	var before: PackedVector3Array = main.flow.director.preview(state.selected)
	dots.instance_count = 0
	GameDriver.press(main, KEY_X)
	t.ok(state.selected.aim.shell == Shell.Kind.STONE_40 and cards.chosen() == "Đá 40", "X sang loại sau")
	t.ok(main.flow.director.preview(state.selected) != before, "đường ngắm khác")
	# Trình vẽ giả không giữ vị trí chấm, nên so số chấm.
	t.ok(main._board._preview._dots.multimesh.instance_count == main.flow.director.preview(state.selected).size() / TrailView.POINTS_PER_DOT - 1, "vệt ngắm vẽ lại")
	GameDriver.press(main, KEY_Z)
	GameDriver.press(main, KEY_Z)
	t.ok(cards.chosen() == "Đá 200", "Z về loại trước, vòng lại")
	GameDriver.press(main, KEY_E)
	GameDriver.press(main, KEY_4)
	t.ok(cards.labels() == ["Mũi tên"] and cards.chosen() == "Mũi tên", "ballista chỉ có mũi tên")
	GameDriver.press(main, KEY_X)
	t.ok(state.selected.aim.shell == Shell.Kind.BOLT, "không đổi được")
	t.ok(main._hud._elevation_label.text == "20,0°", main._hud._elevation_label.text)
	GameDriver.press(main, KEY_1)
	t.ok(cards.labels().size() == 4 and cards.chosen() == "Đá 200", "quay lại thì thẻ cũ còn nguyên")
	t.ok(main._hud._power_label.text == "51%" and main._hud._elevation_label.text == "45,0°", "thông số cũ còn nguyên")
	main.free()


func test_camera_turns_to_red(t: Checks) -> void:
	var main := await GameDriver.open()
	var camera: Camera3D = main.get_viewport().get_camera_3d()
	t.ok(-camera.global_basis.z.x > 0.5, "Xanh nhìn về +x")
	GameDriver.end_turn(main)
	main._camera_rig._process(1.0)
	var red: MachineState = main.flow.state.selected
	t.ok(-camera.global_basis.z.x < -0.5 and camera.position.x > red.xz.x + 30.0, "Đỏ nhìn về -x, từ sau lưng máy")
	t.near(GameDriver.on_screen(main, red).x, 960.0, 40.0, "máy ở giữa màn hình")
	main.free()


func test_selected_falls_in_enemy_turn(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.press(main, KEY_4)
	GameDriver.end_turn(main)
	GameDriver.knock_out([GameDriver.machine(main, BLUE, 4)])
	GameDriver.end_turn(main)
	t.ok(main.flow.state.selected.label() == "Xanh 1", main.flow.state.selected.label())
	t.ok(main._hud._cards.labels().size() == 4, "thẻ theo máy mới")
	GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.state.selected.shots == 1, "bắn được")
	main.free()


## Thắng, thua, hòa sau một phát bắn thật: kèm câu báo, khóa mọi nút trừ Chơi lại.
func test_end_of_match(t: Checks) -> void:
	for row: Array in [[[RED], "XANH THẮNG!"], [[BLUE], "ĐỎ THẮNG!"], [[BLUE, RED], "HÒA!"]]:
		var main := await GameDriver.open()
		GameDriver.press(main, KEY_SPACE)
		GameDriver.press(main, KEY_SPACE)
		for side: MachineState.Side in row[0]:
			GameDriver.knock_out(main.flow.state.machines.filter(func(m: MachineState) -> bool: return m.side == side))
		t.ok(not main._hud._title.visible, "đất chưa yên thì chưa báo")
		GameDriver.press(main, KEY_SPACE)
		var hud: Hud = main._hud
		t.ok(hud._title.visible and hud._title.text == row[1], hud._title.text)
		t.ok(_text(main) == main.flow.director.last_report.text(), "kèm câu báo, không mời kết thúc lượt: " + _text(main))
		t.ok(hud._restart.visible and not hud._restart.disabled, "còn nút chơi lại")
		for button: Button in hud.find_children("*", "Button", true, false):
			# Cài đặt, bảng phím và chơi lại thì lúc nào cũng dùng được.
			if button in [hud._restart, hud._gear, hud._help, hud._again] or hud._settings.is_ancestor_of(button) or hud._keys.is_ancestor_of(button):
				continue
			t.ok(button.disabled, "khóa nút " + button.text)
		main.flow.advance(5.0)
		main._process(0.0)
		for key: Key in [KEY_SPACE, KEY_W, KEY_K, KEY_2, KEY_ENTER]:
			GameDriver.press(main, key)
		t.ok(main.flow.state.side == BLUE and main.flow.state.machines[0].shots == 1 and hud._title.text == row[1], "hết trận thì đứng yên")
		GameDriver.press(main, KEY_F5)
		t.ok(main.flow.state.standing_count(BLUE) == 5 and main.flow.state.standing_count(RED) == 5, "một lần F5 là đủ")
		t.ok(not hud._title.visible and not hud._fire.disabled and _text(main) == BLUE_TURN, "như đầu trận")
		main.free()


## Hết vòng cuối thì câu báo nói vì sao: hơn máy, hơn độ bền, hay ngang nhau.
func test_round_limit(t: Checks) -> void:
	for row: Array in [
		[-1, RED, "XANH THẮNG!", "Hết 20 vòng, Xanh còn nhiều độ bền máy hơn"],
		[-1, BLUE, "ĐỎ THẮNG!", "Hết 20 vòng, Đỏ còn nhiều độ bền máy hơn"],
		[RED, BLUE, "XANH THẮNG!", "Hết 20 vòng, Xanh còn nhiều máy hơn"],
		[BLUE, RED, "ĐỎ THẮNG!", "Hết 20 vòng, Đỏ còn nhiều máy hơn"],
		[-1, -1, "HÒA!", "Hết 20 vòng, hai phe ngang nhau"]]:
		var main := await GameDriver.open()
		if row[0] >= 0: GameDriver.knock_out([GameDriver.machine(main, row[0], 1)])
		if row[1] >= 0: GameDriver.machine(main, row[1], 2).health = 30.0 if row[0] >= 0 else 90.0
		for i in 39: GameDriver.end_turn(main)
		t.ok(main.flow.state.side == RED and main._hud._round.text == "Vòng 20/20", main._hud._round.text)
		t.ok(not main._hud._title.visible, "Đỏ còn lượt cuối")
		GameDriver.end_turn(main)
		t.ok(main._hud._title.visible and main._hud._title.text == row[2], main._hud._title.text)
		t.ok(main._hud._round.text == "Vòng 20/20" and _text(main) == row[3], _text(main))
		t.ok(main._hud._end_turn.disabled and main._hud._restart.visible, "hết trận")
		main.free()


## Số vòng trong câu báo lấy từ cấu hình.
func test_round_limit_text_uses_the_setting(t: Checks) -> void:
	var short := Tuning.new()
	short.round_limit = 7
	var flow := MatchFlow.new(short)
	flow.start(5)
	flow.state.round_number = 8
	t.ok(flow.limit_text() == "Hết 7 vòng, hai phe ngang nhau", flow.limit_text())


func test_restart_asks_during_a_match(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.press(main, KEY_W)
	var first: MatchState = main.flow.state
	GameDriver.press(main, KEY_F5)
	t.ok(main.flow.state != first, "chưa ai bắn thì chơi lại ngay")
	var second: MatchState = main.flow.state
	GameDriver.shoot(main)
	GameDriver.press(main, KEY_F5)
	t.ok(main.flow.state == second and _text(main) == ASK_AGAIN, _text(main))
	for i in 31: main._process(0.1)
	main._hud._process(3.1)
	t.ok(END_HINT in _text(main), "hết 3 giây thì câu báo hiện lại: " + _text(main))
	GameDriver.press(main, KEY_F5)
	t.ok(main.flow.state == second and _text(main) == ASK_AGAIN, "quá 3 giây thì hỏi lại")
	for i in 29: main._process(0.1)
	GameDriver.press(main, KEY_F5)
	t.ok(main.flow.state != second and _text(main) == BLUE_TURN, "lần hai trong 3 giây thì chơi lại")
	main.free()


## Vòng 1 mà Xanh đã bắn thì lượt Đỏ vẫn phải hỏi; qua vòng 2 thì luôn hỏi.
func test_restart_asks_after_any_action(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.shoot(main)
	GameDriver.end_turn(main)
	GameDriver.press(main, KEY_F5)
	t.ok(main.flow.state.side == RED and _text(main) == ASK_AGAIN, _text(main))
	GameDriver.press(main, KEY_F5)
	for i in 2: GameDriver.end_turn(main)
	GameDriver.press(main, KEY_F5)
	t.ok(main.flow.state.round_number == 2 and _text(main) == ASK_AGAIN, "vòng 2, chưa ai bắn")
	main.free()


func test_restart_works_in_every_phase(t: Checks) -> void:
	var main := await GameDriver.open()
	for phase: ShotDirector.Phase in ShotDirector.Phase.values():
		if phase != AIMING:
			GameDriver.press(main, KEY_SPACE)
		if phase >= ShotDirector.Phase.FLYING:
			main.flow.advance(ShotDirector.RELEASE_TIME)
		for i in phase - ShotDirector.Phase.FLYING:
			GameDriver.press(main, KEY_SPACE)
		t.ok(main.flow.director.phase == phase, "tới pha %d, đang ở %d" % [phase, main.flow.director.phase])
		main._process(0.0)
		var old: MatchState = main.flow.state
		for i in 2: GameDriver.press(main, KEY_F5)
		if phase == AIMING:
			t.ok(main.flow.state != old, "chơi lại lúc ngắm")
			continue
		_check_fresh(t, main, "pha %d" % phase)
		t.ok(main.flow.state != old, "trận mới")
	GameDriver.shoot(main)
	t.ok(main.flow.state.selected.shots == 1 and END_HINT in _text(main), "trận mới bắn bình thường")
	main.free()


func _check_fresh(t: Checks, main: Node, label: String) -> void:
	var fresh: TerrainField = main.flow._fresh
	t.ok(main.flow.field.heights == fresh.heights and main.flow.field.bedrock == fresh.bedrock, label + ": đất như mới")
	t.ok(main.flow.field.looseness == fresh.looseness and not main.flow.field.dirty.has_area(), label + ": hết đất tơi")
	t.ok(main.flow.state.machines.all(func(m: MachineState) -> bool: return m.shots == 0 and m.standing and m.aim.elevation == (45.0 if m.kind == MachineState.Kind.TREBUCHET else 20.0)), label + ": máy như mới")
	t.ok(main.flow.state.side == BLUE and main.flow.director.phase == AIMING, label + ": Xanh đi trước")
	t.ok(main._board._last_trail._dots.multimesh.instance_count == 0, label + ": hết vệt")
	t.ok(main._board._shells.values().all(func(s: Node3D) -> bool: return not s.visible), label + ": hết đạn")
	t.ok(_text(main) == BLUE_TURN and not main._hud._fire.disabled and main._hud._fire.text == "BẮN", label + ": nút như đầu trận")
	t.ok(not main._camera_rig._following, label + ": camera thôi bám đạn")
	var view: Machine = main._board.machine_view(main.flow.state.selected)
	t.near(view.position.y, main.flow.state.selected.ground_height(), 1e-3, label + ": máy đứng trên đất mới")


## Mỗi lần chơi lại là một số gốc mới; phát đầu lặng gió vẫn như nhau và tín hiệu không nối chồng.
func test_restarts_leave_nothing_behind(t: Checks) -> void:
	var main := await GameDriver.open()
	var ends: Array[Vector3] = []
	var winds: Array[Vector3] = []
	for game in 3:
		main.flow.state.wind.current = Vector3.ZERO
		GameDriver.shoot(main)
		ends.append(main.flow.director.last_flight.end_position)
		t.ok(main.flow.field.heights != main.flow._fresh.heights, "đất đã đổi")
		for i in 2: GameDriver.press(main, KEY_F5)
		_check_fresh(t, main, "ván %d" % game)
		winds.append(main.flow.state.wind.current)
	t.ok(ends[0] == ends[1] and ends[1] == ends[2], "phát đầu ván nào cũng như nhau")
	t.ok(winds[0] != winds[1] and winds[1] != winds[2], "gió mỗi ván một khác")
	t.ok(main._camera_rig._field == main.flow.field and main._board._terrain._field == main.flow.field, "cùng một mảnh đất")
	for s: Signal in [main.flow.director.fired, main.flow.director.landed, main.flow.director.ready_again,
			main.flow.state.selected.aim.changed, main._hud.restart_pressed, main._hud.end_turn_pressed]:
		t.ok(s.get_connections().size() == 1, "%s nối một lần" % s.get_name())
	main.free()


func test_seed_comes_from_one_place(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.press(main, KEY_F5)
	t.ok(main.flow.state.wind.current == WindSource.new(6, main.c).current, "đặt số gốc 5 thì trận kế là 6")
	main.next_seed = -1
	GameDriver.press(main, KEY_F5)
	t.ok(main.next_seed == -1 and main.flow.state.wind.current != WindSource.new(7, main.c).current, "không đặt thì theo đồng hồ")
	main.free()


## Chơi lại lúc máy đang ngã giữa chừng: máy mới đứng thẳng.
func test_restart_while_falling(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.shoot(main)
	var victim := GameDriver.machine(main, RED, 1)
	GameDriver.knock_out([victim])
	main._drop_fallen()
	var old: Machine = main._board.machine_view(victim)
	old._process(Machine.FALL_TIME * 0.5)
	t.ok(old._fallen and old.basis.y.y < 0.99 and old._fall_time < Machine.FALL_TIME, "đang ngã")
	for i in 2: GameDriver.press(main, KEY_F5)
	var view: Machine = main._board.machine_view(GameDriver.machine(main, RED, 1))
	view._process(1.0)
	t.ok(not is_instance_valid(old) and view.basis.y.y > 0.99 and not view._fallen, "máy mới đứng")
	main.free()


## Đạn ra ngoài bản đồ không phát tín hiệu chạm, máy bắn vẫn phải ngã khi đất dưới nó dốc.
func test_shooter_falls_after_a_shot_off_the_map(t: Checks) -> void:
	var main := await GameDriver.open()
	var shooter: MachineState = main.flow.state.selected
	shooter.aim.nudge(1, 25, -60)
	GameDriver.press(main, KEY_SPACE)
	GameDriver.tilt_ground(main, shooter, 25.0)
	GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.director.phase == LANDED and not shooter.standing, "máy bắn đổ")
	t.ok(_text(main) == "Đạn bay ra khỏi bản đồ. Đất sụt, Xanh 1 đổ! " + END_HINT, _text(main))
	var view: Machine = main._board.machine_view(shooter)
	view._process(Machine.FALL_TIME)
	t.ok(view.basis.y.y < 0.8, "hình cũng nằm")
	t.ok(main._hud._match.count_text(BLUE) == "XANH 4", main._hud._match.count_text(BLUE))
	for i in 2: GameDriver.end_turn(main)
	t.ok(main.flow.state.selected.label() == "Xanh 2", "lượt sau chọn máy khác")
	main.free()


## Đạn nhẹ thả khói: khói qua lượt địch, tan khi phe thả tới lượt.
func test_light_shell_makes_smoke(t: Checks) -> void:
	var main := await GameDriver.open()
	for i in 2: GameDriver.press(main, KEY_X)
	GameDriver.press(main, KEY_SPACE)
	GameDriver.press(main, KEY_SPACE)
	var end: Vector3 = main.flow.director.last_flight.end_position
	t.ok(main.flow.state.smokes.size() == 1 and main.flow.state.smokes[0].at == Vector2(end.x, end.z), "khói ở chỗ rơi")
	t.ok(main._board._smoke.get_child_count() == 1 and not main._board._dust._particles.emitting, "có khói, không bụi")
	t.ok(not main._board._shells[Shell.Kind.LIGHT].visible, "đạn vỡ rồi thì mất")
	GameDriver.press(main, KEY_SPACE)
	GameDriver.end_turn(main)
	t.ok(main._board._smoke.get_child_count() == 1, "Đỏ đi thì khói còn")
	GameDriver.end_turn(main)
	t.ok(main._board._smoke.get_child_count() == 0, "tới Xanh thì tan")
	main.free()


func test_light_shell_off_the_map_makes_no_smoke(t: Checks) -> void:
	var main := await GameDriver.open()
	main.flow.state.selected.aim.nudge(1, 0, -60)
	for i in 2: GameDriver.press(main, KEY_X)
	GameDriver.shoot(main)
	t.ok(main.flow.director.last_report.out_of_map and main.flow.state.smokes.is_empty(), "ra ngoài thì không có khói")
	main.free()


func test_key_panel(t: Checks) -> void:
	var main := await GameDriver.open()
	var keys: Control = main._hud._keys
	t.ok(not keys.visible, "ẩn lúc đầu")
	GameDriver.press(main, KEY_H)
	t.ok(keys.visible, "H bật")
	GameDriver.press(main, KEY_H)
	t.ok(not keys.visible, "H tắt")
	main.free()


## Đất dưới máy mình lún lúc đá còn bay: hình phải theo ngay.
func test_drawing_follows_ground(t: Checks) -> void:
	var main := await GameDriver.open()
	var shooter: MachineState = main.flow.state.selected
	var view: Machine = main._board.machine_view(shooter)
	shooter.aim.nudge(0, 0, 15)
	GameDriver.press(main, KEY_SPACE)
	main._process(0.05)
	t.near(view.position.y, shooter.ground_height(), 1e-3, "máy lún theo đất")
	t.ok(view.basis.is_equal_approx(shooter.basis()), "máy nghiêng theo đất")
	for i in 2: GameDriver.press(main, KEY_SPACE)
	t.near(view.position.y, shooter.ground_height(), 1e-3, "xem nhanh cũng đúng chỗ")
	main.free()


## Khoảng hở (dương) hoặc chìm (âm) lớn nhất của bốn chân máy đang vẽ so với đất.
func _worst_foot(machine: Machine, field: TerrainField) -> float:
	var worst := 0.0
	for along: float in [-MachineState.FOOT_ALONG, MachineState.FOOT_ALONG]:
		for across: float in [-MachineState.FOOT_ACROSS, MachineState.FOOT_ACROSS]:
			var p := machine.transform * Vector3(along, 0, across)
			var gap := p.y - field.height_at(p.x, p.z)
			if absf(gap) > absf(worst):
				worst = gap
	return worst


## Phần chêm đầu trận nhân tầm chân là khoảng hở có sẵn, thêm 0,1 m đất vặn.
func test_feet_stay_on_the_ground(t: Checks) -> void:
	var main := await GameDriver.open()
	var enemy := GameDriver.machine(main, RED, 1)
	var view: Machine = main._board.machine_view(enemy)
	var reach := Vector2(MachineState.FOOT_ALONG, MachineState.FOOT_ACROSS).length()
	t.near(_worst_foot(view, main.flow.field), 0.0, enemy.shim.length() * reach + 0.1, "chân chạm đất lúc đầu trận")
	main.flow.field.dig_crater(enemy.xz + Vector2(-9, 0), 120000.0, main.c)
	var settler := SoilSettler.new(main.flow.field, main.c)
	settler.begin()
	t.ok(settler.finish(5000.0) and not enemy.check_topple(), "đất yên, máy địch còn đứng")
	main._show_ground()
	t.ok(enemy.tilt().length() > 0.05, "máy địch nghiêng")
	t.near(_worst_foot(view, main.flow.field), 0.0, enemy.shim.length() * reach + 0.1, "chân chạm đất sau khi sườn trượt")
	main.free()


## Bấm đúp Enter không được làm mất lượt của đối phương.
func test_double_enter_ends_one_turn(t: Checks) -> void:
	var main := await GameDriver.open()
	for i in 2: GameDriver.press(main, KEY_ENTER)
	t.ok(main.flow.state.side == RED, "Enter lần hai bị bỏ qua")
	main._process(0.4)
	main._hud.end_turn_pressed.emit()
	t.ok(main.flow.state.side == RED, "0,4 giây: nút cũng bị bỏ qua")
	main._process(0.11)
	GameDriver.press(main, KEY_ENTER)
	t.ok(main.flow.state.side == BLUE, "quá 0,5 giây thì được")
	GameDriver.press(main, KEY_F5)
	GameDriver.press(main, KEY_F5)
	GameDriver.press(main, KEY_ENTER)
	t.ok(main.flow.state.round_number == 1 and main.flow.state.side == RED, "chơi lại thì hết chờ")
	main.free()


## Xanh đã nhường lượt là trận đã bắt đầu: F5 phải hỏi lại.
func test_restart_asks_once_blue_has_passed(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.end_turn(main)
	var before: MatchState = main.flow.state
	GameDriver.press(main, KEY_F5)
	t.ok(main.flow.state == before and _text(main) == ASK_AGAIN, _text(main))
	main.free()
