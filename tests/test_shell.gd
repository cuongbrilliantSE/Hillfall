extends RefCounted

var c := Tuning.new()


func _range(shell: Shell, speed: float, elevation: float, wind: Vector3) -> Vector3:
	return Ballistics.fly(Vector3(0, 0.001, 0), Ballistics.direction(elevation, 0) * speed, wind,
		shell.drag_k, func(_x, _z): return 0.0, Rect2(-10, -500, 900, 1000), c).end_position


func test_ranges_match_design(t: Checks) -> void:
	for row: Array in [[Shell.Kind.STONE_100, 123.0, 445.0, 11.6], [Shell.Kind.STONE_40, 158.0, 533.0, 20.6],
			[Shell.Kind.LIGHT, 146.0, 346.0, 51.2], [Shell.Kind.STONE_200, 90.0, 336.5, 6.1]]:
		var s := Shell.make(row[0], c)
		var slow := Ballistics.launch_speed(c.counterweight_min, s.mass, c)
		var fast := Ballistics.launch_speed(c.counterweight_max, s.mass, c)
		t.near(_range(s, slow, 45, Vector3.ZERO).x, row[1], row[1] * 0.02, s.label + " gần")
		t.near(_range(s, fast, 45, Vector3.ZERO).x, row[2], row[2] * 0.02, s.label + " xa")
		t.near(_range(s, fast, 45, Vector3(0, 0, 12)).z, row[3], row[3] * 0.02, s.label + " lệch")


func test_bolt_range(t: Checks) -> void:
	var s := Shell.make(Shell.Kind.BOLT, c)
	t.near(_range(s, 40, 30, Vector3.ZERO).x, 138.0, 2.8, "gần")
	t.near(_range(s, 65, 30, Vector3.ZERO).x, 351.0, 7.0, "xa")
	t.near(_range(s, 65, 30, Vector3(0, 0, 12)).z, 3.5, 0.1, "lệch")


func test_table(t: Checks) -> void:
	for row: Array in [[Shell.Kind.STONE_100, "Đá 100", 100.0, 100.0, true, false],
			[Shell.Kind.STONE_40, "Đá 40", 40.0, 100.0, true, false],
			[Shell.Kind.LIGHT, "Nhẹ", 10.0, 50.0, false, true],
			[Shell.Kind.BOLT, "Mũi tên", 4.0, 50.0, false, false]]:
		var s := Shell.make(row[0], c)
		t.ok([s.kind, s.label, s.mass, s.direct_damage, s.digs, s.smokes] == row, s.label)
