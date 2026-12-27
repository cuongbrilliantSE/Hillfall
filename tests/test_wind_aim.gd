extends RefCounted

var c := Tuning.new()


func test_wind_limits_and_drift(t: Checks) -> void:
	var w := WindSource.new(42, c)
	for i in 500:
		var before := w.current
		var now := w.advance()
		var flat := Vector2(now.x, now.z).length()
		if flat > 12.001 or absf(now.y) > 2.001:
			t.ok(false, "vượt giới hạn")
		if absf(flat - Vector2(before.x, before.z).length()) > 3.001:
			t.ok(false, "đổi quá gắt")
	t.ok(true, "đã chạy 500 lần")


func test_wind_repeatable(t: Checks) -> void:
	var a := WindSource.new(5, c)
	var b := WindSource.new(5, c)
	t.ok(a.current == b.current and a.advance() == b.advance(), "cùng seed, cùng gió")
	t.ok(a.current != a.advance(), "gió có đổi")


func test_aim_limits(t: Checks) -> void:
	var a := AimState.new(c)
	a.nudge(9, 99, 999)
	t.ok(a.power == 1.0 and a.elevation == 70.0 and a.yaw == 60.0, "chặn trên")
	t.near(a.counterweight(), 10000.0, 0.01, "đối trọng tối đa")
	a.nudge(-9, -99, -999)
	t.ok(a.power == 0.0 and a.elevation == 30.0 and a.yaw == -60.0, "chặn dưới")


func test_restore(t: Checks) -> void:
	var a := AimState.new(c)
	t.ok(not a.restore() and a.elevation == 45.0, "chưa bắn thì không đổi gì")
	a.nudge(0.1, 5, 3)
	a.remember()
	a.nudge(0.2, 5, 3)
	t.ok(a.restore(), "khôi phục được")
	t.near(a.power, 0.6, 1e-5, "lực")
	t.near(a.elevation, 50.0, 1e-5, "góc")
	t.near(a.yaw, 3.0, 1e-5, "hướng")


func test_ballista_limits(t: Checks) -> void:
	var a := AimState.new(c, MachineState.Kind.BALLISTA)
	a.nudge(0, 90, 0); t.near(a.elevation, 30.0, 1e-4, "cao nhất")
	a.nudge(0, -90, 0); t.near(a.elevation, -5.0, 1e-4, "thấp nhất")


func test_defaults_by_kind(t: Checks) -> void:
	var heavy := AimState.new(c)
	t.ok(heavy.elevation == 45.0 and heavy.power == 0.5 and heavy.shell == Shell.Kind.STONE_100, "trebuchet")
	var light := AimState.new(c, MachineState.Kind.BALLISTA)
	t.ok(light.elevation == 20.0 and light.power == 0.5 and light.shell == Shell.Kind.BOLT, "ballista")


func test_restore_brings_back_shell(t: Checks) -> void:
	var a := AimState.new(c)
	a.shell = Shell.Kind.LIGHT
	a.remember()
	a.shell = Shell.Kind.STONE_40
	t.ok(a.restore() and a.shell == Shell.Kind.LIGHT, "nhớ cả loại đạn")
