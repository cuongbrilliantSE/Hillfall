extends RefCounted

var c := Tuning.new()


## Một ván mới: bản đồ, các máy, thông số ngắm của máy bắn và đạo diễn.
class Game:
	var field: TerrainField
	var shooter: MachineState
	var enemy: MachineState
	var aim: AimState:
		get: return shooter.aim
	var machines: Array[MachineState]
	var director: ShotDirector


func _game(enemy_at := TrainingMap.ENEMY_XZ) -> Game:
	var g := Game.new()
	g.field = TrainingMap.build()
	g.shooter = MachineState.new(TrainingMap.MACHINE_XZ, 0.0, g.field, c)
	g.enemy = _red(g, enemy_at, 1)
	g.machines = [g.shooter, g.enemy]
	g.director = ShotDirector.new(g.field, c, g.machines)
	return g


func _red(g: Game, at: Vector2, number: int) -> MachineState:
	return MachineState.new(at, 180.0, g.field, c, MachineState.Kind.TREBUCHET, MachineState.Side.RED, number)


## Đất phẳng, một máy bắn ở (100, 160) quay về +x; thêm máy khác bằng _add_red, _add_blue.
func _flat(kind := MachineState.Kind.TREBUCHET, shell := Shell.Kind.STONE_100) -> Game:
	var g := Game.new()
	g.field = TerrainField.new()
	g.field.set_bedrock(c.soil_depth)
	g.shooter = MachineState.new(Vector2(100, 160), 0.0, g.field, c, kind)
	g.shooter.aim.shell = shell
	g.machines = [g.shooter]
	g.director = ShotDirector.new(g.field, c, g.machines)
	return g


func _add_red(g: Game, at: Vector2) -> MachineState:
	g.enemy = _red(g, at, g.machines.size())
	g.machines.append(g.enemy)
	return g.enemy


func _add_blue(g: Game, at: Vector2) -> MachineState:
	var friend := MachineState.new(at, 0.0, g.field, c, MachineState.Kind.TREBUCHET,
		MachineState.Side.BLUE, g.machines.size() + 1)
	g.machines.append(friend)
	return friend


## Chỗ đạn sẽ rơi nếu bắn lúc này, lặng gió.
func _landing(g: Game) -> Vector2:
	var end := g.director.predict(g.shooter, Vector3.ZERO).end_position
	return Vector2(end.x, end.z)


## Bắn lặng gió rồi xem nhanh tới khi biết kết quả.
func _shoot(g: Game) -> ShotReport:
	g.director.fire(g.shooter, Vector3.ZERO)
	while g.director.phase != ShotDirector.Phase.LANDED: g.director.skip()
	return g.director.last_report


## Chỗ đá nằm sau khi chạm đất: trên mặt đất hiện tại, ngay điểm rơi.
func _resting(g: Game) -> Vector3:
	var end := g.director.last_flight.end_position
	return Vector3(end.x, g.field.height_at(end.x, end.z), end.z)


## Dốc đứng 30 độ quanh một điểm, không đánh dấu nên đất không tự trượt.
func _tip_ground(f: TerrainField, at: Vector2) -> void:
	for z in range(int(at.y) - 6, int(at.y) + 7):
		for x in range(int(at.x) - 6, int(at.x) + 7):
			f.heights[z * TerrainField.SIZE_X + x] += tan(deg_to_rad(30.0)) * (x - at.x)


func test_phases(t: Checks) -> void:
	var g := _game()
	var d := g.director
	t.ok(d.fire(g.shooter, Vector3.ZERO), "bắn được")
	t.ok(d.phase == ShotDirector.Phase.RELEASING, "đang vung tay đòn")
	d.advance(1.3)
	t.ok(d.phase == ShotDirector.Phase.FLYING, "đang bay")
	d.advance(d.last_flight.time)
	t.ok(d.phase == ShotDirector.Phase.SETTLING, "đất đang trượt")
	t.ok(d.stone_position().is_equal_approx(_resting(g)), "đúng chỗ rơi")
	d.advance(ShotDirector.SETTLE_TIME)
	t.ok(d.phase == ShotDirector.Phase.LANDED, "đã rơi")
	t.ok(d.stone_position().is_equal_approx(_resting(g)), "đá nằm trên đất mới")
	d.advance(3.1)
	t.ok(d.phase == ShotDirector.Phase.AIMING, "ngắm lại")


func test_stone_follows_flight(t: Checks) -> void:
	var g := _game()
	var d := g.director
	d.fire(g.shooter, Vector3.ZERO)
	d.advance(1.2)
	t.ok(d.stone_position().is_equal_approx(d.last_flight.points[0]), "xuất phát từ điểm thả")
	d.advance(1.0)
	t.near(d.stone_position().distance_to(d.last_flight.points[120]), 0.0, 0.05, "sau 1 giây")


func test_repeated_fire_ignored(t: Checks) -> void:
	var g := _game()
	var d := g.director
	d.fire(g.shooter, Vector3.ZERO)
	var first := d.last_flight
	t.ok(not d.fire(g.shooter, Vector3.ZERO) and d.last_flight == first, "bỏ qua lần bấm thứ hai")


func test_change_during_flight(t: Checks) -> void:
	var g := _game()
	var d := g.director
	var a := g.aim
	d.fire(g.shooter, Vector3.ZERO)
	var end := d.last_flight.end_position
	a.nudge(0.4, 10, 20)
	d.advance(1.3)
	d.advance(60.0)
	t.ok(d.last_flight.end_position == end and d.stone_position().is_equal_approx(_resting(g)), "không đổi")


func test_out_of_map(t: Checks) -> void:
	var g := _game()
	var d := g.director
	g.aim.nudge(1, 0, 60)
	d.fire(g.shooter, Vector3.ZERO)
	t.ok(d.last_report.out_of_map and d.last_report.text() == "Đạn bay ra khỏi bản đồ", "báo rõ")
	d.skip()
	t.ok(d.phase == ShotDirector.Phase.LANDED, "nhảy tới lúc rơi")
	d.skip()
	t.ok(d.phase == ShotDirector.Phase.AIMING, "ngắm lại được")


func test_signals(t: Checks) -> void:
	var g := _game()
	var d := g.director
	var log: Array[String] = []
	d.fired.connect(func() -> void: log.append("fired"))
	d.landed.connect(func() -> void: log.append("landed"))
	d.ready_again.connect(func() -> void: log.append("ready"))
	d.skip()
	d.fire(g.shooter, Vector3.ZERO)
	d.skip()
	d.skip()
	d.skip()
	t.ok(log == ["fired", "landed", "ready"], str(log))


func test_preview_ignores_wind(t: Checks) -> void:
	var g := _game()
	var d := g.director
	var p := d.preview(g.shooter)
	d.fire(g.shooter, Vector3.ZERO)
	t.near(p.size(), d.last_flight.points.size() * 0.15, 2.0, "15% đầu, không gió")
	t.ok(p[p.size() - 1].is_equal_approx(d.last_flight.points[p.size() - 1]), "trùng đường bay")


func test_order_of_events(t: Checks) -> void:
	var g := _game(); var before: float = g.shooter.shots
	var aimed: Vector3 = g.shooter.fire_direction(45.0)
	var other := _game()
	var untouched := other.director.predict(other.shooter, Vector3.ZERO)
	g.director.fire(g.shooter, Vector3.ZERO)
	t.ok(g.shooter.shots == before + 1, "phản lực tính lúc bắn")
	t.ok(g.director.last_flight.points[1].direction_to(g.director.last_flight.points[2]).dot(aimed) > 0.999,
		"phát này chưa bị lệch vì chính phản lực của nó")
	t.ok(g.director.last_flight.points == untouched.points, "trùng đường bay khi máy chưa giật")
	t.ok(g.field.looseness_at(300, 160) == 0.0, "chưa rơi thì đất chưa đổi")


func test_skip_gives_same_ground(t: Checks) -> void:
	var a := _game(); var b := _game()
	a.director.fire(a.shooter, Vector3.ZERO); b.director.fire(b.shooter, Vector3.ZERO)
	while a.director.phase != ShotDirector.Phase.LANDED: a.director.advance(0.016)
	while b.director.phase != ShotDirector.Phase.LANDED: b.director.skip()
	t.ok(a.field.heights == b.field.heights, "xem nhanh không đổi kết quả")
	t.ok(a.field.looseness == b.field.looseness, "độ tơi cũng vậy")


## Xem dở rồi mới bấm, qua hai phát liền, đất vẫn y hệt.
func test_skip_midway_gives_same_ground(t: Checks) -> void:
	var a := _game(); var b := _game()
	for shot in 2:
		a.director.fire(a.shooter, Vector3.ZERO); b.director.fire(b.shooter, Vector3.ZERO)
		while a.director.phase != ShotDirector.Phase.LANDED: a.director.advance(0.016)
		b.director.advance(0.016)
		b.director.skip()
		b.director.advance(0.016)
		while b.director.phase != ShotDirector.Phase.LANDED: b.director.skip()
		t.ok(a.field.heights == b.field.heights, "phát %d" % (shot + 1))
		a.director.skip(); b.director.skip()


func test_out_of_map_leaves_ground(t: Checks) -> void:
	var g := _game(); var far := g.field.height_at(300, 60)
	g.aim.nudge(1, 0, 60)
	g.director.fire(g.shooter, Vector3.ZERO); g.director.skip()
	t.ok(g.director.phase == ShotDirector.Phase.LANDED, "bỏ qua pha sụt đất")
	t.near(g.field.height_at(300, 60), far, 1e-5, "không có hố")
	t.ok(g.director._settler.settled, "đất dưới máy đã yên")


func test_direct_hit_waits_for_the_stone(t: Checks) -> void:
	var scout := _game()
	var end := _landing(scout)
	var g := _game(Vector2(end.x + 3.0, end.y))
	g.director.fire(g.shooter, Vector3.ZERO)
	t.ok(g.enemy.standing and g.director.last_report.hits.is_empty(), "đá chưa tới thì máy còn đứng")
	g.director.skip()
	t.ok(g.director.phase == ShotDirector.Phase.SETTLING and not g.enemy.standing, "chạm là hỏng ngay")
	t.ok(g.director.last_report.hits[0].cause == ShotReport.Cause.DIRECT, "vì trúng trực tiếp")
	g.director.skip()
	t.ok(g.director.last_report.hits.size() == 1 and g.director.last_report.hits[0].cause == ShotReport.Cause.DIRECT,
		"đất yên rồi vẫn là đổ vì trúng, không vì đất")


func test_fallen_machine_cannot_fire(t: Checks) -> void:
	var g := _game()
	g.shooter.standing = false
	t.ok(not g.director.fire(g.shooter, Vector3.ZERO), "máy đã đổ không bắn")
	t.ok(g.director.phase == ShotDirector.Phase.AIMING and g.director.last_flight == null, "không đổi gì")
	t.ok(g.shooter.shots == 0, "không giật")


func test_impact_once(t: Checks) -> void:
	for watch: bool in [true, false]:
		var g := _game()
		var radii: Array[float] = []
		g.director.impact.connect(func(radius: float) -> void: radii.append(radius))
		g.director.fire(g.shooter, Vector3.ZERO)
		while g.director.phase != ShotDirector.Phase.AIMING:
			if watch:
				g.director.advance(0.016)
			else:
				g.director.skip()
		t.ok(radii.size() == 1 and radii[0] >= c.crater_radius_min, "một lần: %s" % str(radii))


func test_no_impact_off_map(t: Checks) -> void:
	for watch: bool in [true, false]:
		var g := _game()
		var log: Array[String] = []
		g.director.impact.connect(func(_radius: float) -> void: log.append("impact"))
		g.director.landed.connect(func() -> void: log.append("landed"))
		g.aim.nudge(1, 0, 60)
		g.director.fire(g.shooter, Vector3.ZERO)
		while g.director.phase != ShotDirector.Phase.LANDED:
			t.ok(g.director.phase != ShotDirector.Phase.SETTLING, "không qua pha sụt đất")
			if watch:
				g.director.advance(0.5)
			else:
				g.director.skip()
		t.ok(log == ["landed"], str(log))


## Một lần advance dài quá hạn phải làm đất yên ngay, không chỉ một phần việc trong khung.
func test_settle_time_forces_finish(t: Checks) -> void:
	var g := _game(); var full := _game()
	g.director.fire(g.shooter, Vector3.ZERO); full.director.fire(full.shooter, Vector3.ZERO)
	g.director.skip(); full.director.skip(); full.director.skip()
	g.director.advance(ShotDirector.SETTLE_TIME)
	t.ok(g.director.phase == ShotDirector.Phase.LANDED, "hết giờ thì xong")
	t.ok(g.director._settler.settled and g.field.heights == full.field.heights, "đất yên hẳn")


func test_predict_leaves_ground(t: Checks) -> void:
	var g := _game()
	var heights := g.field.heights.duplicate()
	var looseness := g.field.looseness.duplicate()
	var flight := g.director.predict(g.shooter, Vector3.ZERO)
	t.ok(flight.points.size() > 10, "có đường bay")
	t.ok(g.field.heights == heights and g.field.looseness == looseness, "đất nguyên")
	t.ok(g.director.phase == ShotDirector.Phase.AIMING and g.shooter.shots == 0, "chưa bắn")


func test_topple_waits_for_settled_ground(t: Checks) -> void:
	var g := _game()
	g.director.fire(g.shooter, Vector3.ZERO)
	g.director.skip()
	_tip_ground(g.field, g.enemy.xz)
	t.ok(g.director.phase == ShotDirector.Phase.SETTLING, "đất còn trượt")
	t.ok(g.enemy.standing and g.director.last_report.hits.is_empty(), "chưa xét đổ")
	g.director.skip()
	t.ok(not g.enemy.standing and g.director.last_report.hits.size() == 1, "yên rồi thì đổ")
	t.ok(g.director.last_report.text() == "Đất sụt, Đỏ 1 đổ!", g.director.last_report.text())


func test_shooter_topples_off_map(t: Checks) -> void:
	var g := _game()
	g.aim.nudge(1, 0, 60)
	g.director.fire(g.shooter, Vector3.ZERO)
	_tip_ground(g.field, g.shooter.xz)
	t.ok(g.shooter.standing, "đá còn bay thì chưa xét")
	g.director.skip()
	t.ok(not g.shooter.standing and g.director.last_report.hits.size() == 1, "máy mình đổ")
	t.ok(g.director.last_report.text() == "Đạn bay ra khỏi bản đồ. Đất sụt, Xanh 1 đổ!", g.director.last_report.text())


## Phát bắn vào sườn đồi, quanh điểm (333, 185).
func _hillside_shot() -> Game:
	var g := _game()
	var best := AimState.new(c)
	var closest := INF
	for i in 101:
		g.aim.nudge(0.01 if i > 0 else -1.0, 0, 4.9 if i == 0 else 0.0)
		var end := g.director.predict(g.shooter, Vector3.ZERO).end_position
		var miss := Vector2(end.x, end.z).distance_to(Vector2(333, 185))
		if miss < closest:
			closest = miss
			best.power = g.aim.power
	g.aim.nudge(best.power - g.aim.power, 0, 0)
	g.director.fire(g.shooter, Vector3.ZERO)
	return g


func test_slide_takes_time_to_watch(t: Checks) -> void:
	var a := _hillside_shot(); var b := _hillside_shot()
	a.director.skip()
	var frames := 0
	while a.director.phase == ShotDirector.Phase.SETTLING:
		a.director.advance(1.0 / 60.0)
		frames += 1
	t.ok(frames >= 30, "đất trượt %d khung hình" % frames)
	t.ok(frames < 360, "tự yên trước hạn 6 giây, %d khung" % frames)
	while b.director.phase != ShotDirector.Phase.LANDED: b.director.skip()
	t.ok(a.field.heights == b.field.heights and a.field.looseness == b.field.looseness, "giống xem nhanh")


func test_slide_pace_ignores_frame_rate(t: Checks) -> void:
	var g := _hillside_shot()
	g.director.skip()
	for i in 24: g.director.advance(1.0 / 240.0)
	t.near(g.director._settler.sweeps, 9.0, 1.0, "0,1 giây được 9 vòng")


## Đất chưa yên mà hết giờ tính thì không ai cho trượt nữa, nên cũng không cần vẽ lại.
func test_ground_is_still_outside_settling_phases(t: Checks) -> void:
	var g := _game()
	g.director.fire(g.shooter, Vector3.ZERO)
	t.ok(g.director.ground_moving(), "đất dưới máy đang trượt")
	while g.director.phase != ShotDirector.Phase.LANDED: g.director.skip()
	g.director._settler.settled = false
	t.ok(not g.director.ground_moving(), "đã rơi xong")
	g.director.skip()
	t.ok(not g.director.ground_moving(), "đang ngắm")


func test_stone_destroys_on_direct_hit(t: Checks) -> void:
	for shell: Shell.Kind in [Shell.Kind.STONE_100, Shell.Kind.STONE_40]:
		var g := _flat(MachineState.Kind.TREBUCHET, shell)
		var enemy := _add_red(g, _landing(g))
		var flight := g.director.predict(g.shooter, Vector3.ZERO)
		t.ok(flight.outcome == FlightResult.Outcome.MACHINE, "đường dự đoán có xét máy")
		var r := _shoot(g)
		t.ok(r.hits == [{"machine": enemy, "damage": 100.0, "cause": ShotReport.Cause.DIRECT, "down": true, "shielded": false}], str(r.hits))
		t.ok(not enemy.standing and enemy.health == 0.0, "máy đổ")
		t.ok(r.text() == "Trúng Đỏ 1, phá hủy!", r.text())
		var end := flight.end_position
		t.ok(g.field.height_at(end.x, end.z) < -1.0, "đá trúng máy vẫn đào hố")


## Máy trúng trực tiếp mà còn đứng thì chỉ bị trừ một lần, không cộng thêm đất đá văng.
func test_direct_hit_gets_no_splash(t: Checks) -> void:
	var g := _flat()
	var enemy := _add_red(g, _landing(g) + Vector2(3, 0))
	enemy.health = 300.0
	g.director.fire(g.shooter, Vector3.ZERO)
	g.director.skip()
	t.ok(enemy.health == 200.0 and g.director.last_report.hits.size() == 1, str(g.director.last_report.hits))


func test_two_bolts_destroy(t: Checks) -> void:
	var g := _flat(MachineState.Kind.BALLISTA, Shell.Kind.BOLT)
	var enemy := _add_red(g, _landing(g))
	var r := _shoot(g)
	t.ok(r.text() == "Trúng Đỏ 1, trừ 50!", r.text())
	t.ok(enemy.standing and enemy.health == 50.0 and not r.hits[0].down, "một mũi chưa đủ")
	g.director.skip()
	r = _shoot(g)
	t.ok(r.text() == "Trúng Đỏ 1, phá hủy!" and not enemy.standing, r.text())


## Đạn không đào hố: đất chỗ rơi nguyên vẹn, vẫn báo chạm và đi đủ các pha.
func test_light_shells_leave_the_ground(t: Checks) -> void:
	for kind: MachineState.Kind in [MachineState.Kind.TREBUCHET, MachineState.Kind.BALLISTA]:
		for hit: bool in [false, true]:
			var g := _flat(kind, Shell.Kind.LIGHT if kind == MachineState.Kind.TREBUCHET else Shell.Kind.BOLT)
			var beside := _add_blue(g, _landing(g) + Vector2(0, 7))
			if hit:
				_add_red(g, _landing(g))
			var radii: Array[float] = []
			g.director.impact.connect(func(radius: float) -> void: radii.append(radius))
			g.director.fire(g.shooter, Vector3.ZERO)
			g.director.skip()
			t.ok(g.director.phase == ShotDirector.Phase.SETTLING and radii == [0.0], "báo chạm, bán kính 0")
			g.director.skip()
			t.ok(g.director.phase == ShotDirector.Phase.LANDED, "rồi xong")
			var changed := 0
			for i in g.field.heights.size():
				var at := Vector2(i % TerrainField.SIZE_X, i / TerrainField.SIZE_X)
				# Đất dưới máy bắn thì lún vì giật.
				if at.distance_to(g.shooter.xz) > 15.0 and (g.field.heights[i] != 0.0 or g.field.looseness[i] != 0.0):
					changed += 1
			t.ok(changed == 0, "%d điểm đất đổi" % changed)
			t.ok(beside.health == 100.0, "không văng")
			t.ok(g.director.last_report.hits.size() == (1 if hit else 0), str(g.director.last_report.hits))


## Đá trúng máy thì nằm xuống đất; đạn nhẹ và mũi tên ở lại chỗ chạm máy, trượt thì nằm trên đất.
func test_where_the_shell_rests(t: Checks) -> void:
	for shell: Shell.Kind in Shell.Kind.values():
		for hit: bool in [true, false]:
			var bolt := shell == Shell.Kind.BOLT
			var g := _flat(MachineState.Kind.BALLISTA if bolt else MachineState.Kind.TREBUCHET, shell)
			if hit:
				_add_red(g, _landing(g))
			g.director.fire(g.shooter, Vector3.ZERO)
			g.director.skip()
			var end := g.director.last_flight.end_position
			t.ok(not hit or end.y > 0.5, "chạm máy ở trên cao: %f" % end.y)
			var stays := hit and shell in [Shell.Kind.LIGHT, Shell.Kind.BOLT]
			for phase: ShotDirector.Phase in [ShotDirector.Phase.SETTLING, ShotDirector.Phase.LANDED]:
				t.ok(g.director.phase == phase, "đúng pha")
				var expected := end if stays else _resting(g)
				t.ok(g.director.stone_position().is_equal_approx(expected), "đạn %d, trúng %s, pha %d" % [shell, hit, phase])
				g.director.skip()


## Bán kính lấy từ hố vừa đào, theo khối lượng của đúng loại đá.
func test_splash_at_seven_metres(t: Checks) -> void:
	for shell: Shell.Kind in [Shell.Kind.STONE_100, Shell.Kind.STONE_40]:
		var g := _flat(MachineState.Kind.TREBUCHET, shell)
		var end := _landing(g)
		var enemy := _add_red(g, end + Vector2(0, 7))
		var friend := _add_blue(g, end - Vector2(0, 7))
		var radii: Array[float] = []
		g.director.impact.connect(func(radius: float) -> void: radii.append(radius))
		g.director.fire(g.shooter, Vector3.ZERO)
		g.director.skip()
		var speed := g.director.last_flight.end_velocity.length()
		var energy := 0.5 * Shell.make(shell, c).mass * speed * speed
		t.near(radii[0], c.crater_radius_ref * pow(energy / c.crater_energy_ref, 1.0 / 3.0), 1e-3, "cỡ hố")
		var amount := DamageRules.splash(7.0, radii[0], c)
		t.ok(amount > 5.0 and amount < 40.0, "có trừ: %f" % amount)
		t.near(enemy.health, 100.0 - amount, 0.01, "máy địch")
		t.near(friend.health, 100.0 - amount, 0.01, "máy phe mình cũng bị")
		t.ok(g.shooter.health == 100.0, "máy ở xa không sao")
		var hits := g.director.last_report.hits
		t.ok(hits.size() == 2 and hits.all(func(h: Dictionary) -> bool:
			return h.cause == ShotReport.Cause.SPLASH and absf(h.damage - amount) < 0.01), str(hits))


func test_friend_in_front_takes_the_hit(t: Checks) -> void:
	var g := _flat()
	g.aim.nudge(0, -15, 0)
	var enemy := _add_red(g, _landing(g))
	t.ok(g.director.predict(g.shooter, Vector3.ZERO).hit_index == 0, "không ai chắn thì trúng máy địch")
	var friend := _add_blue(g, enemy.xz - Vector2(9, 0))
	var r := _shoot(g)
	t.ok(r.hits[0].machine == friend and r.hits[0].cause == ShotReport.Cause.DIRECT, str(r.hits))
	t.ok(not friend.standing and r.text().begins_with("Trúng Xanh 3, phá hủy!"), r.text())
	t.ok(r.hits.all(func(h: Dictionary) -> bool: return h.machine != enemy or h.cause != ShotReport.Cause.DIRECT),
		"máy địch không bị trúng trực tiếp")


## Ballista chúc xuống: mũi tên đi xuyên hộp của chính nó.
func test_shooter_ignores_its_own_box(t: Checks) -> void:
	var g := _flat(MachineState.Kind.BALLISTA, Shell.Kind.BOLT)
	g.aim.nudge(0, -25, 0)
	var enemy := _add_red(g, Vector2(120, 160))
	var origin := g.director.predict(g.shooter, Vector3.ZERO).points
	t.ok(g.shooter.hit_box().first_hit(origin[0], origin[10]) >= 0.0, "đường bay có qua hộp máy bắn")
	var r := _shoot(g)
	t.ok(r.hits.size() == 1 and r.hits[0].machine == enemy, "trúng máy phía trước, không phải mình: %s" % str(r.hits))
	t.ok(g.shooter.health == 100.0, "máy bắn nguyên vẹn")


func test_fallen_machine_is_ignored(t: Checks) -> void:
	var g := _flat()
	var end := _landing(g)
	var fallen := _add_red(g, end)
	var beside := _add_red(g, end + Vector2(0, 5))
	fallen.standing = false
	beside.standing = false
	var r := _shoot(g)
	t.ok(g.director.last_flight.outcome == FlightResult.Outcome.GROUND, "không chắn đạn")
	t.ok(r.hits.is_empty() and fallen.health == 100.0 and beside.health == 100.0, "không bị tính nữa: %s" % str(r.hits))


func test_one_shot_two_machines(t: Checks) -> void:
	var g := _flat()
	var end := _landing(g)
	var first := _add_red(g, end)
	var second := _add_red(g, end + Vector2(0, 7))
	second.health = 5.0
	var r := _shoot(g)
	t.ok(not first.standing and not second.standing, "cùng đổ")
	t.ok(r.hits.size() == 2 and r.hits[0].machine == first and r.hits[1].machine == second, str(r.hits))
	t.ok(r.text() == "Trúng Đỏ 1, phá hủy! Đá văng trúng Đỏ 2, phá hủy!", r.text())


## Bị văng rồi mới đổ vì đất: một mục duy nhất, vẫn giữ số đã trừ.
func test_damaged_then_slides(t: Checks) -> void:
	var g := _flat()
	var enemy := _add_red(g, _landing(g) + Vector2(0, 7))
	g.director.fire(g.shooter, Vector3.ZERO)
	g.director.skip()
	var lost := 100.0 - enemy.health
	t.ok(lost > 5.0 and enemy.standing, "đã bị trừ")
	_tip_ground(g.field, enemy.xz)
	g.director.skip()
	var hits := g.director.last_report.hits
	t.ok(hits.size() == 1 and hits[0].cause == ShotReport.Cause.SLIDE and hits[0].down, str(hits))
	t.near(hits[0].damage, lost, 1e-4, "giữ số đã trừ")
	t.ok(g.director.last_report.text() == "Đất sụt, Đỏ 1 đổ!", g.director.last_report.text())


func test_any_machine_can_topple(t: Checks) -> void:
	var g := _flat()
	var friend := _add_blue(g, Vector2(40, 40))
	var enemy := _add_red(g, Vector2(460, 280))
	g.director.fire(g.shooter, Vector3.ZERO)
	g.director.skip()
	_tip_ground(g.field, friend.xz)
	_tip_ground(g.field, enemy.xz)
	g.director.skip()
	t.ok(not friend.standing and not enemy.standing and g.shooter.standing, "xét mọi máy")
	t.ok(g.director.last_report.hits.size() == 2, str(g.director.last_report.hits))


func test_flight_uses_machine_and_shell(t: Checks) -> void:
	for kind: MachineState.Kind in [MachineState.Kind.TREBUCHET, MachineState.Kind.BALLISTA]:
		var g := _flat(kind)
		g.shooter.aim = AimState.new(c, kind)
		for shell_kind in g.shooter.shells():
			g.aim.shell = shell_kind
			var shell := Shell.make(shell_kind, c)
			var expected := Ballistics.fly(Vector3(100, g.shooter.release_height(), 160),
				g.shooter.fire_direction(g.aim.elevation) * g.shooter.launch_speed(shell), Vector3(3, 0, 2),
				shell.drag_k, g.field.height_at, g.field.bounds(), c)
			var flight := g.director.predict(g.shooter, Vector3(3, 0, 2))
			t.ok(flight.end_position == expected.end_position and flight.points == expected.points, shell.label)


## Dự đoán và đường ngắm chỉ đọc: không máy nào đổi, kể cả thông số ngắm.
func test_predict_changes_no_machine(t: Checks) -> void:
	var g := _flat()
	_add_red(g, _landing(g))
	g.aim.nudge(0, 5, 0.5)
	var changes := [0]
	g.aim.changed.connect(func() -> void: changes[0] += 1)
	var before := g.machines.map(_snapshot)
	var flight := g.director.predict(g.shooter, Vector3.ZERO)
	var preview := g.director.preview(g.shooter)
	t.ok(g.machines.map(_snapshot) == before and changes[0] == 0, "máy nguyên vẹn")
	t.ok(preview == flight.points.slice(0, preview.size()), "đường ngắm trùng đường bay")


func _snapshot(m: MachineState) -> Array:
	return [m.aim, m.aim.power, m.aim.elevation, m.aim.yaw, m.aim.shell, m.facing, m.shim, m.health, m.standing, m.shots]


## Đường ngắm không báo trước là sẽ va vào máy nào.
func test_preview_ignores_machines(t: Checks) -> void:
	var g := _flat()
	var clear := g.director.preview(g.shooter)
	_add_blue(g, Vector2(112, 160))
	t.ok(g.director.preview(g.shooter) == clear, "đường ngắm như cũ")
	var near := _landing(g)
	_add_red(g, near)
	t.ok(g.director.predict(g.shooter, Vector3.ZERO).outcome == FlightResult.Outcome.MACHINE, "dự đoán thì có xét")
	t.ok(g.director.preview(g.shooter) == clear, "vẫn như cũ")


func test_shell_fixed_when_fired(t: Checks) -> void:
	var g := _flat()
	var enemy := _add_red(g, _landing(g))
	g.director.fire(g.shooter, Vector3.ZERO)
	g.aim.shell = Shell.Kind.LIGHT
	g.director.skip()
	t.ok(g.director.last_shell.kind == Shell.Kind.STONE_100 and not enemy.standing, "đổi đạn lúc đang bay không ảnh hưởng")


func test_skip_gives_same_damage(t: Checks) -> void:
	var results := []
	for watch: bool in [true, false]:
		var g := _flat()
		var end := _landing(g)
		_add_red(g, end + Vector2(0, 7))
		_add_red(g, end + Vector2(3, -6))
		g.director.fire(g.shooter, Vector3.ZERO)
		while g.director.phase != ShotDirector.Phase.LANDED:
			if watch:
				g.director.advance(0.016)
			else:
				g.director.skip()
		results.append([g.machines.map(func(m: MachineState) -> Array: return [m.health, m.standing]),
			g.director.last_report.text(), g.field.heights])
		t.ok(g.director.last_report.hits.size() == 2, g.director.last_report.text())
	t.ok(results[0] == results[1], "xem hay bỏ qua đều như nhau")


## Hố cạnh Xanh 1, Xanh 1 xoay hướng ngắm, rồi Đỏ bắn ra ngoài bản đồ: xoay ngắm không làm máy đổ.
func test_aiming_beside_a_crater_topples_nobody(t: Checks) -> void:
	var field := BattleMap.build(c)
	var machines := BattleMap.machines(field, c)
	var blue := machines[0]
	field.dig_crater(blue.xz + Vector2(0, 8.5), 190000.0, c)
	var settler := SoilSettler.new(field, c)
	settler.begin()
	t.ok(settler.finish(5000.0) and not blue.check_topple(), "đất yên, Xanh 1 còn đứng")
	blue.aim.nudge(0, 0, -44)
	var director := ShotDirector.new(field, c, machines)
	var red := machines[5]
	red.aim.nudge(1, 25, -60)
	director.fire(red, Vector3.ZERO)
	while director.phase != ShotDirector.Phase.LANDED: director.skip()
	t.ok(blue.standing and blue.health == c.health_max, "%s còn đứng" % blue.label())
	t.ok(director.last_report.text() == "Đạn bay ra khỏi bản đồ", director.last_report.text())
