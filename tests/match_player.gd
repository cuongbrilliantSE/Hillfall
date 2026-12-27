class_name MatchPlayer
## Người chơi giả cho kiểm thử và phép đo. Chỉ làm những việc người chơi làm được: chọn máy,
## chọn đạn, căn, bắn, kê lại, kết thúc lượt. Mọi lựa chọn lấy từ một số gốc.

const TREBUCHET_ELEVATIONS: Array[float] = [40.0, 45.0, 50.0, 55.0]
const BALLISTA_ELEVATIONS: Array[float] = [15.0, 20.0, 25.0, 30.0]
## Phát đầu vào một mục tiêu lệch chừng này mét, mỗi phát sau giữ lại một phần sai số.
const FIRST_ERROR := Vector2(25.0, 35.0)
const ERROR_KEPT := Vector2(0.35, 0.5)
## Khả năng bắn tiếp bằng máy, đạn và mục tiêu của lượt trước.
const STAY_CHANCE := 0.75
## Nghiêng quá mức này thì kê lại trước khi bắn.
const LEVEL_DEG := 2.5
## Căn mà điểm rơi vẫn cách chỗ muốn quá mức này thì coi là ngoài tầm.
const REACH := 6.0
## Nấc nhỏ nhất của thanh lực và của hướng khi kéo chuột.
const POWER_STEP := 0.01
const YAW_STEP := 0.1

var _flow: MatchFlow
var _rng := RandomNumberGenerator.new()
## Chỉ để dò điểm rơi, bước tính thô hơn cho nhanh.
var _guide: ShotDirector
## Sai số của phát gần nhất vào từng mục tiêu.
var _errors: Dictionary[MachineState, float] = {}
## Máy bắn, mục tiêu, đạn của lượt trước, theo phe.
var _last: Array[Dictionary] = [{}, {}]


func _init(flow: MatchFlow, seed_value: int) -> void:
	_flow = flow
	_rng.seed = seed_value
	var coarse := Tuning.new()
	coarse.time_step = 1.0 / 30.0
	_guide = ShotDirector.new(flow.field, coarse, flow.state.machines)


## Làm việc của lượt này: kê lại hoặc bắn. Trả true nếu đã bắn.
func act() -> bool:
	for plan in _plans():
		var shooter: MachineState = plan.shooter
		_flow.select(shooter)
		if maxf(absf(shooter.tilt_forward_deg()), absf(shooter.tilt_side_deg())) > LEVEL_DEG:
			_flow.level()
			if _flow.state.acted:
				return false
		var target: MachineState = plan.target
		var error := _rng.randf_range(FIRST_ERROR.x, FIRST_ERROR.y)
		if _errors.has(target):
			error = _errors[target] * _rng.randf_range(ERROR_KEPT.x, ERROR_KEPT.y)
		var at := target.xz + Vector2.from_angle(_rng.randf_range(-PI, PI)) * error
		if _aim(shooter, at, plan.shell) > REACH:
			continue
		_errors[target] = error
		_last[_flow.state.side] = plan
		return _flow.fire()
	# Không với tới ai thì vẫn bắn bằng thông số đang có.
	return _flow.fire()


## Bấm xem nhanh tới khi đất yên.
func skip_to_rest() -> void:
	while not _flow.at_rest():
		_flow.director.skip()


func end_turn() -> void:
	# Đợi qua khoảng bỏ qua Enter ở đầu lượt.
	_flow.advance(MatchFlow.TURN_GUARD_SECONDS)
	_flow.end_turn()


## Các cách bắn đáng thử, theo thứ tự: cách của lượt trước, rồi mọi cặp máy theo thứ tự ngẫu nhiên.
func _plans() -> Array[Dictionary]:
	var plans: Array[Dictionary] = []
	for shooter in _flow.state.machines:
		if shooter.side != _flow.state.side or not shooter.standing:
			continue
		for target in _flow.state.machines:
			if target.side != shooter.side and target.standing:
				plans.append({"shooter": shooter, "target": target, "shell": _pick_shell(shooter)})
	# Array.shuffle dùng bộ ngẫu nhiên chung nên không lặp lại được.
	for i in range(plans.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var kept := plans[i]
		plans[i] = plans[j]
		plans[j] = kept
	var last := _last[_flow.state.side]
	if not last.is_empty() and last.shooter.standing and last.target.standing and _rng.randf() < STAY_CHANCE:
		plans.push_front(last)
	# Mục tiêu trong khói khó nhắm nên để sau cùng.
	var clear := plans.filter(func(plan: Dictionary) -> bool: return not _flow.state.in_smoke(plan.target.xz))
	var hidden := plans.filter(func(plan: Dictionary) -> bool: return _flow.state.in_smoke(plan.target.xz))
	return clear + hidden


func _pick_shell(shooter: MachineState) -> Shell.Kind:
	var kinds := shooter.shells()
	if kinds.size() == 1:
		return kinds[0]
	return kinds[_rng.rand_weighted(PackedFloat32Array([0.55, 0.3, 0.15]))]


## Căn cho đạn rơi gần `at` nhất, có tính gió. Trả khoảng cách còn lại.
func _aim(shooter: MachineState, at: Vector2, shell: Shell.Kind) -> float:
	var aim := shooter.aim
	aim.pick_shell(shell)
	var ballista := shooter.kind == MachineState.Kind.BALLISTA
	var elevations := BALLISTA_ELEVATIONS if ballista else TREBUCHET_ELEVATIONS
	var elevation := elevations[_rng.randi_range(0, elevations.size() - 1)]
	var yaw := wrapf(rad_to_deg((at - shooter.xz).angle()) - shooter.facing, -180.0, 180.0)
	var best := Vector2(0.5, yaw)
	# Dò lực thưa rồi dày dần; giữa các lần, sửa hướng theo chỗ rơi vừa thấy.
	for step: float in [0.1, 0.05, 0.02, POWER_STEP]:
		var from := best
		var closest := INF
		var count := 5 if step == 0.1 else 2
		for i in range(-count, count + 1):
			_set_aim(aim, from.x + step * i, elevation, from.y)
			var end := _landing(shooter)
			if end.distance_to(at) < closest:
				closest = end.distance_to(at)
				var drift := (end - shooter.xz).angle_to(at - shooter.xz)
				best = Vector2(aim.power, from.y + rad_to_deg(drift))
	_set_aim(aim, best.x, elevation, best.y)
	return _landing(shooter).distance_to(at)


func _set_aim(aim: AimState, power: float, elevation: float, yaw: float) -> void:
	aim.nudge(snappedf(power, POWER_STEP) - aim.power, elevation - aim.elevation, snappedf(yaw, YAW_STEP) - aim.yaw)


func _landing(shooter: MachineState) -> Vector2:
	var end := _guide.predict(shooter, _flow.state.wind.current).end_position
	return Vector2(end.x, end.z)
