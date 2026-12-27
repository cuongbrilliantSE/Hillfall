extends RefCounted
## Bên bị bắn bấm phím thật lúc đạn đang bay.

const RED := MachineState.Side.RED
const FRAME := 1.0 / 60.0


## Xanh 1 bắn trúng Đỏ `number`, đạn vừa rời máy.
func _fired(number := 1) -> Node:
	var main := await GameDriver.open(true)
	GameDriver.aim_at(main, GameDriver.machine(main, RED, number))
	GameDriver.press(main, KEY_SPACE)
	return main


func _run(main: Node, seconds: float) -> void:
	for i in roundi(seconds / FRAME):
		main._process(FRAME)
		main._camera_rig._process(FRAME)
		main._board._shield._process(FRAME)


func test_alarm_shows_and_locks_skip(t: Checks) -> void:
	var main := await _fired()
	_run(main, 0.1)
	t.ok(main._hud._alarm_panel.visible and main._hud._alarm_text.text.contains("Đỏ 1 bị nhắm"), main._hud._alarm_text.text)
	t.ok(main._board._alarm.mesh.get_surface_count() > 0, "có vòng đỏ")
	t.ok(main._hud._fire.disabled, "nút xem nhanh bị khóa")
	GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.director.phase == ShotDirector.Phase.RELEASING, "Space chưa xem nhanh được")
	_run(main, 2.5)
	var target := GameDriver.machine(main, RED, 1)
	var camera: Camera3D = main.get_viewport().get_camera_3d()
	t.ok(camera.global_position.x > target.xz.x, "camera ở sau lưng máy bị nhắm")
	var on_screen := camera.unproject_position(main._board.machine_view(target).position)
	t.ok(not camera.is_position_behind(main._board.machine_view(target).position) and Rect2(0, 0, 1920, 1080).has_point(on_screen), "thấy máy: %s" % on_screen)
	main.free()


func test_arrow_dodges_and_the_picture_follows(t: Checks) -> void:
	var main := await _fired()
	var target := GameDriver.machine(main, RED, 1)
	var start := target.xz
	_run(main, 1.4)
	_hold(main, KEY_LEFT)
	_run(main, 1.0)
	t.ok(target.xz == start and main._hud._alarm_text.text.contains("vào vị trí"), main._hud._alarm_text.text)
	_run(main, 2.0)
	t.ok(target.xz.distance_to(start) > 0.8, "đã đi %.1f m" % target.xz.distance_to(start))
	var view: Machine = main._board.machine_view(target)
	t.ok(Vector2(view.position.x, view.position.z).distance_to(target.xz) < 0.02, "hình theo máy")
	_hold(main, KEY_LEFT, false)
	var stopped := target.xz
	_run(main, 0.3)
	t.ok(target.xz.distance_to(stopped) < 0.02, "thả phím thì dừng")
	t.ok(not main.flow.director.reaction.raise_shield(), "đang né thì không dựng khiên")
	_run(main, 12.0)
	t.ok(not main._hud._alarm_panel.visible and main._board._alarm.mesh.get_surface_count() == 0, "hết báo động")
	main.free()


func _hold(main: Node, key: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = down
	main.get_viewport().push_input(event)


func test_shield_key(t: Checks) -> void:
	var main := await _fired()
	var target := GameDriver.machine(main, RED, 1)
	_run(main, 1.4)
	GameDriver.press(main, KEY_C)
	_run(main, 2.2)
	t.ok(main._board._shield.visible and main._hud._alarm_text.text.contains("khiên đã dựng"), main._hud._alarm_text.text)
	t.ok(not main._hud._fire.disabled, "hết việc để làm thì xem nhanh được")
	GameDriver.press(main, KEY_SPACE)
	t.near(target.health, 50.0, 0.01, "đỡ một nửa")
	t.ok(main._board._shield._flying > 0.0, "khiên vỡ")
	_run(main, 2.0)
	t.ok(not main._board._shield.visible, "mảnh vỡ được dọn")
	main.free()


## Máy tính bị bắn thì người bắn xem như cũ: không báo động, camera theo đạn.
func test_no_alarm_for_a_computer(t: Checks) -> void:
	var main := await GameDriver.open(true)
	main.flow.computer[RED] = true
	GameDriver.aim_at(main, GameDriver.machine(main, RED, 1))
	GameDriver.press(main, KEY_SPACE)
	_run(main, 2.0)
	t.ok(not main._hud._alarm_panel.visible and main._behind_target == null, "không báo động")
	GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.director.phase == ShotDirector.Phase.SETTLING, "xem nhanh được")
	main.free()


func test_screen_key_covers_the_castle(t: Checks) -> void:
	var main := await GameDriver.open(true)
	var castle: CastleState = main.flow.state.castle_of(RED)
	var shooter: MachineState = main.flow.state.selected
	shooter.aim.nudge(-1.0, 45.0 - shooter.aim.elevation, 0)
	shooter.aim.nudge(0, 0, wrapf(rad_to_deg((castle.xz - shooter.xz).angle()) - shooter.yaw, -180.0, 180.0))
	for i in 101:
		if main.flow.director.castle_hit_by(main.flow.director.predict(shooter, Vector3.ZERO)) == castle:
			break
		shooter.aim.nudge(0.01, 0, 0)
	GameDriver.press(main, KEY_SPACE)
	_run(main, 1.4)
	t.ok(main._hud._alarm_text.text.contains("Thành Đỏ bị nhắm"), main._hud._alarm_text.text)
	t.ok(main._behind_target == castle and main._board._castle_alarm.mesh.get_surface_count() > 0, "camera và vòng đỏ ở thành")
	GameDriver.press(main, KEY_C)
	_run(main, 2.2)
	t.ok(main._board._screen.visible and not main._board._shield.visible, "màn chắn đã căng")
	GameDriver.press(main, KEY_SPACE)
	t.near(castle.health, 295.0, 0.01, "đỡ một nửa")
	t.ok(main._board._screen._flying > 0.0, "màn chắn vỡ")
	t.ok(main._board.labels(main.flow.state).any(func(item: Dictionary) -> bool: return item.get("screens", 0) == 1), "nhãn thành còn một tấm")
	main.free()
