extends RefCounted
## Từ chỗ đặt ban đầu, mỗi máy Xanh phải bắn tới được máy Đỏ. Phe Đỏ đối xứng nên không xét.

const NEAR := 6.0
const POWER_STEPS := 25
const TREBUCHET_ELEVATIONS: Array[float] = [35.0, 45.0, 55.0, 65.0]
const BALLISTA_ELEVATIONS: Array[float] = [15.0, 20.0, 25.0, 30.0]


func test_blue_1(t: Checks) -> void:
	_check_reach(t, 0)


func test_blue_2(t: Checks) -> void:
	_check_reach(t, 1)


func test_blue_3(t: Checks) -> void:
	_check_reach(t, 2)


func test_blue_4(t: Checks) -> void:
	_check_reach(t, 3)


func test_blue_5(t: Checks) -> void:
	_check_reach(t, 4)


func _check_reach(t: Checks, index: int) -> void:
	var c := Tuning.new()
	c.time_step = 1.0 / 40.0
	var f := BattleMap.build(c)
	var machines := BattleMap.machines(f, c)
	var own := machines[index]
	var reached := PackedStringArray()
	for enemy in machines:
		if enemy.side != own.side and _can_hit(own, enemy.xz, f, c):
			reached.append(enemy.label())
			if reached.size() == 2:
				break
	t.ok(reached.size() >= 2, "%s chỉ tới được %s" % [own.label(), reached])


## Lặng gió, có lực và góc nâng nào đưa đạn rơi cách `target` dưới NEAR mét không.
func _can_hit(own: MachineState, target: Vector2, f: TerrainField, c: Tuning) -> bool:
	var yaw := wrapf(rad_to_deg((target - own.xz).angle()) - own.facing, -180.0, 180.0)
	if absf(yaw) > c.yaw_limit:
		return false
	own.aim.yaw = yaw
	var shell := Shell.make(own.shells()[0], c)
	var origin := Vector3(own.xz.x, f.height_at(own.xz.x, own.xz.y) + own.release_height(), own.xz.y)
	var elevations := BALLISTA_ELEVATIONS if own.kind == MachineState.Kind.BALLISTA \
		else TREBUCHET_ELEVATIONS
	for elevation in elevations:
		for step in POWER_STEPS + 1:
			own.aim.power = float(step) / POWER_STEPS
			var velocity := own.fire_direction(elevation) * own.launch_speed(shell)
			var flight := Ballistics.fly(origin, velocity, Vector3.ZERO, shell.drag_k,
				f.height_at, f.bounds(), c)
			if flight.outcome == FlightResult.Outcome.GROUND \
					and Vector2(flight.end_position.x, flight.end_position.z).distance_to(target) < NEAR:
				return true
	return false
