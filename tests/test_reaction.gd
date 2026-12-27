extends RefCounted
## Né và dựng khiên khi đạn đang bay: xét va chạm theo từng bước 1/120 giây với máy đang di chuyển.

const RED := MachineState.Side.RED
const STEP := 1.0 / 120.0

var c := Tuning.new()


class Game:
	var field := TerrainField.new()
	var machines: Array[MachineState] = []
	var director: ShotDirector
	var shooter: MachineState
	var target: MachineState


## Đất phẳng; `at` là chỗ máy Đỏ, và Xanh đã ngắm cho đá trúng giữa máy đó.
func _game(kind := MachineState.Kind.TREBUCHET, distance := 260.0) -> Game:
	var g := Game.new()
	g.field.set_bedrock(12.0)
	g.shooter = MachineState.new(Vector2(80, 160), 0.0, g.field, c, kind)
	g.target = MachineState.new(Vector2(80 + distance, 160), 180.0, g.field, c, MachineState.Kind.TREBUCHET, RED, 1)
	g.machines = [g.shooter, g.target]
	g.director = ShotDirector.new(g.field, c, g.machines)
	g.director.rules = DriveRules.new(g.field, g.machines, [], c)
	if kind == MachineState.Kind.BALLISTA:
		g.shooter.aim.nudge(1.0, 0, 0)
	g.shooter.aim.nudge(-1.0, 0, 0)
	for i in 1000:
		var end := g.director.predict(g.shooter, Vector3.ZERO)
		if end.outcome == FlightResult.Outcome.MACHINE and end.end_position.x > g.target.xz.x - 3.0:
			break
		g.shooter.aim.nudge(0.002, 0, 0)
	return g


## Chạy tới lúc chạm. `react` nhận số bước đã bay, trước mỗi bước.
func _run(g: Game, react: Callable, delta := STEP) -> ShotReport:
	g.director.advance(ShotDirector.RELEASE_TIME)
	var tick := 0
	while g.director.phase == ShotDirector.Phase.FLYING:
		react.call(tick)
		g.director.advance(delta)
		tick += 1
	return g.director.last_report


func test_untouched_shot_is_identical(t: Checks) -> void:
	var g := _game()
	var plain := g.director.predict(g.shooter, Vector3.ZERO)
	g.director.fire(g.shooter, Vector3.ZERO)
	t.ok(g.director.reaction.threatened == ([g.target] as Array[MachineState]), "máy bị nhắm được báo động")
	_run(g, func(_tick: int) -> void: pass)
	var flown := g.director.last_flight
	t.ok(flown.points == plain.points and flown.end_velocity == plain.end_velocity and flown.time == plain.time, "trùng khít")
	t.ok(not g.target.standing, "trúng thì hạ")


## Đứng né mà không nhúc nhích thì cũng phải ra đúng kết quả cũ.
func test_live_check_matches_the_precomputed_one(t: Checks) -> void:
	var g := _game()
	var plain := g.director.predict(g.shooter, Vector3.ZERO)
	g.director.fire(g.shooter, Vector3.ZERO)
	# Bấm né sát lúc chạm: kíp chưa kịp vào chỗ nên máy chưa đi.
	var last := int(plain.time / STEP) - 60
	_run(g, func(tick: int) -> void: if tick == last: g.director.reaction.steer(Vector2.DOWN))
	var flown := g.director.last_flight
	t.ok(flown.outcome == FlightResult.Outcome.MACHINE and flown.hit_index == 0, "vẫn trúng")
	t.ok(flown.end_position.distance_to(plain.end_position) < 1e-3 and absf(flown.time - plain.time) < 1e-4, "cùng chỗ, cùng lúc")
	t.ok(flown.end_velocity.is_equal_approx(plain.end_velocity), "cùng tốc độ")


func test_dodge_escapes_the_direct_hit(t: Checks) -> void:
	var g := _game()
	g.director.fire(g.shooter, Vector3.ZERO)
	var report := _run(g, func(_tick: int) -> void: g.director.reaction.steer(Vector2.DOWN))
	t.near(g.target.xz.y - 160.0, 5.0, 0.3, "kéo được")
	t.ok(g.target.standing, "thoát cú trúng")
	t.ok(g.target.health > 65.0 and g.target.health < 88.0, "vẫn dính đất đá văng: %.0f" % g.target.health)
	t.ok(report.text().contains("né"), report.text())


func test_dodge_takes_time_and_has_an_end(t: Checks) -> void:
	var g := _game()
	g.director.fire(g.shooter, Vector3.ZERO)
	var seen := [0.0]
	_run(g, func(tick: int) -> void:
		g.director.reaction.steer(Vector2.DOWN)
		if tick == int(1.45 / STEP): seen[0] = g.target.xz.y)
	t.near(seen[0], 160.0, 1e-4, "1,5 giây đầu còn vào vị trí")
	t.ok(g.target.xz.y <= 165.01, "không quá 5 m")


## Né về phía viên đá sắp rơi thì vẫn trúng.
func test_dodging_into_the_stone(t: Checks) -> void:
	var g := _game()
	g.target.move_to(Vector2(340, 165.5))
	g.director.fire(g.shooter, Vector3.ZERO)
	t.ok(g.director.last_flight.outcome == FlightResult.Outcome.GROUND, "phát này vốn trượt")
	var report := _run(g, func(_tick: int) -> void: g.director.reaction.steer(Vector2.UP))
	t.ok(not g.target.standing and report.hits[0].cause == ShotReport.Cause.DIRECT, "né nhầm hướng thì trúng: %s" % report.text())
	t.ok(report.hits.filter(func(hit: Dictionary) -> bool: return hit.machine == g.target).size() == 1, "chỉ trừ một lần")


func test_shield_halves_and_breaks(t: Checks) -> void:
	var g := _game()
	g.director.fire(g.shooter, Vector3.ZERO)
	var report := _run(g, func(tick: int) -> void: if tick == 5: g.director.reaction.raise_shield())
	t.near(g.target.health, 50.0, 0.01, "đá trừ một nửa")
	t.ok(not g.target.shield_left and report.text().contains("Khiên"), report.text())
	g = _game()
	g.director.fire(g.shooter, Vector3.ZERO)
	var late := int(g.director.last_flight.time / STEP) - 100
	_run(g, func(tick: int) -> void: if tick == late: g.director.reaction.raise_shield())
	t.ok(not g.target.standing, "dựng chưa xong thì không đỡ được")


func test_shield_survives_a_miss(t: Checks) -> void:
	var g := _game()
	g.target.move_to(Vector2(340, 172))
	g.director.fire(g.shooter, Vector3.ZERO)
	_run(g, func(tick: int) -> void: if tick == 5: g.director.reaction.raise_shield())
	t.ok(g.target.shield_left, "không bị trúng thì khiên còn")


func test_one_reaction_only(t: Checks) -> void:
	var g := _game()
	g.director.fire(g.shooter, Vector3.ZERO)
	g.director.advance(ShotDirector.RELEASE_TIME)
	var reaction := g.director.reaction
	t.ok(reaction.raise_shield() and not reaction.steer(Vector2.DOWN) and not reaction.raise_shield(), "đã dựng khiên thì không né")


func test_who_may_dodge(t: Checks) -> void:
	var g := _game()
	g.target.health = 39.0
	g.director.fire(g.shooter, Vector3.ZERO)
	t.ok(not g.director.reaction.can_dodge(g.target) and g.director.reaction.can_shield(g.target), "gãy bánh thì chỉ còn khiên")
	g = _game()
	g.target.tired_until = 3
	g.director.round_number = 3
	g.director.fire(g.shooter, Vector3.ZERO)
	t.ok(not g.director.reaction.can_dodge(g.target), "còn mệt")
	g = _game()
	g.director.round_number = 4
	g.target.tired_until = 3
	g.director.fire(g.shooter, Vector3.ZERO)
	t.ok(g.director.reaction.can_dodge(g.target), "hết mệt")
	_run(g, func(_tick: int) -> void: g.director.reaction.steer(Vector2.DOWN))
	t.ok(g.target.tired_until == 6, "né ở vòng 4 thì mệt tới hết vòng 6: %d" % g.target.tired_until)
	g = _game()
	g.director.round_number = c.showdown_round
	g.director.fire(g.shooter, Vector3.ZERO)
	t.ok(not g.director.reaction.can_dodge(g.target), "quyết chiến thì không né")


func test_far_machines_get_no_alarm(t: Checks) -> void:
	var g := _game()
	g.target.move_to(Vector2(340, 190))
	g.director.fire(g.shooter, Vector3.ZERO)
	t.ok(g.director.reaction.threatened.is_empty() and not g.director.reaction.pending(), "rơi xa thì không ai phải phản ứng")


## Khung hình dài ngắn khác nhau, cùng lệnh ở cùng bước, thì cùng kết quả.
func test_frame_length_does_not_matter(t: Checks) -> void:
	var ends: Array = []
	for frame: int in [1, 4, 10]:
		var g := _game()
		g.director.fire(g.shooter, Vector3.ZERO)
		_run(g, func(tick: int) -> void: if tick * frame >= 40: g.director.reaction.steer(Vector2.DOWN), STEP * frame)
		ends.append([g.target.xz, g.target.health, g.director.last_flight.end_position])
	t.ok(ends[0] == ends[1] and ends[1] == ends[2], "%s" % [ends])


## Bấm xem nhanh thì phần né vẫn chạy đủ bước, như khi xem hết.
func test_skip_plays_the_reaction(t: Checks) -> void:
	var ends: Array = []
	for skipping: bool in [false, true]:
		var g := _game()
		g.director.fire(g.shooter, Vector3.ZERO)
		g.director.reaction.pilot = func(reaction: Reaction) -> void: reaction.steer(Vector2.DOWN)
		if skipping:
			g.director.skip()
		else:
			_run(g, func(_tick: int) -> void: pass)
		ends.append([g.target.xz, g.target.health])
	t.ok(ends[0] == ends[1] and ends[0][0].y > 164.0, "%s" % [ends])


func test_bolt_can_be_dodged_or_blocked(t: Checks) -> void:
	var g := _game(MachineState.Kind.BALLISTA, 180.0)
	g.director.fire(g.shooter, Vector3.ZERO)
	_run(g, func(tick: int) -> void: if tick == 0: g.director.reaction.raise_shield())
	t.near(g.target.health, 75.0, 0.01, "mũi tên qua khiên trừ 25")


## Người bắn không được bấm nhanh cướp lượt né; máy tính thì tự né trong lúc xem nhanh.
func test_skip_waits_for_the_defender(t: Checks) -> void:
	var flow := MatchFlow.new(c)
	flow.start(5)
	var shooter := flow.state.selected
	var target := flow.machine(RED, 4)
	MatchPlayer.new(flow, 1)._aim(shooter, target.xz, Shell.Kind.STONE_100)
	flow.fire()
	t.ok(flow.director.reaction.pending(), "Đỏ còn né được")
	t.ok(not flow.skip() and flow.director.phase == ShotDirector.Phase.RELEASING, "không xem nhanh được")
	flow.computer[RED] = true
	t.ok(flow.skip() and flow.director.phase == ShotDirector.Phase.SETTLING, "phe máy thì xem nhanh được")
