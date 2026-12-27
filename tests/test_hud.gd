extends RefCounted


func test_wind_text(t: Checks) -> void:
	t.ok(Hud.wind_text(Vector3(3, 0, 4)) == "Gió 5,0 m/s", Hud.wind_text(Vector3(3, 0, 4)))
	t.ok(Hud.wind_text(Vector3(3, 1.5, 4)) == "Gió 5,0 m/s, thổi lên 1,5", "gió lên")
	t.ok(Hud.wind_text(Vector3(3, -1.5, 4)) == "Gió 5,0 m/s, thổi xuống 1,5", "gió xuống")


func test_tilt_text(t: Checks) -> void:
	t.ok(Hud.tilt_text(0.04, -0.04) == "Máy cân bằng", "cân bằng")
	t.ok(Hud.tilt_text(1.3, 0.5) == "Ngửa 1,3°, nghiêng phải 0,5°", Hud.tilt_text(1.3, 0.5))
	t.ok(Hud.tilt_text(-1.0, -2.0) == "Chúi 1,0°, nghiêng trái 2,0°", Hud.tilt_text(-1.0, -2.0))


func test_tilt_text_one_way(t: Checks) -> void:
	t.ok(Hud.tilt_text(1.3, 0.0) == "Ngửa 1,3°", Hud.tilt_text(1.3, 0.0))
	t.ok(Hud.tilt_text(0.0, -0.5) == "Nghiêng trái 0,5°", Hud.tilt_text(0.0, -0.5))


func _hud() -> Hud:
	var hud := Hud.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	return hud


func _match() -> MatchState:
	var c := Tuning.new()
	return MatchState.new(BattleMap.machines(TerrainField.new(), c), 3, c)


func test_match_panel(t: Checks) -> void:
	var hud := _hud()
	var state := _match()
	hud.show_match(state)
	t.ok(hud._match.count_text(MachineState.Side.BLUE) == "XANH 5" and hud._match.count_text(MachineState.Side.RED) == "ĐỎ 5", "đếm máy")
	t.ok(hud._match.marked_side() == MachineState.Side.BLUE and hud._round.text == "Vòng 1/20", hud._round.text)
	state.machines[7].take_damage(100.0)
	state.end_turn()
	hud.show_match(state)
	t.ok(hud._match.count_text(MachineState.Side.RED) == "ĐỎ 4" and hud._match.marked_side() == MachineState.Side.RED, "tới lượt Đỏ")
	state.round_number = 21
	hud.show_match(state)
	t.ok(hud._round.text == "Vòng 20/20" and hud._match.marked_side() == -1, "hết trận: " + hud._round.text)
	hud.free()


func test_modes_lock_buttons(t: Checks) -> void:
	var hud := _hud()
	# Chế độ → [bắn, kết thúc lượt, kê lại, chơi lại] dùng được.
	var wanted := {
		Hud.Mode.AIM: [true, true, true, false], Hud.Mode.WATCH: [true, false, false, false],
		Hud.Mode.DONE: [false, true, false, false], Hud.Mode.OVER: [false, false, false, true]}
	for mode: Hud.Mode in wanted:
		hud.set_mode(mode)
		var usable := [not hud._fire.disabled, not hud._end_turn.disabled, not hud._level.disabled, hud._restart.visible]
		t.ok(usable == wanted[mode], "chế độ %d: %s" % [mode, usable])
	hud.free()


## Thẻ đạn báo đúng loại; nút trên bảng phát đúng tín hiệu.
func test_signals(t: Checks) -> void:
	var hud := _hud()
	var seen := []
	hud.shell_picked.connect(func(kind: Shell.Kind) -> void: seen.append(kind))
	hud.end_turn_pressed.connect(func() -> void: seen.append("hết lượt"))
	hud.show_machine(_match().machines[0])
	(hud._cards.get_child(1) as Button).pressed.emit()
	hud._end_turn.pressed.emit()
	t.ok(seen == [Shell.Kind.STONE_40, "hết lượt"], str(seen))
	hud.free()


func test_notice_gives_way_to_the_message(t: Checks) -> void:
	var hud := _hud()
	hud.show_message("Câu chính")
	hud.show_notice("Nhắc")
	t.ok(hud._message.text == "Nhắc", "nhắc đè lên")
	hud._process(3.1)
	t.ok(hud._message.text == "Câu chính", "hết giờ thì câu chính trở lại")
	hud.show_notice("Nhắc")
	hud.show_message("Câu mới")
	hud._process(3.1)
	t.ok(hud._message.text == "Câu mới", "câu mới thay luôn lời nhắc")
	hud.free()


func test_key_panel_lists_every_key(t: Checks) -> void:
	var hud := _hud()
	var text := ""
	for label: Label in hud._keys.find_children("*", "Label", true, false):
		text += label.text + "\n"
	for key: String in ["Space", "Enter", "Tab", "1–5", "Z", "X", "Q", "E", "W", "S", "A", "D", "R", "K", "F2", "F4", "F5", "F3", "H", "Chuột phải", "Bánh xe"]:
		t.ok(key in text, "thiếu phím " + key)
	t.ok(hud._hint.text == "H: phím", hud._hint.text)
	hud.free()
