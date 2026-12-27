extends RefCounted


func _rig(field: TerrainField) -> CameraRig:
	var rig := CameraRig.new()
	rig.setup(field)
	return rig


func test_hill_does_not_hide_pivot(t: Checks) -> void:
	var f := TrainingMap.build()
	var rig := _rig(f)
	var pivot := Vector3(225, f.height_at(225, 110) + 1.0, 110)
	var pitch := rig.clear_pitch(pivot, 0.0, 24.0, 75.0)
	t.ok(pitch > 24.0, "phải ngẩng lên để qua đồi")
	var back := -Ballistics.direction(-pitch, 0.0)
	for d in range(3, 76):
		var p := pivot + back * d
		if p.y < f.height_at(p.x, p.z): t.ok(false, "vẫn bị che ở %d m" % d)
	rig.free()


func test_open_ground_keeps_pitch(t: Checks) -> void:
	var rig := _rig(TerrainField.new())
	t.near(rig.clear_pitch(Vector3(200, 1, 160), 0.0, 24.0, 75.0), 24.0, 1e-4, "giữ nguyên")
	rig.free()


## Góc ngẩng camera đang hiện, tính ngược từ vị trí của nó.
func _shown_pitch(rig: CameraRig) -> float:
	var offset := rig._camera.position - rig._shown_pivot
	return rad_to_deg(asin(offset.y / offset.length()))


func test_shown_pitch_eases_and_returns(t: Checks) -> void:
	var f := TrainingMap.build()
	var rig := _rig(f)
	rig.distance = 75.0
	rig.pivot = Vector3(225, f.height_at(225, 110) + 1.0, 110)
	var previous := _shown_pitch(rig)
	var biggest_jump := 0.0
	for i in 240:
		rig._process(1.0 / 60.0)
		biggest_jump = maxf(biggest_jump, absf(_shown_pitch(rig) - previous))
		previous = _shown_pitch(rig)
	var clear := rig.clear_pitch(rig.pivot, 0.0, 24.0, 75.0)
	t.near(previous, clear, 0.1, "đã ngẩng qua đồi")
	t.ok(biggest_jump < 8.0, "không giật: %f" % biggest_jump)
	t.near(rig.pitch, 24.0, 1e-4, "góc người chơi chọn giữ nguyên")
	# Quay sang phía thoáng thì về lại góc đã chọn.
	rig.yaw = 180.0
	for i in 240:
		rig._process(1.0 / 60.0)
	t.near(_shown_pitch(rig), 24.0, 0.1, "trở về góc đã chọn")
	rig.free()


func test_drag_while_lifted_does_not_overshoot(t: Checks) -> void:
	var f := TrainingMap.build()
	var rig := CameraRig.new()
	rig.distance = 75.0
	rig.pivot = Vector3(225, f.height_at(225, 110) + 1.0, 110)
	rig.setup(f)
	var lifted := _shown_pitch(rig)
	t.ok(lifted > 30.0, "đã ngẩng ngay khi dựng: %f" % lifted)
	rig.orbit(Vector2(0, 16))
	rig._process(1.0 / 60.0)
	t.near(_shown_pitch(rig), lifted, 2.0, "kéo chuột khi đang bị đẩy lên không làm vọt")
	rig.free()


## Dựng rig đang bị đồi đẩy lên.
func _lifted_rig() -> CameraRig:
	var f := TrainingMap.build()
	var rig := CameraRig.new()
	rig.distance = 75.0
	rig.pivot = Vector3(225, f.height_at(225, 110) + 1.0, 110)
	rig.setup(f)
	return rig


## Kéo chuột rồi đặt lại camera mà chưa cho trôi thêm chút nào.
func _drag(rig: CameraRig, delta_px: Vector2) -> float:
	rig.orbit(delta_px)
	rig._process(0.0)
	return _shown_pitch(rig)


func test_drag_down_follows_after_lift(t: Checks) -> void:
	var rig := _lifted_rig()
	rig.yaw = 180.0
	for i in 1200:
		rig._process(1.0 / 60.0)
	t.near(_drag(rig, Vector2(0, -16)), 20.0, 0.01, "kéo xuống 4 độ thì theo ngay")
	rig.free()


func test_drag_down_with_small_leftover_lift(t: Checks) -> void:
	var rig := _rig(TerrainField.new())
	rig.pitch = 45.0
	rig._lift = 0.5
	rig._process(0.0)
	t.near(_drag(rig, Vector2(0, -80)), 25.5, 0.01, "kéo xuống 20 độ thì theo đủ 20 độ")
	rig.free()


func test_drag_does_not_jump_while_lift_eases(t: Checks) -> void:
	var rig := _lifted_rig()
	var lifted := _shown_pitch(rig)
	# Kéo ngang sang phía thoáng: góc ngẩng chưa được đổi đột ngột.
	t.near(_drag(rig, Vector2(720, 0)), lifted, 0.01, "kéo ngang không giật")
	rig._process(1.0 / 60.0)
	var easing := _shown_pitch(rig)
	t.near(_drag(rig, Vector2(0, -4)), easing - 1.0, 0.01, "đang hạ dần, kéo xuống đúng 1 độ")
	t.near(_drag(rig, Vector2(0, 4)), easing - 1.0, 0.01, "đang hạ dần, kéo lên không giật")
	rig.free()


func test_drag_down_while_blocked_stays(t: Checks) -> void:
	var rig := _lifted_rig()
	var lifted := _shown_pitch(rig)
	t.near(_drag(rig, Vector2(0, -16)), lifted, 0.01, "đồi còn che thì không hạ")
	rig.free()


func test_game_uses_rig_camera(t: Checks) -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	t.ok(main.get_viewport().get_camera_3d() == main._camera_rig._camera, "đúng camera")
	main.free()


## Đổi máy hay đổi phe: chuyển êm trong khoảng 0,8 giây, không giật.
func test_look_from_eases(t: Checks) -> void:
	var rig := _rig(TerrainField.new())
	rig.look_from(Vector3(100, 8, 100), 0.0)
	for i in 60: rig._process(1.0 / 60.0)
	rig.look_from(Vector3(400, 8, 200), 180.0)
	var start := rig._camera.position
	var previous := start
	var fastest := 0.0
	for i in 24:
		rig._process(1.0 / 60.0)
		fastest = maxf(fastest, rig._camera.position.distance_to(previous))
		previous = rig._camera.position
		if i == 0: t.ok(previous.distance_to(start) < 5.0, "khởi động nhẹ: %f" % previous.distance_to(start))
	var facing := -rig._camera.basis.z
	t.ok(absf(facing.x) < 0.5, "giữa chừng đang quay ngang: %s" % facing)
	t.ok(fastest < 30.0, "không nhảy cóc: %f" % fastest)
	for i in 26: rig._process(1.0 / 60.0)
	t.ok(rig._shown_pivot.is_equal_approx(Vector3(400, 8, 200)), "đã tới nơi sau 0,83 giây: %s" % rig._shown_pivot)
	t.ok(-rig._camera.basis.z.x < -0.8 and rig._camera.position.x > 480.0, "nhìn về phía ngược lại, từ sau lưng")
	rig.free()


func test_orbit_and_follow_during_the_turn(t: Checks) -> void:
	var rig := _rig(TerrainField.new())
	rig.look_from(Vector3(400, 8, 200), 180.0)
	rig._process(0.2)
	rig.orbit(Vector2(40, 0))
	rig._process(1.0)
	t.near(absf(wrapf(rig.shown_yaw(), 0.0, 360.0)), 190.0, 0.01, "xoay tay lúc đang chuyển vẫn được tính")
	rig.look_from(Vector3(100, 8, 100), 0.0)
	rig.follow(Vector3(250, 20, 150))
	for i in 180: rig._process(1.0 / 60.0)
	t.ok(rig._shown_pivot.distance_to(Vector3(250, 20, 150)) < 1.0, "bám đạn được ngay")
	rig.look_from(Vector3(100, 8, 100), 0.0)
	rig._process(1.0)
	t.ok(rig._shown_pivot.is_equal_approx(Vector3(100, 8, 100)), "nhìn từ máy thì thôi bám đạn")
	rig.free()
