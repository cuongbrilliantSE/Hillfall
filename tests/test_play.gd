extends RefCounted
## Đưa chuột thật qua cửa sổ, kiểm phần nối giữa giao diện, ngắm, gió và hình ảnh.

const BLUE := MachineState.Side.BLUE
const RED := MachineState.Side.RED
const MAP_POINT := GameDriver.MAP_POINT


func test_map_drag_over_power_bar(t: Checks) -> void:
	var main := await GameDriver.open()
	var aim: AimState = main.flow.state.selected.aim
	var bar: Control = main._hud._power_bar
	var over_bar: Vector2 = bar.global_position + bar.size * Vector2(0.9, 0.5)
	GameDriver.button(main, MAP_POINT, true)
	GameDriver.move(main, MAP_POINT, MAP_POINT + Vector2(20, 0))
	t.near(aim.yaw, 2.0, 1e-4, "kéo phải thì quay phải")
	GameDriver.move(main, over_bar - Vector2(10, 0), over_bar)
	t.near(aim.power, 0.5, 1e-5, "lực không đổi")
	t.near(aim.yaw, 3.0, 1e-4, "vẫn xoay hướng khi lướt qua giao diện")
	GameDriver.button(main, over_bar, false)
	GameDriver.move(main, over_bar, over_bar + Vector2(30, 0), 0)
	t.near(aim.yaw, 3.0, 1e-4, "thả chuột thì thôi xoay")
	main.free()


func test_power_bar_still_works(t: Checks) -> void:
	var main := await GameDriver.open()
	var aim: AimState = main.flow.state.selected.aim
	var bar: Control = main._hud._power_bar
	var start: Vector2 = bar.global_position + bar.size * Vector2(0.8, 0.5)
	GameDriver.button(main, start, true)
	t.near(aim.power, 0.8, 0.011, "bấm vào thanh lực")
	GameDriver.move(main, start, bar.global_position + bar.size * Vector2(0.3, 0.5))
	t.near(aim.power, 0.3, 0.011, "kéo thanh lực")
	t.near(aim.yaw, 0.0, 1e-5, "không xoay hướng")
	GameDriver.button(main, start, false)
	main.free()


## Bấm chọn máy phe mình; máy địch và chỗ trống thì không.
func test_click_selects_own_machine(t: Checks) -> void:
	var main := await GameDriver.open()
	var state: MatchState = main.flow.state
	var ally := GameDriver.on_screen(main, GameDriver.machine(main, BLUE, 4))
	GameDriver.click_at(main, GameDriver.on_screen(main, GameDriver.machine(main, RED, 3)))
	t.ok(state.selected.label() == "Xanh 1", "máy địch: " + state.selected.label())
	GameDriver.click_at(main, MAP_POINT + Vector2(500, 0))
	t.ok(state.selected.label() == "Xanh 1", "chỗ trống")
	GameDriver.button(main, ally, true, MOUSE_BUTTON_RIGHT)
	GameDriver.button(main, ally, false, MOUSE_BUTTON_RIGHT)
	t.ok(state.selected.label() == "Xanh 1", "chuột phải không chọn")
	GameDriver.click_at(main, ally + Vector2(20, 0))
	t.ok(state.selected.label() == "Xanh 4", "bấm lệch 20 điểm vẫn trúng: " + state.selected.label())
	GameDriver.rest_camera(main)
	t.near(GameDriver.on_screen(main, state.selected).x, 960.0, 40.0, "camera tới sau lưng máy mới")
	main.free()


## Tới 6 điểm ảnh là bấm, quá 6 là kéo; phần đã kéo trong 6 điểm đầu không bị mất.
func test_click_or_drag(t: Checks) -> void:
	var main := await GameDriver.open()
	var state: MatchState = main.flow.state
	var first := state.selected
	var ally := GameDriver.on_screen(main, GameDriver.machine(main, BLUE, 4))
	GameDriver.button(main, ally, true)
	GameDriver.move(main, ally, ally + Vector2(5, 0))
	GameDriver.move(main, ally + Vector2(5, 0), ally + Vector2(2, 0))
	GameDriver.button(main, ally + Vector2(2, 0), false)
	t.ok(state.selected == first, "đi 8 điểm rồi quay về vẫn là kéo")
	t.near(first.aim.yaw, 0.2, 1e-4, "hướng theo tay kéo")
	GameDriver.button(main, ally, true)
	GameDriver.move(main, ally, ally + Vector2(6, 0))
	t.near(first.aim.yaw, 0.2, 1e-4, "trong 6 điểm chưa xoay")
	GameDriver.button(main, ally + Vector2(6, 0), false)
	t.ok(state.selected.label() == "Xanh 4" and is_equal_approx(first.aim.yaw, 0.2), "trong 6 điểm là bấm")
	main.free()


func test_click_ignores_fallen_and_behind(t: Checks) -> void:
	var main := await GameDriver.open()
	var state: MatchState = main.flow.state
	var fallen := GameDriver.machine(main, BLUE, 4)
	var at := GameDriver.on_screen(main, fallen)
	GameDriver.knock_out([fallen])
	GameDriver.click_at(main, at)
	t.ok(state.selected.label() == "Xanh 1", "máy đã đổ thì không chọn được")
	# Quay camera ra sau: các máy phía sau vẫn có hình chiếu, lật ngược.
	main._camera_rig.yaw = 180.0
	main._camera_rig.pivot = Vector3(20, 60, 160)
	GameDriver.rest_camera(main)
	var camera: Camera3D = main.get_viewport().get_camera_3d()
	var behind := 0
	for state_of: MachineState in state.machines:
		var p := GameDriver.on_screen(main, state_of)
		if camera.is_position_behind(main._board.machine_view(state_of).position):
			behind += 1
			t.ok(main._board.machine_at(camera, p, BLUE) != state_of, "không chọn máy sau lưng")
	t.ok(behind > 3, "có máy sau lưng để thử: %d" % behind)
	main.free()


func test_fire_and_end_turn_buttons(t: Checks) -> void:
	var main := await GameDriver.open()
	var fire: Button = main._hud._fire
	var stone: Node3D = main._board._shells[Shell.Kind.STONE_100]
	GameDriver.click(main, fire)
	t.ok(main.flow.director.phase == ShotDirector.Phase.RELEASING, "nút bắn")
	t.ok(fire.text == "XEM NHANH", fire.text)
	GameDriver.click(main, fire)
	t.ok(main.flow.director.phase == ShotDirector.Phase.SETTLING, "tới lúc đá chạm đất")
	t.ok(fire.text == "XEM NHANH" and not fire.disabled, "còn xem nhanh tiếp được")
	GameDriver.click(main, main._hud._end_turn)
	t.ok(main.flow.state.side == BLUE, "đất chưa yên thì nút kết thúc lượt bị khóa")
	GameDriver.click(main, fire)
	t.ok(main.flow.director.phase == ShotDirector.Phase.LANDED, "xem nhanh bằng chuột")
	t.ok(main._board._last_trail._dots.multimesh.instance_count > 10, "có vệt phát trước")
	t.ok(stone.visible and fire.disabled, "thấy viên đá, hết phát để bắn")
	GameDriver.click(main, main._hud._end_turn)
	t.ok(main.flow.state.side == RED and main.flow.director.phase == ShotDirector.Phase.AIMING, "nút kết thúc lượt")
	t.ok(fire.text == "BẮN" and not fire.disabled and not stone.visible, "về trạng thái ngắm")
	t.ok(not main._camera_rig._following, "camera thôi bám đạn")
	t.ok(main._board._last_trail._dots.multimesh.instance_count == 0, "Đỏ 1 chưa bắn thì chưa có vệt")
	var stepper: Button = main._hud._lockable.filter(func(b: Button) -> bool: return b.text == "+")[1]
	GameDriver.click(main, stepper)
	t.near(main.flow.state.selected.aim.elevation, 45.5, 1e-5, "nút góc dùng lại được")
	main._process(0.6)
	GameDriver.end_turn(main)
	t.ok(main._board._last_trail._dots.multimesh.instance_count > 10, "Xanh 1 thấy lại vệt của mình")
	main.free()


func test_shell_cards_by_mouse(t: Checks) -> void:
	var main := await GameDriver.open()
	var cards: ShellCards = main._hud._cards
	GameDriver.click(main, cards.get_child(2))
	t.ok(main.flow.state.selected.aim.shell == Shell.Kind.LIGHT and cards.chosen() == "Nhẹ", "bấm thẻ đổi đạn")
	t.ok(cards.get_child(2).theme_type_variation == &"Chosen" and cards.get_child(0).theme_type_variation == &"", "thẻ đang chọn nổi bật")
	GameDriver.press(main, KEY_SPACE)
	GameDriver.click(main, cards.get_child(0))
	t.ok(main.flow.state.selected.aim.shell == Shell.Kind.LIGHT, "đang bay thì thẻ khóa")
	main.free()


func test_out_of_map_hides_stone(t: Checks) -> void:
	var main := await GameDriver.open()
	main.flow.state.selected.aim.nudge(1, 25, -60)
	for i in 2: GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.director.last_report.out_of_map, "ra ngoài bản đồ")
	t.ok(not main._board._shells[Shell.Kind.STONE_100].visible, "không treo đá giữa trời")
	t.ok(not main._camera_rig._following, "camera về chỗ cũ")
	main.free()


func test_wind_reaches_the_stone(t: Checks) -> void:
	var main := await GameDriver.open()
	GameDriver.shoot(main)
	var calm: Vector3 = main.flow.director.last_flight.end_position
	for i in 2: GameDriver.press(main, KEY_F5)
	main.flow.state.wind.current = Vector3(0, 0, 12)
	GameDriver.press(main, KEY_SPACE)
	t.ok(main.flow.director.last_flight.end_position.z > calm.z + 4.0, "gió ngang đẩy đá sang phải")
	main.free()


func test_directions_shown(t: Checks) -> void:
	var main := await GameDriver.open()
	main.flow.state.selected.aim.nudge(0, 0, 30)
	var facing: Vector3 = main._board.machine_view(main.flow.state.selected).global_basis.x
	t.ok(facing.distance_to(Ballistics.direction(0.0, 30.0)) < 0.02, "máy quay đúng hướng bắn")
	main.flow.state.wind.current = Vector3(0, 0, 8)
	main._board.show_wind(Vector3(0, 0, 8))
	t.ok(main._board.machine_view(GameDriver.machine(main, RED, 1)).flag.global_basis.x.is_equal_approx(Vector3(0, 0, 1)), "cờ bay theo gió")
	main._process(0.0)
	t.near(main._hud._wind_arrow.rotation, PI / 2, 1e-4, "gió sang phải Xanh, mũi tên chỉ phải")
	GameDriver.end_turn(main)
	GameDriver.rest_camera(main)
	main._process(0.0)
	t.near(cos(main._hud._wind_arrow.rotation + PI / 2), 1.0, 1e-4, "cùng gió đó, Đỏ thấy chỉ trái")
	main._hud.show_wind(Vector3(0, 0, 8), 90.0)
	t.near(main._hud._wind_arrow.rotation, 0.0, 1e-4, "quay camera theo gió, mũi tên chỉ lên")
	main.free()


## Kéo phải thì điểm rơi lệch sang phải trên màn hình, với cả hai phe.
func test_drag_right_goes_right_on_screen(t: Checks) -> void:
	var main := await GameDriver.open()
	for side: MachineState.Side in [BLUE, RED]:
		GameDriver.rest_camera(main)
		var shooter: MachineState = main.flow.state.selected
		t.ok(shooter.side == side, "đúng phe")
		var camera: Camera3D = main.get_viewport().get_camera_3d()
		var before := camera.unproject_position(main.flow.director.predict(shooter, Vector3.ZERO).end_position)
		GameDriver.button(main, MAP_POINT, true)
		GameDriver.move(main, MAP_POINT, MAP_POINT + Vector2(60, 0))
		GameDriver.button(main, MAP_POINT + Vector2(60, 0), false)
		var after := camera.unproject_position(main.flow.director.predict(shooter, Vector3.ZERO).end_position)
		t.ok(after.x > before.x + 30.0, "phe %d: từ %s sang %s" % [side, before, after])
		t.ok(main._hud._yaw_label.text == "6,0° phải", main._hud._yaw_label.text)
		GameDriver.end_turn(main)
	main.free()


## Đá trúng thẳng máy địch cuối cùng: máy ngã và mất độ bền ngay lúc chạm, thắng khi đất yên.
func test_direct_hit_wins(t: Checks) -> void:
	var main := await GameDriver.open()
	var target := GameDriver.machine(main, RED, 5)
	GameDriver.knock_out(main.flow.state.machines.filter(func(m: MachineState) -> bool: return m.side == RED and m != target))
	main._hud.show_match(main.flow.state)
	GameDriver.press(main, KEY_4)
	GameDriver.press(main, KEY_2)
	t.ok(GameDriver.aim_at(main, target), "tìm được đường bắn trúng")
	GameDriver.press(main, KEY_SPACE)
	main._process(0.0)
	t.ok(main._hud._match.count_text(RED) == "ĐỎ 1" and target.health == 100.0, "lúc bắn chưa đổi gì")
	GameDriver.press(main, KEY_SPACE)
	t.ok(main._board.machine_view(target)._fallen and main.flow.director.phase == ShotDirector.Phase.SETTLING, "ngã lúc chạm")
	t.ok(main._hud._match.count_text(RED) == "ĐỎ 0", "đếm lại ngay lúc chạm")
	t.ok(not main._hud._title.visible, "đất chưa yên thì chưa báo thắng")
	GameDriver.press(main, KEY_SPACE)
	t.ok(main._hud._title.text == "XANH THẮNG!" and "Trúng Đỏ 5, phá hủy!" in main._hud._message.text, main._hud._message.text)
	main.free()


## Mũi tên trúng máy: trừ 50, cắm đúng chỗ chạm và chỉ theo đường bay.
func test_bolt_hit(t: Checks) -> void:
	var main := await GameDriver.open()
	var target := GameDriver.machine(main, RED, 4)
	GameDriver.press(main, KEY_4)
	main.flow.state.selected.aim.nudge(0, -8, 0)
	# Đường bắn không qua đồi giữa bản đồ.
	target.xz = Vector2(230, 150)
	main._board.show_machines()
	t.ok(GameDriver.aim_at(main, target), "tìm được đường bắn trúng")
	GameDriver.press(main, KEY_SPACE)
	main.flow.advance(ShotDirector.RELEASE_TIME)
	main._process(0.3)
	var bolt: Node3D = main._board._shells[Shell.Kind.BOLT]
	var flight: FlightResult = main.flow.director.last_flight
	t.ok(bolt.visible and bolt.basis.x.y > 0.05 and bolt.basis.x.x > 0.8, "đang lên thì chúc lên: %s" % bolt.basis.x)
	GameDriver.press(main, KEY_SPACE)
	main._process(0.0)
	t.ok(target.health == 50.0 and not main._board._dust._particles.emitting, "trừ 50, không bụi")
	t.ok(main.flow.state.smokes.is_empty(), "không khói")
	t.ok(bolt.visible and bolt.position.is_equal_approx(flight.end_position), "không bị nâng khỏi chỗ chạm")
	t.ok(bolt.basis.x.is_equal_approx(flight.end_velocity.normalized()), "chỉ theo đường bay")
	GameDriver.press(main, KEY_SPACE)
	var label: Dictionary = main._hud._labels.find_item("Đỏ 4")
	t.near(label.health, 0.5, 1e-5, "thanh độ bền còn nửa")
	main.free()


func test_level_and_restart_buttons(t: Checks) -> void:
	var main := await GameDriver.open()
	t.ok(not main._hud._restart.visible, "đang chơi thì ẩn nút chơi lại")
	GameDriver.shoot(main)
	for i in 2: GameDriver.end_turn(main)
	var shooter: MachineState = main.flow.state.selected
	t.ok(shooter.tilt_forward_deg() > 0.5, "bắn xong thì ngửa")
	GameDriver.click(main, main._hud._level)
	t.near(shooter.tilt_forward_deg(), 0.0, 0.05, "nút kê lại")
	GameDriver.knock_out(main.flow.state.machines.filter(func(m: MachineState) -> bool: return m.side == RED))
	main._on_landed()
	await main.get_tree().process_frame
	GameDriver.click(main, main._hud._restart)
	t.ok(main.flow.state.standing_count(RED) == 5 and main.flow.state.machines[0].shots == 0, "nút chơi lại")
	main.free()


## Mọi ô nằm gọn trong màn hình và không đè nhau, kể cả câu báo dài và lúc hết trận.
func test_panels_fit_and_do_not_overlap(t: Checks) -> void:
	var main := await GameDriver.open()
	var hud: Hud = main._hud
	main.flow.state.selected.aim.nudge(1, 0, 60)
	hud._tilt.text = Hud.tilt_text(12.3, -12.3)
	main.flow.state.wind.current = Vector3(12, -2, 0)
	var long := "Đạn bay ra khỏi bản đồ. Đất sụt, Đỏ 1 đổ! Đất sụt, Đỏ 2 đổ! Đá văng trúng Đỏ 3, trừ 35. Đá văng trúng Đỏ 4, trừ 21. Bấm Enter để kết thúc lượt"
	for text: String in ["Lượt XANH: chọn máy, chọn đạn, căn rồi bắn", long]:
		hud.show_message(text)
		for mode: Hud.Mode in Hud.Mode.values():
			hud.set_mode(mode)
			hud.show_title("XANH THẮNG!" if mode == Hud.Mode.OVER else "")
			for i in 2: await main.get_tree().process_frame
			var boxes: Array[Rect2] = []
			for control: Control in [hud._match, hud._wind_panel, hud._tilt_panel, hud._message_panel, hud._cards, hud._level,
					hud._power_panel, hud._elevation_panel, hud._yaw_panel, hud._restore, hud._fire, hud._end_turn, hud._gear, hud._help, hud._again]:
				var r := control.get_global_rect()
				t.ok(Rect2(0, 0, 1920, 1080).encloses(r), "chế độ %d: %s ra ngoài màn hình" % [mode, r])
				for other in boxes:
					t.ok(not r.intersects(other), "chế độ %d: %s đè %s" % [mode, r, other])
				boxes.append(r)
	hud.set_mode(Hud.Mode.AIM)
	hud.show_title("")
	hud.show_message("Ngắn")
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	t.ok(hud._message_panel.size.x < 300.0 and hud._message_panel.size.y < 100.0, "câu ngắn thì ô co lại: %s" % hud._message_panel.size)
	main.free()


func test_labels_over_machines(t: Checks) -> void:
	var main := await GameDriver.open()
	main._process(0.0)
	main._hud._process(0.0)
	main._hud._labels._process(0.0)
	var labels: MachineLabels = main._hud._labels
	var camera: Camera3D = main.get_viewport().get_camera_3d()
	t.ok(labels.items.size() == 12, "đủ mười máy và hai thành: %d" % labels.items.size())
	for number in range(1, 6):
		var state := GameDriver.machine(main, RED, number)
		var box := labels.rect_of(state.label())
		var top := camera.unproject_position(main._board.machine_view(state).top())
		t.ok(box.size == MachineLabels.SIZE, "%s cỡ không đổi" % state.label())
		# Chạm ô gió thì nhãn nằm ngay dưới ô đó.
		var pushed: bool = is_equal_approx(box.position.y, main._hud._wind_panel.get_global_rect().end.y + MachineLabels.GAP)
		t.ok(absf(box.get_center().x - top.x) < 2.0 and (pushed or (box.end.y <= top.y + 1.0 and box.end.y > top.y - 20.0)), "%s ngay trên máy: %s, %s" % [state.label(), box, top])
	t.ok(labels.items.filter(func(item: Dictionary) -> bool: return item.selected).map(func(item: Dictionary) -> String: return item.name) == ["Xanh 1"], "một nhãn đang chọn")
	t.ok(labels.mouse_filter == Control.MOUSE_FILTER_IGNORE, "nhãn không chặn chuột")
	var on_label := labels.rect_of("Xanh 4").get_center()
	GameDriver.button(main, on_label, true)
	GameDriver.move(main, on_label, on_label + Vector2(20, 0))
	GameDriver.button(main, on_label + Vector2(20, 0), false)
	t.near(main.flow.state.selected.aim.yaw, 2.0, 1e-4, "kéo từ trên nhãn vẫn xoay được")
	var order := labels.drawn_names().filter(func(name: String) -> bool: return name != "Thành")
	var depths := order.map(func(name: String) -> float: return camera.global_position.distance_to(labels.find_item(name).at))
	for i in range(1, depths.size()):
		t.ok(depths[i] <= depths[i - 1], "máy gần vẽ sau, nằm trên")
	main.free()


## Đặt các nhãn cho sẵn, mỗi mục [máy, điểm giữa nhãn, khoảng cách tới camera], rồi xếp chỗ.
func _put_labels(main: Node, rows: Array) -> void:
	var camera: Camera3D = main.get_viewport().get_camera_3d()
	var tip := Vector2(0, MachineLabels.SIZE.y * 0.5 + MachineLabels.GAP)
	var items: Array[Dictionary] = []
	for row: Array in rows:
		items.append({"machine": row[0], "name": row[0].label(), "side": row[0].side, "health": 1.0, "selected": false,
			"at": camera.project_position(row[1] + tip, row[2])})
	main._hud.show_labels(items)
	main._hud._labels._process(0.0)


## Bấm vào nhãn như bấm vào máy: máy phe mình thì chọn, máy địch thì không.
func test_click_on_label_selects(t: Checks) -> void:
	var main := await GameDriver.open()
	var state: MatchState = main.flow.state
	var labels: MachineLabels = main._hud._labels
	main._process(0.0)
	labels._process(0.0)
	# Góc nhãn cách thân máy xa hơn tầm bấm vào máy.
	var corner := labels.rect_of("Xanh 4").position + Vector2(3, 3)
	t.ok(main._board.machine_at(main.get_viewport().get_camera_3d(), corner, BLUE) == null, "điểm thử nằm ngoài thân máy")
	GameDriver.click_at(main, corner)
	t.ok(state.selected.label() == "Xanh 4", "bấm nhãn: " + state.selected.label())
	_put_labels(main, [[GameDriver.machine(main, RED, 3), MAP_POINT, 50.0]])
	GameDriver.click_at(main, MAP_POINT)
	t.ok(state.selected.label() == "Xanh 4", "nhãn máy địch: " + state.selected.label())
	_put_labels(main, [[GameDriver.machine(main, BLUE, 2), MAP_POINT, 50.0]])
	GameDriver.knock_out([GameDriver.machine(main, BLUE, 2)])
	GameDriver.click_at(main, MAP_POINT)
	t.ok(state.selected.label() == "Xanh 4", "máy vừa đổ: " + state.selected.label())
	main.free()


## Nhãn đè lên thân máy khác thì nhãn thắng; hai nhãn đè nhau thì nhãn vẽ sau (gần hơn) thắng.
func test_label_on_top_wins(t: Checks) -> void:
	var main := await GameDriver.open()
	var state: MatchState = main.flow.state
	var body := GameDriver.on_screen(main, GameDriver.machine(main, BLUE, 4))
	t.ok(main._board.machine_at(main.get_viewport().get_camera_3d(), body, BLUE).label() == "Xanh 4", "chỗ thử là thân Xanh 4")
	_put_labels(main, [[GameDriver.machine(main, BLUE, 2), body, 40.0], [GameDriver.machine(main, BLUE, 5), body, 60.0]])
	GameDriver.click_at(main, body)
	t.ok(state.selected.label() == "Xanh 2", "được chọn: " + state.selected.label())
	main.free()


## Máy ngang tầm camera có hình chiếu xa vô cùng: không vẽ.
func test_labels_off_screen_are_skipped(t: Checks) -> void:
	var main := await GameDriver.open()
	var labels: MachineLabels = main._hud._labels
	var camera: Camera3D = main.get_viewport().get_camera_3d()
	var beside := camera.global_position + camera.global_basis.x * 50.0 - camera.global_basis.z * 0.6
	main._hud.show_labels([{"name": "Đỏ 9", "side": RED, "health": 1.0, "selected": true, "at": beside}] as Array[Dictionary])
	labels._process(0.0)
	t.ok(not camera.is_position_behind(beside) and labels.drawn_names().is_empty(), "không vẽ: %s" % labels.rect_of("Đỏ 9"))
	main.free()


## Nhãn né xuống dưới ô ở mép trên thay vì bị che.
func test_labels_avoid_top_panels(t: Checks) -> void:
	var main := await GameDriver.open()
	var labels: MachineLabels = main._hud._labels
	var camera: Camera3D = main.get_viewport().get_camera_3d()
	for panel: Control in [main._hud._wind_panel, main._hud._match, main._hud._tilt_panel]:
		var box: Rect2 = panel.get_global_rect()
		main._hud.show_labels([{"name": "Đỏ 9", "side": RED, "health": 1.0, "selected": false, "at": camera.project_position(box.get_center(), 50.0)}] as Array[Dictionary])
		labels._process(0.0)
		var label := labels.rect_of("Đỏ 9")
		t.ok(label.has_area() and not label.intersects(box) and label.position.y < box.end.y + 50.0, "né %s: %s" % [box, label])
	main.free()


## Máy đã đổ và máy trong khói không có nhãn, cả hai phe.
func test_labels_hidden_in_smoke_and_when_down(t: Checks) -> void:
	var main := await GameDriver.open()
	var labels: MachineLabels = main._hud._labels
	GameDriver.knock_out([GameDriver.machine(main, RED, 2)])
	for state: MachineState in [GameDriver.machine(main, BLUE, 5), GameDriver.machine(main, RED, 5)]:
		main.flow.state.add_smoke(state.xz + Vector2(14, 0))
	main._process(0.0)
	var names := labels.items.map(func(item: Dictionary) -> String: return item.name)
	t.ok(names == ["Xanh 1", "Xanh 2", "Xanh 3", "Xanh 4", "Đỏ 1", "Đỏ 3", "Đỏ 4", "Thành", "Thành"], str(names))
	main.free()


func test_labels_live_at_impact(t: Checks) -> void:
	var main := await GameDriver.open()
	var victim := GameDriver.machine(main, RED, 1)
	GameDriver.press(main, KEY_SPACE)
	main._process(0.0)
	t.ok(main._hud._labels.find_item("Đỏ 1").health == 1.0, "lúc bắn còn đầy")
	GameDriver.press(main, KEY_SPACE)
	victim.take_damage(30.0)
	main._process(0.0)
	t.near(main._hud._labels.find_item("Đỏ 1").health, 0.7, 1e-5, "đổi ngay khi chạm")
	main.free()


## Viên đá trong túi theo loại đạn đang chọn.
func test_sling_stone_follows_the_shell(t: Checks) -> void:
	var main := await GameDriver.open()
	var stone: MeshInstance3D = main._board.machine_view(main.flow.state.selected)._shape._stone
	var big := stone.scale.x
	GameDriver.press(main, KEY_X)
	t.ok(stone.scale.x < big * 0.8, "đá 40 nhỏ hơn")
	GameDriver.press(main, KEY_X)
	t.ok(((stone.mesh as SphereMesh).material as StandardMaterial3D).albedo_color == BoardView.CLOTH, "đạn nhẹ bọc vải")
	main.free()


func _hold_elevation(main: Node) -> void:
	var steppers: Array = main._hud._lockable.filter(func(b: Button) -> bool: return b.text == "+")
	GameDriver.button(main, (steppers[1] as Button).get_global_rect().get_center(), true)


## Giữ nút GÓC ► một giây: bước đầu ngay, rồi lặp mỗi 0,05 giây sau 0,35 giây.
func test_held_stepper_repeats(t: Checks) -> void:
	var main := await GameDriver.open()
	_hold_elevation(main)
	for i in 50: main._hud._process(0.02)
	t.ok(main.flow.state.selected.aim.elevation >= 50.0, "nhiều bước: %s" % main.flow.state.selected.aim.elevation)
	main.free()


## Nút đang giữ thôi lặp khi sang lượt, đổi máy, đổi đạn, bắn hoặc chơi lại.
func test_held_stepper_stops_on_a_change(t: Checks) -> void:
	for key: Key in [KEY_ENTER, KEY_2, KEY_X, KEY_SPACE, KEY_F5]:
		var main := await GameDriver.open()
		_hold_elevation(main)
		for i in 25: main._hud._process(0.02)
		GameDriver.press(main, key)
		var aims: Array = main.flow.state.machines.map(func(m: MachineState) -> float: return m.aim.elevation)
		for i in 50: main._hud._process(0.02)
		t.ok(aims == main.flow.state.machines.map(func(m: MachineState) -> float: return m.aim.elevation), "phím %s: không máy nào bị chỉnh tiếp" % OS.get_keycode_string(key))
		main.free()


## Chuột đang kéo không chỉnh tiếp máy của lượt sau, trận sau hay máy vừa đổi; bấm lại thì kéo được.
func test_held_drag_stops_on_a_change(t: Checks) -> void:
	for on_bar: bool in [false, true]:
		for key: Key in [KEY_ENTER, KEY_F5, KEY_2]:
			var main := await GameDriver.open()
			var bar: Control = main._hud._power_bar
			var from := bar.global_position + bar.size * Vector2(0.6, 0.5) if on_bar else MAP_POINT
			var label := "%s, phím %s" % ["thanh lực" if on_bar else "bản đồ", OS.get_keycode_string(key)]
			var old: MachineState = main.flow.state.selected
			GameDriver.button(main, from, true)
			GameDriver.move(main, from, from + Vector2(20, 0))
			t.ok(old.aim.power != 0.5 or old.aim.yaw != 0.0, label + ": đang kéo được")
			GameDriver.press(main, key)
			var next: MachineState = main.flow.state.selected
			t.ok(next != old, label + ": máy khác")
			GameDriver.move(main, from + Vector2(20, 0), from + Vector2(60, 0))
			t.ok(next.aim.power == 0.5 and next.aim.yaw == 0.0, label + ": máy mới đứng yên, %s, %s" % [next.aim.power, next.aim.yaw])
			GameDriver.button(main, from + Vector2(60, 0), false)
			t.ok(main.flow.state.selected == next, label + ": thả chuột không thành bấm chọn")
			GameDriver.button(main, from, true)
			GameDriver.move(main, from, from + Vector2(20, 0))
			t.ok(next.aim.power != 0.5 or next.aim.yaw != 0.0, label + ": bấm lại thì kéo được")
			main.free()


func test_fire_button_keeps_its_width(t: Checks) -> void:
	var main := await GameDriver.open()
	var before: Rect2 = main._hud._fire.get_global_rect()
	GameDriver.press(main, KEY_SPACE)
	for i in 2: await main.get_tree().process_frame
	t.ok(main._hud._fire.text == "XEM NHANH" and main._hud._fire.get_global_rect() == before, "%s thành %s" % [before, main._hud._fire.get_global_rect()])
	main.free()
