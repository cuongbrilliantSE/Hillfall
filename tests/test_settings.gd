extends RefCounted
## Cài đặt: lưu, nạp, file hỏng; bảng cài đặt; chữ nào cũng có trong phông; Esc và các nút góc phải.

const PATH := "user://test_settings.cfg"


func _write(text: String) -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_save_and_load(t: Checks) -> void:
	var settings := Settings.new()
	settings.volume = 0.35
	settings.high = false
	settings.fullscreen = true
	settings.save_to(PATH)
	var back := Settings.load_from(PATH)
	t.near(back.volume, 0.35, 1e-6, "âm lượng")
	t.ok(not back.high and back.fullscreen, "chất lượng, toàn màn hình")
	DirAccess.remove_absolute(PATH)
	back = Settings.load_from(PATH)
	t.ok(back.volume == 0.8 and back.high and not back.fullscreen, "chưa có file thì mặc định")


func test_bad_files(t: Checks) -> void:
	for text: String in ["", "{{{ hỏng", "[1, 2]", "null", "{\"volume\": 7, \"high\": \"có\"}", "{\"volume\": \"to\", \"high\": 3}", "{\"volume\": null}"]:
		_write(text)
		var settings := Settings.load_from(PATH)
		t.ok(settings.volume == 0.8 and settings.high and not settings.fullscreen, "%s → %s" % [text, settings.volume])
	_write("{\"volume\": -1, \"high\": false}")
	var part := Settings.load_from(PATH)
	t.ok(part.volume == 0.8 and not part.high, "chỉ mục hỏng về mặc định")
	DirAccess.remove_absolute(PATH)


func test_changes_are_told_once(t: Checks) -> void:
	var settings := Settings.new()
	var told := [0]
	settings.changed.connect(func() -> void: told[0] += 1)
	settings.volume = 0.5
	settings.volume = 0.5
	settings.high = false
	settings.volume = 3.0
	t.ok(told[0] == 3 and settings.volume == 1.0, "%d lần, %s" % [told[0], settings.volume])


## Mọi chữ hiện ra đều có trong phông, nếu không sẽ thành ô vuông.
func test_every_character_is_in_the_font(t: Checks) -> void:
	var main := await GameDriver.open()
	var text := ""
	for node: Node in main._hud.find_children("*", "", true, false):
		if node is Label or node is Button:
			text += node.text
	for file: String in ["hud", "key_panel", "settings_panel", "match_flow", "shot_report", "match_panel", "opponent", "main"]:
		var code := FileAccess.get_file_as_string("res://scripts/%s.gd" % file)
		for line in code.split("\n"):
			if not line.strip_edges().begins_with("#"):
				var quoted := line.split("\"")
				for i in range(1, quoted.size(), 2): text += quoted[i]
	for font: Font in [HudTheme.REGULAR, HudTheme.BOLD]:
		var missing := ""
		for letter in text:
			if letter.unicode_at(0) > 32 and not font.has_char(letter.unicode_at(0)) and letter not in missing: missing += letter
		t.ok(missing == "", "thiếu: " + missing)
	main.free()


func test_panel_blocks_the_game(t: Checks) -> void:
	var main := await GameDriver.open()
	var hud: Hud = main._hud
	GameDriver.click(main, hud._gear)
	t.ok(hud.settings_open(), "mở bằng nút")
	for key: Key in [KEY_SPACE, KEY_ENTER, KEY_E, KEY_5]: GameDriver.press(main, key)
	GameDriver.click_at(main, GameDriver.on_screen(main, GameDriver.machine(main, MachineState.Side.BLUE, 1)))
	t.ok(main.flow.can_act() and main.flow.state.side == MachineState.Side.BLUE and main.flow.state.selected.number == 1, "phím không lọt vào trận")
	t.near(main.flow.state.selected.aim.power, 0.5, 1e-6, "lực giữ nguyên")
	GameDriver.press(main, KEY_ESCAPE)
	t.ok(not hud.settings_open(), "Esc đóng")
	GameDriver.press(main, KEY_ESCAPE)
	t.ok(hud.settings_open(), "Esc lúc không có bảng nào thì mở cài đặt")
	GameDriver.press(main, KEY_ESCAPE)
	GameDriver.press(main, KEY_SPACE)
	t.ok(not main.flow.can_act(), "đóng rồi thì bắn được")
	main.flow.director.phase_progress()
	hud.toggle_settings()
	var before: Array = [main.flow.director.phase, main.flow.director.phase_progress()]
	for i in 30: main._process(0.05)
	t.ok(before == [main.flow.director.phase, main.flow.director.phase_progress()], "trận đứng yên lúc chỉnh cài đặt")
	main.free()


func test_panel_changes_settings(t: Checks) -> void:
	var main := await GameDriver.open()
	var panel: SettingsPanel = main._hud._settings
	GameDriver.click(main, main._hud._gear)
	await (Engine.get_main_loop() as SceneTree).process_frame
	var bar: Control = panel.volume_bar
	GameDriver.click_at(main, bar.get_global_rect().position + bar.size * Vector2(0.25, 0.5))
	t.near(main.settings.volume, 0.25, 0.011, "kéo âm lượng")
	GameDriver.click(main, panel.low_button)
	t.ok(not main.settings.high and not main._board._undergrowth.visible, "mức Thấp có tác dụng ngay")
	GameDriver.click(main, panel.high_button)
	t.ok(main.settings.high and main._board._undergrowth.visible, "về mức Cao")
	GameDriver.click(main, panel.close_button)
	t.ok(not main._hud.settings_open(), "nút đóng")
	main.free()


func test_corner_buttons(t: Checks) -> void:
	var main := await GameDriver.open()
	var hud: Hud = main._hud
	GameDriver.click(main, hud._help)
	t.ok(hud._keys.visible, "bảng phím")
	GameDriver.press(main, KEY_ESCAPE)
	t.ok(not hud._keys.visible and not hud.settings_open(), "Esc đóng bảng phím")
	GameDriver.shoot(main)
	var flow: MatchFlow = main.flow
	var state: MatchState = flow.state
	GameDriver.click(main, hud._again)
	t.ok(flow.state == state and hud._message.text == MatchFlow.RESTART_HINT, "hỏi lại như F5: " + hud._message.text)
	GameDriver.click(main, hud._again)
	t.ok(flow.state != state, "bấm lần hai thì chơi lại")
	main.free()


## Kéo thanh góc và thanh hướng.
func test_gauges(t: Checks) -> void:
	var main := await GameDriver.open()
	var aim: AimState = main.flow.state.selected.aim
	for bar: PowerBar in [main._hud._elevation_bar, main._hud._yaw_bar]:
		GameDriver.click_at(main, bar.get_global_rect().position + bar.size * Vector2(1.0, 0.5) - Vector2(1, 0))
	var c := Tuning.new()
	t.near(aim.elevation, c.elevation_max, 0.51, "góc tới mức cao nhất")
	t.near(aim.yaw, c.yaw_limit, 0.51, "hướng tới mức phải nhất")
	main.free()


## Kéo âm lượng không được dựng lại cỏ và ánh sáng ở từng nấc.
func test_volume_does_not_touch_graphics(t: Checks) -> void:
	var main := await GameDriver.open()
	main._board._undergrowth.visible = false
	main.settings.volume = 0.3
	t.ok(not main._board._undergrowth.visible, "đổi âm lượng mà vẽ lại đồ họa")
	main.free()
