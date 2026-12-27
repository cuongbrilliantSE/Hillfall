extends RefCounted

var c := Tuning.new()


func _flat() -> TerrainField:
	var f := TerrainField.new(); f.set_bedrock(12.0); return f


func test_level_ground_fires_true(t: Checks) -> void:
	var m := MachineState.new(Vector2(100, 100), 30.0, _flat(), c)
	t.ok(m.fire_direction(45.0).is_equal_approx(Ballistics.direction(45.0, 30.0)), "không lệch")


func test_recoil_tilts_back(t: Checks) -> void:
	var m := MachineState.new(Vector2(100, 100), 0.0, _flat(), c)
	m.recoil(1.0)
	t.near(m.tilt_forward_deg(), 1.3, 0.15, "phát đầu trên cỏ")
	var first := m.tilt_forward_deg()
	m.recoil(1.0)
	t.ok(m.tilt_forward_deg() - first < first * 0.6, "phát sau lún ít hơn")
	var d := m.fire_direction(45.0)
	t.ok(rad_to_deg(asin(d.y)) > 46.0, "ngửa ra sau thì bắn cao hơn")


func test_side_tilt_turns_shot(t: Checks) -> void:
	var f := _flat()
	for z in 321:
		for x in 513: f.heights[z * 513 + x] = -0.0349 * (z - 100)   # dốc 2° xuống phía phải
	var m := MachineState.new(Vector2(100, 100), 0.0, f, c)
	t.near(m.tilt_side_deg(), 0.0, 0.01, "đặt máy thì đã kê")
	m.shim = Vector2.ZERO
	t.near(m.tilt_side_deg(), 2.0, 0.05, "bỏ kê thì nghiêng phải")
	t.ok(m.fire_direction(45.0).z > 0.02, "đạn lệch phải")


func test_shim_survives_turning(t: Checks) -> void:
	var f := _flat()
	for z in 321:
		for x in 513: f.heights[z * 513 + x] = tan(deg_to_rad(5.0)) * x
	var m := MachineState.new(Vector2(100, 100), 0.0, f, c)
	m.aim.nudge(0, 0, 60)
	t.near(m.tilt_forward_deg(), 0.0, 0.05, "xoay rồi vẫn thăng bằng")
	t.near(m.tilt_side_deg(), 0.0, 0.05, "xoay rồi vẫn thăng bằng")


func test_level_after_recoil(t: Checks) -> void:
	var m := MachineState.new(Vector2(100, 100), 0.0, _flat(), c)
	m.recoil(1.0)
	t.ok(m.level(), "kê được")
	t.near(m.tilt_forward_deg(), 0.0, 0.01, "thăng bằng lại")


func test_topple_ignores_shim(t: Checks) -> void:
	var f := _flat()
	for z in 321:
		for x in 513: f.heights[z * 513 + x] = tan(deg_to_rad(22.0)) * x * 0.5 if x < 90 else tan(deg_to_rad(22.0)) * (x - 45)
	var m := MachineState.new(Vector2(100, 100), 0.0, f, c)
	t.ok(not m.level(), "dốc quá 12 độ thì không kê được")
	t.ok(m.check_topple() and not m.standing, "dốc quá 13 độ thì đổ")


func test_hillside_shots_topple_enemy(t: Checks) -> void:
	var f := TrainingMap.build()
	var m := MachineState.new(TrainingMap.ENEMY_XZ, 180.0, f, c)
	t.ok(not m.check_topple(), "ban đầu đứng vững")
	var s := SoilSettler.new(f, c); var shots := 0
	while m.standing and shots < 6:
		f.dig_crater(Vector2(333, 185), 120000.0, c); s.begin(); s.finish(5000.0)
		m.check_topple(); shots += 1
	t.ok(not m.standing and shots >= 1 and shots <= 5, "đổ sau %d phát" % shots)


func test_basis_matches_tilt_and_shot(t: Checks) -> void:
	var f := _flat()
	for z in 321:
		for x in 513: f.heights[z * 513 + x] = 0.08 * x - 0.05 * z
	var m := MachineState.new(Vector2(100, 100), 35.0, f, c)
	m.shim = Vector2.ZERO
	var b := m.basis()
	t.ok(b.is_equal_approx(b.orthonormalized()), "trực chuẩn")
	t.near(b.determinant(), 1.0, 1e-4, "không lật gương")
	t.ok(b.y.is_equal_approx(Vector3(-0.08, 1.0, 0.05).normalized()), "trục đứng theo pháp tuyến")
	t.ok(b.x.is_equal_approx(m.fire_direction(0.0)), "trục trước theo hướng bắn")
	t.near(rad_to_deg(atan2(b.x.z, b.x.x)), 35.0, 0.5, "trục trước theo hướng xoay")


func test_basis_level_matches_model_yaw(t: Checks) -> void:
	var f := _flat()
	var m := MachineState.new(Vector2(100, 100), 30.0, f, c)
	var model := Machine.new(MachineState.Kind.TREBUCHET, Color.BLUE)
	model.apply(m, f)
	t.ok(m.basis().is_equal_approx(model.basis), "trùng cách xoay mô hình")
	t.ok(model.basis.x.is_equal_approx(Ballistics.direction(0.0, 30.0)), "mặt trước theo hướng bắn")
	model.free()


func test_level_keeps_ground(t: Checks) -> void:
	var m := MachineState.new(Vector2(100, 100), 0.0, _flat(), c)
	m.recoil(1.0)
	var before := _heights(m)
	var gradient := m.ground_gradient()
	m.level()
	t.ok(_heights(m) == before, "kê không đụng tới đất")
	t.ok(m.ground_gradient().is_equal_approx(gradient), "độ dốc đất giữ nguyên")
	t.ok(m.shim.is_equal_approx(gradient), "chêm đúng độ dốc")


func _heights(m: MachineState) -> PackedFloat32Array:
	return m._field.heights.duplicate()


func test_recoil_shakes_by_power(t: Checks) -> void:
	var f := _flat()
	var m := MachineState.new(Vector2(100, 100), 0.0, f, c)
	m.recoil(0.5)
	t.ok(m.shots == 1, "đếm phát bắn")
	t.near(f.looseness_at(100, 100), c.shake_amount * 0.5, 1e-4, "rung theo lực")
	t.near(f.looseness_at(100 + c.shake_radius + 1.0, 100), 0.0, 1e-6, "ngoài bán kính rung")


func test_loose_sinks_more_rock_less(t: Checks) -> void:
	var soft := _flat()
	soft.looseness.fill(1.0)
	var rock := TerrainField.new()
	rock.set_bedrock(0.05)
	var a := MachineState.new(Vector2(100, 100), 0.0, soft, c)
	var b := MachineState.new(Vector2(100, 100), 0.0, rock, c)
	a.recoil(1.0)
	b.recoil(1.0)
	var load := (c.machine_mass + 20000.0) * c.gravity / c.footprint_area
	t.near(-soft.height_at(100, 100), load / c.stiffness_loose, 1e-4, "đất tơi")
	t.near(-rock.height_at(100, 100), load / c.stiffness_rock, 1e-4, "nền đá")


func test_toppled_stays_down(t: Checks) -> void:
	var f := _flat()
	for z in 321:
		for x in 513: f.heights[z * 513 + x] = tan(deg_to_rad(22.0)) * x
	var m := MachineState.new(Vector2(100, 100), 0.0, f, c)
	t.ok(m.check_topple(), "đổ")
	f.heights.fill(0.0)
	t.ok(m.check_topple() and not m.standing, "đất phẳng lại cũng không tự dựng")
	t.ok(not m.level() and m.shim == Vector2.ZERO, "máy đổ không kê được")


func test_red_right_is_shooter_right(t: Checks) -> void:
	var m := MachineState.new(Vector2(400, 160), 180.0, _flat(), c, MachineState.Kind.TREBUCHET, MachineState.Side.RED, 2)
	m.aim.nudge(0, 0, 10)
	t.near(m.yaw, 190.0, 1e-4, "cộng vào hướng đặt máy")
	t.ok(m.fire_direction(45).z < 0.0, "phải của phe Đỏ là phía -z")
	t.ok(m.label() == "Đỏ 2", m.label())


func test_new_machine_defaults(t: Checks) -> void:
	var m := MachineState.new(Vector2(100, 100), 0.0, _flat(), c)
	t.ok(m.kind == MachineState.Kind.TREBUCHET and m.side == MachineState.Side.BLUE, "trebuchet phe Xanh")
	t.ok(m.number == 1 and m.label() == "Xanh 1", m.label())
	t.ok(m.health == 100.0 and m.facing == 0.0, "đủ độ bền")
	t.near(m.release_height(), 10.0, 1e-6, "điểm thả trebuchet")
	t.ok(m.shells() == [Shell.Kind.STONE_100, Shell.Kind.STONE_40, Shell.Kind.LIGHT, Shell.Kind.STONE_200], str(m.shells()))
	var b := MachineState.new(Vector2(100, 100), 0.0, _flat(), c, MachineState.Kind.BALLISTA)
	t.near(b.release_height(), 3.0, 1e-6, "điểm thả ballista")
	t.ok(b.shells() == [Shell.Kind.BOLT], str(b.shells()))
	t.ok(b.aim.elevation == 20.0 and b.aim.shell == Shell.Kind.BOLT, "ballista ngắm sẵn mũi tên")


func test_ballista_recoil_is_a_tenth(t: Checks) -> void:
	var heavy := MachineState.new(Vector2(100, 100), 0, _flat(), c)
	var light := MachineState.new(Vector2(300, 100), 0, _flat(), c, MachineState.Kind.BALLISTA)
	heavy.recoil(1.0); light.recoil(1.0)
	t.near(tan(deg_to_rad(light.tilt_forward_deg())) / tan(deg_to_rad(heavy.tilt_forward_deg())), 0.1, 0.01, "một phần mười")


## Lực kéo chỉ đổi độ rung của ballista, không đổi độ lún.
func test_ballista_power_only_shakes(t: Checks) -> void:
	var weak_field := _flat()
	var strong_field := _flat()
	var weak := MachineState.new(Vector2(100, 100), 0, weak_field, c, MachineState.Kind.BALLISTA)
	var strong := MachineState.new(Vector2(100, 100), 0, strong_field, c, MachineState.Kind.BALLISTA)
	weak.recoil(0.2); strong.recoil(1.0)
	t.ok(weak_field.heights == strong_field.heights, "lún như nhau")
	t.near(weak_field.looseness_at(100, 100), c.ballista_recoil * c.shake_amount * 0.2, 1e-5, "rung nhẹ")
	t.near(strong_field.looseness_at(100, 100), c.ballista_recoil * c.shake_amount, 1e-5, "rung hết")


## Đối trọng suy từ lực truyền vào, không phải lực đang ngắm.
func test_trebuchet_recoil_follows_power(t: Checks) -> void:
	var f := _flat()
	var m := MachineState.new(Vector2(100, 100), 0, f, c)
	m.recoil(0.0)
	var load := (c.machine_mass + 2.0 * c.counterweight_min) * c.gravity / c.footprint_area
	t.near(-f.height_at(100, 100), load / c.stiffness_grass, 1e-4, "đối trọng nhẹ nhất")


func test_damage_breaks_machine(t: Checks) -> void:
	var m := MachineState.new(Vector2(100, 100), 0, _flat(), c)
	m.take_damage(50); t.ok(m.standing and m.health == 50.0, "còn đứng")
	m.take_damage(60); t.ok(not m.standing and m.health == 0.0, "bị phá, không âm")


func test_damage_never_heals_or_hits_fallen(t: Checks) -> void:
	var m := MachineState.new(Vector2(100, 100), 0, _flat(), c)
	m.take_damage(40); m.take_damage(-30)
	t.ok(m.health == 60.0, "không cộng độ bền")
	m.standing = false
	m.take_damage(25)
	t.ok(m.health == 60.0, "máy đã đổ thì thôi")


func test_ballista_speed(t: Checks) -> void:
	var m := MachineState.new(Vector2(100, 100), 0, _flat(), c, MachineState.Kind.BALLISTA)
	m.aim.nudge(1, 0, 0)
	t.near(m.launch_speed(Shell.make(Shell.Kind.BOLT, c)), 65.0, 1e-4, "căng hết")
	m.aim.nudge(-1, 0, 0)
	t.near(m.launch_speed(Shell.make(Shell.Kind.BOLT, c)), 40.0, 1e-4, "căng ít nhất")


func test_trebuchet_speed_uses_own_aim(t: Checks) -> void:
	var m := MachineState.new(Vector2(100, 100), 0, _flat(), c)
	m.aim.nudge(1, 0, 0)
	t.near(m.launch_speed(Shell.make(Shell.Kind.STONE_100, c)), 70.87, 0.02, "đá 100 lực tối đa")


## Đất gồ ghề, có hố cạnh máy: xoay hướng ngắm không được đổi độ dốc, độ cao, chuyện đổ hay kê lại.
func test_aim_does_not_move_the_feet(t: Checks) -> void:
	for spot: Vector2 in [Vector2(6, 6), Vector2(0, 8), Vector2(9, 0)]:
		for energy: float in [30000.0, 120000.0]:
			var f := _flat()
			var m := MachineState.new(Vector2(100, 100), 30.0, f, c)
			f.dig_crater(m.xz + spot, energy, c)
			var gradient := m.ground_gradient()
			var height := m.ground_height()
			var falls := rad_to_deg(atan(gradient.length())) > c.topple_deg
			var levels := rad_to_deg(atan(gradient.length())) <= c.level_max_deg
			for deg: float in [-60.0, -44.0, 17.0, 60.0]:
				var name := "hố %s, %d J, xoay %d" % [spot, energy, deg]
				var turned := MachineState.new(m.xz, 30.0, f, c)
				turned.shim = Vector2.ZERO
				turned.aim.nudge(0, 0, deg)
				t.ok(turned.ground_gradient().is_equal_approx(gradient), "%s: độ dốc %s, cần %s" % [name, turned.ground_gradient(), gradient])
				t.near(turned.ground_height(), height, 1e-5, name + ": độ cao")
				t.ok(turned.level() == levels, name + ": kê lại")
				t.ok(turned.shim.is_equal_approx(gradient if levels else Vector2.ZERO), "%s: phần chêm %s" % [name, turned.shim])
				t.ok(turned.check_topple() == falls, name + ": đổ")


## Máy giật ép đất theo hướng bắn, dù độ nghiêng đo ở hướng đặt máy.
func test_recoil_follows_the_aim(t: Checks) -> void:
	var m := MachineState.new(Vector2(100, 100), 0.0, _flat(), c)
	m.aim.nudge(0, 0, 60)
	m.recoil(1.0)
	var uphill := m.ground_gradient().normalized()
	t.ok(uphill.dot(Vector2.from_angle(deg_to_rad(60.0))) > 0.95, "đất lún về phía sau hướng bắn: %s" % uphill)
	t.ok(m.tilt_forward_deg() > 0.9 and absf(m.tilt_side_deg()) < 0.4, "máy ngửa theo hướng bắn: %f, %f" % [m.tilt_forward_deg(), m.tilt_side_deg()])
