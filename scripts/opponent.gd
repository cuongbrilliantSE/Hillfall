class_name Opponent
extends RefCounted
## Đối thủ do máy điều khiển, chơi một phe theo đúng luật của người chơi: kéo một máy, căn, bắn, né hoặc dựng khiên.
## Căn bằng cách thử như người chơi rồi cộng sai số, sai số giảm dần khi bắn lại mục tiêu đứng yên. Không vẽ gì.
## Mỗi khung hình gọi advance(); phép đo gọi play_turn() để làm trọn một lượt.

enum Level { EASY, MEDIUM, HARD }
enum Stage { MOVE, HAUL, SHOT, SEARCH, SWING, DONE }

const LEVEL_NAMES: Array[String] = ["Dễ", "Vừa", "Khó"]
## Theo thứ tự của Level. Phát đầu vào một mục tiêu lệch chừng này mét; mỗi phát sau giữ lại một phần sai số.
const FIRST_ERROR: Array[Vector2] = [Vector2(20, 34), Vector2(9, 18), Vector2(5, 11)]
const ERROR_KEPT: Array[Vector2] = [Vector2(0.5, 0.8), Vector2(0.2, 0.4), Vector2(0.15, 0.3)]
## Sai số không bao giờ nhỏ hơn mức này: tay người cũng không căn tuyệt đối.
const LEAST_ERROR: Array[float] = [3.0, 1.5, 0.5]
## Đạn bay chừng này giây mới kịp phản ứng; có lúc không để ý; đoán chỗ rơi lệch chừng này mét.
const DELAY: Array[Vector2] = [Vector2(1.5, 3.0), Vector2(0.6, 1.6), Vector2(0.2, 0.7)]
const DOZE: Array[float] = [0.6, 0.35, 0.05]
const EYE: Array[float] = [7.0, 4.0, 2.0]
## Khả năng nhớ đổi chỗ sau khi bị bắn gần.
const EVADE: Array[float] = [0.2, 0.4, 0.7]
const BOLD := 0.25

const TREBUCHET_ELEVATIONS: Array[float] = [40.0, 45.0, 50.0, 55.0]
const BALLISTA_ELEVATIONS: Array[float] = [15.0, 20.0, 25.0, 30.0]
## Xa hơn mức này thì phải bắn ở góc xa nhất.
const FAR := 380.0
## Ước lượng tầm xa nhất của từng loại đạn, để khỏi căn thử vô ích.
const RANGE: Dictionary[Shell.Kind, float] = {
	Shell.Kind.STONE_100: 465.0, Shell.Kind.STONE_40: 480.0, Shell.Kind.LIGHT: 360.0, Shell.Kind.BOLT: 372.0,
	Shell.Kind.STONE_200: 330.0}
const REACH := 6.0
## Màn chắn để dành cho đá trừ từ mức này, hoặc khi thành còn dưới chừng này phần; mức Dễ thì thấy đá là căng.
const HEAVY_CASTLE_DAMAGE := 60.0
const CASTLE_WORRY := 0.5
## Đoán đá rơi trong tầm này quanh thành thì mới căng.
const CASTLE_NEAR := 18.0
const POWER_STEP := 0.01
const YAW_STEP := 0.1
const SEARCH_STEPS: Array[float] = [0.1, 0.05, 0.02, POWER_STEP]
## Căn thử tối đa mấy cách bắn trong một lượt.
const MAX_TRIES := 8
## Mỗi mét mục tiêu hoặc máy bắn dời đi làm sai số tăng chừng này mét.
const MOVE_ERROR: Array[Vector2] = [Vector2(0.5, 1.0), Vector2(0.15, 0.4), Vector2(0.08, 0.25)]
## Phá được cả thành đáng bằng hạ mấy máy.
const CASTLE_WORTH := 2.0
## Máy địch đã bắn trúng thành mình thì đáng hạ hơn chừng này lần.
const COUNTER_FIRE := 2.0
## Đạn rơi gần máy mình trong tầm này là bị bắn gần.
const SHAKEN := 16.0
## Pháo công thành là trebuchet số 2, kéo tới chỗ này (phía Xanh) thì Đá 200 với tới thành địch.
const SIEGE_NUMBER := 2
const SIEGE_SPOT := Vector2(176, 197)
const SIEGE_CELL := 4.0
const SIEGE_ATTEMPTS := 40
## Đổi chỗ thì đi chừng này mét.
const EVADE_METRES := Vector2(12, 20)
## Lúc chơi: kéo máy không quá chừng này giây, xoay máy vào hướng bắn, rồi đợi một nhịp.
const HAUL_SECONDS := 3.2
const SWING_SECONDS := 1.0
const PAUSE_SECONDS := 0.3
const THINK_MS := 3.0

var side: MachineState.Side
var level: Level

var _flow: MatchFlow
var _c: Tuning
var _rng := RandomNumberGenerator.new()
## Chỉ để dò điểm rơi: không máy, không thành, bước tính thô hơn cho nhanh.
var _guide: ShotDirector
## Mục tiêu (MachineState hoặc CastleState) → {"error", "at": chỗ của nó lúc bắn, "from": máy bắn đứng đâu}.
var _memory: Dictionary[RefCounted, Dictionary] = {}
var _last_target: RefCounted
## Máy của mình vừa bị bắn gần.
var _shaken: Array[MachineState] = []
## Các máy địch đã bắn trúng thành mình.
var _besiegers: Array[MachineState] = []

var _stage := Stage.MOVE
var _turn := -1
var _path := PackedVector2Array()
var _hauled: MachineState
var _haul_rate := 1.0
var _ways: Array[Vector2] = []
var _best_spot := Vector2.INF
var _best_score := -INF
var _plans: Array[Dictionary] = []
var _tries := 0
var _shot := {}
## Đường đi công thành: lưới dựng dần từng hàng, mỗi trận một lần.
var _grid: AStarGrid2D
var _grid_row := 0
var _swing := 0.0
var _from := Vector3.ZERO

var _watch_ticks := 0
var _reply := {}


func _init(flow: MatchFlow, own_side: MachineState.Side, how_good: Level, seed_value: int, c: Tuning) -> void:
	_flow = flow
	side = own_side
	level = how_good
	_c = c
	_rng.seed = seed_value * 2 + own_side
	var coarse: Tuning = c.duplicate()
	coarse.time_step = 1.0 / 30.0
	_guide = ShotDirector.new(flow.field, coarse, [])
	flow.director.fired.connect(_on_fired)
	flow.director.impact.connect(_on_impact)


## Tới lượt phe này và chưa bắn.
func busy() -> bool:
	return _flow.state.side == side and _flow.can_act()


## Máy đang được kéo trong lượt này, null nếu đang làm việc khác.
func hauling() -> MachineState:
	return _hauled if _stage == Stage.HAUL and busy() else null


## Một khung hình lúc chơi.
func advance(delta: float) -> void:
	if not busy():
		return
	_start_turn()
	match _stage:
		Stage.HAUL:
			_haul(delta * _haul_rate)
		Stage.SWING:
			_swing_aim(delta)
		_:
			var until := Time.get_ticks_usec() + int(THINK_MS * 1000.0)
			while _stage in [Stage.MOVE, Stage.SHOT, Stage.SEARCH] and Time.get_ticks_usec() < until:
				_think()


## Làm trọn lượt ngay lập tức, tới lúc đạn rời máy.
func play_turn() -> void:
	while busy():
		_start_turn()
		match _stage:
			Stage.HAUL:
				_haul(0.1)
			Stage.SWING:
				_swing_aim(INF)
			_:
				_think()


func _start_turn() -> void:
	var turn := _flow.state.round_number
	if turn == _turn:
		return
	_turn = turn
	_stage = Stage.MOVE
	_hauled = null
	_path.clear()
	_ways.clear()
	_best_spot = Vector2.INF
	_best_score = -INF
	_plans.clear()
	_tries = 0


## Một mẩu suy nghĩ, chừng một phần nghìn giây.
func _think() -> void:
	match _stage:
		Stage.MOVE:
			_think_move()
		Stage.SHOT:
			_think_shot()
		Stage.SEARCH:
			_search()


# ---- Kéo máy ----

func _think_move() -> void:
	if _hauled == null:
		_hauled = _pick_mover()
		if _hauled == null:
			_stage = Stage.SHOT
			return
		if not _goes_to_siege(_hauled):
			for i in 8:
				_ways.append(Vector2.from_angle(TAU * i / 8.0 + _rng.randf_range(-0.3, 0.3)))
	if _goes_to_siege(_hauled):
		if not _build_grid():
			return
		_path = _siege_path(_hauled)
	elif not _ways.is_empty():
		_try_way(_ways.pop_back())
		return
	elif _best_spot != Vector2.INF:
		_path = PackedVector2Array([_best_spot])
	if _path.is_empty() or not _flow.select(_hauled):
		_stage = Stage.SHOT
		return
	var length := 0.0
	var at := _hauled.xz
	for point in _path:
		length += at.distance_to(point)
		at = point
	length = minf(length, _flow.drive_left() / _c.drive_trail)
	_haul_rate = maxf(1.0, length / _c.drive_speed / HAUL_SECONDS)
	_stage = Stage.HAUL


## Máy sẽ được kéo trong lượt này: máy vừa bị bắn gần thì đổi chỗ, không thì đưa pháo công thành lên.
func _pick_mover() -> MachineState:
	var shaken := _shaken.filter(func(machine: MachineState) -> bool: return machine.standing)
	_shaken.clear()
	# Máy bị thương quý hơn vì chỉ cần thêm một phát.
	shaken.sort_custom(func(a: MachineState, b: MachineState) -> bool: return a.health < b.health)
	# Tới quyết chiến thì liều: đứng lại bắn trả cho sát chứ ít đổi chỗ.
	var wary := EVADE[level] * (BOLD if _flow.state.showdown() else 1.0)
	if not shaken.is_empty() and _rng.randf() < wary:
		return shaken[0]
	var siege := _flow.machine(side, SIEGE_NUMBER)
	return siege if _goes_to_siege(siege) else null


func _goes_to_siege(machine: MachineState) -> bool:
	return machine.number == SIEGE_NUMBER and machine.kind == MachineState.Kind.TREBUCHET and machine.standing \
		and not machine.is_hurt() and machine.xz.distance_to(_siege_spot()) > SIEGE_CELL * 1.5


func _siege_spot() -> Vector2:
	return SIEGE_SPOT if side == MachineState.Side.BLUE else BattleMap.mirror(SIEGE_SPOT)


## Thử đi thẳng về một hướng xem tới đâu; chỗ xa chỗ cũ và phẳng thì tốt.
func _try_way(way: Vector2) -> void:
	var machine := _hauled
	var from := machine.xz
	var shim := machine.shim
	var far := _rng.randf_range(EVADE_METRES.x, EVADE_METRES.y)
	var went := _flow.rules.move(machine, way, far, _flow.rules.metres_of(machine)).x
	var end := machine.xz
	var slope := machine.gradient_at(end).length()
	machine.move_to(from)
	machine.shim = shim
	var score := went - slope * 60.0 + _rng.randf_range(0.0, 3.0)
	if went > 5.0 and score > _best_score:
		_best_score = score
		_best_spot = end


## Dựng thêm một hàng của lưới tìm đường. Trả true khi đã xong.
func _build_grid() -> bool:
	if _grid == null:
		_grid = AStarGrid2D.new()
		_grid.region = Rect2i(0, 0, int(TerrainField.SIZE_X / SIEGE_CELL), int(TerrainField.SIZE_Z / SIEGE_CELL))
		_grid.cell_size = Vector2(SIEGE_CELL, SIEGE_CELL)
		_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_grid.update()
		_grid_row = 0
	if _grid_row >= _grid.region.size.y:
		return true
	for x in _grid.region.size.x:
		var at := Vector2(x, _grid_row) * SIEGE_CELL
		# Máy khác còn dời chỗ được nên không tính là vật chắn của lưới.
		if not _flow.rules.passable(_hauled, at):
			_grid.set_point_solid(Vector2i(x, _grid_row))
		else:
			_grid.set_point_weight_scale(Vector2i(x, _grid_row), _flow.rules.cost_at(at, Vector2.ZERO) / _c.drive_trail)
	_grid_row += 1
	return false


func _siege_path(machine: MachineState) -> PackedVector2Array:
	# Lưới không kể các máy khác và bỏ sót vật chắn nhỏ: đi thử, vướng ở đâu thì đóng ô đó rồi tìm lại.
	var closed: Array[Vector2i] = []
	var path := PackedVector2Array()
	for attempt in SIEGE_ATTEMPTS:
		# Ô đầu là chỗ đang đứng.
		path = _grid.get_point_path(_open_cell(machine.xz), _open_cell(_siege_spot()), true).slice(1)
		var bad := _first_blocked(machine, path)
		if bad < 0:
			break
		closed.append(Vector2i((path[bad] / SIEGE_CELL).round()))
		_grid.set_point_solid(closed[-1])
		path = PackedVector2Array()
	# Máy khác có thể dời đi, nên lượt sau xét lại các ô vừa đóng.
	for cell in closed:
		_grid.set_point_solid(cell, false)
	return path


## Chặng đầu tiên của đường mà máy không đi thẳng qua được, -1 nếu thông.
func _first_blocked(machine: MachineState, path: PackedVector2Array) -> int:
	var at := machine.xz
	for i in path.size():
		var steps := ceili(at.distance_to(path[i]) / DriveRules.STEP)
		for step in range(1, steps + 1):
			if not _flow.rules.can_stand(machine, at.lerp(path[i], float(step) / steps)):
				return i
		at = path[i]
	return -1


## Ô đi được gần `at` nhất.
func _open_cell(at: Vector2) -> Vector2i:
	var middle := Vector2i((at / SIEGE_CELL).round())
	for ring in 4:
		for z in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				var cell := middle + Vector2i(x, z)
				if maxi(absi(x), absi(z)) == ring and _grid.is_in_boundsv(cell) and not _grid.is_point_solid(cell):
					return cell
	return middle


func _haul(delta: float) -> void:
	while not _path.is_empty() and _hauled.xz.distance_to(_path[0]) < 0.6:
		_path.remove_at(0)
	if _path.is_empty():
		_stage = Stage.SHOT
		return
	var gap := _path[0] - _hauled.xz
	var before := _hauled.xz
	if not _flow.drive(gap.normalized(), minf(delta, gap.length() / _c.drive_speed)) or before.distance_to(_hauled.xz) < 0.001:
		# Hết quãng, hoặc có hố mới chắn lối: lượt sau dò lại đường.
		if _flow.drive_left() > 1.0:
			_grid = null
		_stage = Stage.SHOT


# ---- Chọn mục tiêu và căn ----

func _think_shot() -> void:
	if _plans.is_empty():
		if _tries > 0:
			_give_up()
			return
		_plans = _rank_shots()
		if _plans.is_empty():
			_give_up()
			return
	if _tries >= MAX_TRIES:
		_give_up()
		return
	_tries += 1
	_begin_search(_plans.pop_front())


## Không với tới ai: bắn bằng thông số đang có.
func _give_up() -> void:
	_shot = {}
	_flow.fire()
	_stage = Stage.DONE


## Mọi cách bắn đáng thử, lợi nhất đứng trước.
func _rank_shots() -> Array[Dictionary]:
	var plans: Array[Dictionary] = []
	var foes: Array[MachineState] = _flow.state.machines.filter(
		func(machine: MachineState) -> bool: return machine.side != side and machine.standing)
	var castle := _flow.state.castle_of(_flow.defender())
	for shooter in _flow.state.machines:
		if shooter.side != side or not shooter.standing:
			continue
		for target in foes:
			var far := shooter.xz.distance_to(target.xz)
			var shell := Shell.Kind.BOLT
			if shooter.kind == MachineState.Kind.TREBUCHET:
				shell = Shell.Kind.STONE_40 if far > 440.0 or _rng.randf() < 0.25 else Shell.Kind.STONE_100
			if far < RANGE[shell]:
				plans.append({"shooter": shooter, "target": target, "shell": shell, "worth": _worth_of(target, shooter, shell)})
		if shooter.kind != MachineState.Kind.TREBUCHET or castle == null:
			continue
		for shell: Shell.Kind in [Shell.Kind.STONE_200, Shell.Kind.STONE_100]:
			if shooter.xz.distance_to(castle.xz) - 10.0 < RANGE[shell]:
				plans.append({"shooter": shooter, "target": castle, "shell": shell, "worth": _worth_of_castle(castle, shooter, shell)})
				break
	plans.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.worth > b.worth)
	return plans


## Phần của một máy địch mong hạ được bằng phát này.
func _worth_of(target: MachineState, shooter: MachineState, shell: Shell.Kind) -> float:
	var error := _expected_error(target, shooter)
	var hit := clampf(5.0 / error, 0.1, 1.0)
	var harm := 0.5 if shell == Shell.Kind.BOLT else 1.0
	# Máy đã bị thương thì đáng dứt điểm hơn.
	var worth := hit * harm * (1.6 - target.health / _c.health_max)
	# Kíp còn mệt hoặc gãy bánh thì không né được; hết khiên thì không đỡ được.
	if _flow.state.round_number <= target.tired_until or target.is_hurt():
		worth *= 1.4
	if not target.shield_left:
		worth *= 1.15
	if target in _besiegers:
		worth *= COUNTER_FIRE
	elif _threatens_castle(target):
		worth *= 1.5
	if _flow.state.in_smoke(target.xz):
		worth *= 0.4
	if target == _last_target:
		worth *= 1.25
	return worth * _rng.randf_range(0.8, 1.25)


func _worth_of_castle(castle: CastleState, shooter: MachineState, shell: Shell.Kind) -> float:
	var damage := _castle_damage(shell)
	var hit := clampf(13.0 / _expected_error(castle, shooter), 0.1, 1.0)
	# Sắp sập thì càng đáng.
	var worth := hit * damage / _c.castle_health * CASTLE_WORTH
	if castle.health <= damage:
		worth = hit * CASTLE_WORTH
	return worth * _rng.randf_range(0.8, 1.25)


func _castle_damage(shell: Shell.Kind) -> float:
	return Shell.make(shell, _c).castle_damage * (_c.showdown_castle if _flow.state.showdown() else 1.0)


## Trebuchet địch đã tới tầm bắn Đá 200 vào thành mình.
func _threatens_castle(machine: MachineState) -> bool:
	var own := _flow.state.castle_of(side)
	return own != null and machine.kind == MachineState.Kind.TREBUCHET and machine.xz.distance_to(own.xz) < RANGE[Shell.Kind.STONE_200] + 40.0


## Sai số trung bình nếu bắn mục tiêu này lúc này.
func _expected_error(target: RefCounted, shooter: MachineState) -> float:
	return _error(target, shooter, func(from: Vector2) -> float: return (from.x + from.y) * 0.5)


func _next_error(target: RefCounted, shooter: MachineState) -> float:
	return _error(target, shooter, func(from: Vector2) -> float: return _rng.randf_range(from.x, from.y))


## Phát trước giúp phát này sát hơn; mục tiêu hoặc máy bắn dời đi bao nhiêu thì mất đi một phần bấy nhiêu.
## Máy khác bắn thì phải căn lại từ đầu.
func _error(target: RefCounted, shooter: MachineState, draw: Callable) -> float:
	var first: float = draw.call(FIRST_ERROR[level])
	if not _memory.has(target) or _memory[target].shooter != shooter:
		return first
	var known: Dictionary = _memory[target]
	var moved: float = known.at.distance_to(target.xz) + known.from.distance_to(shooter.xz)
	return clampf(known.error * draw.call(ERROR_KEPT[level]) + moved * draw.call(MOVE_ERROR[level]), LEAST_ERROR[level], first)


func _begin_search(plan: Dictionary) -> void:
	var shooter: MachineState = plan.shooter
	_shot = plan
	_shot.error = _next_error(plan.target, shooter)
	_shot.at = plan.target.xz + Vector2.from_angle(_rng.randf_range(-PI, PI)) * _shot.error
	var elevations := BALLISTA_ELEVATIONS if shooter.kind == MachineState.Kind.BALLISTA else TREBUCHET_ELEVATIONS
	_shot.elevation = elevations[_rng.randi_range(0, 3)]
	var far: float = shooter.xz.distance_to(_shot.at)
	if far > FAR or (plan.shell == Shell.Kind.STONE_200 and far > 250.0):
		_shot.elevation = 45.0
	elif shooter.kind == MachineState.Kind.BALLISTA and far > 280.0:
		_shot.elevation = 30.0
	_shot.best = Vector2(0.5, wrapf(rad_to_deg((_shot.at - shooter.xz).angle()) - shooter.facing, -180.0, 180.0))
	# Căn thử trên một bản riêng, để màn hình không thấy từng lần thử.
	_shot.trial = AimState.new(_c, shooter.kind)
	_shot.trial.pick_shell(plan.shell)
	_shot.round = 0
	_shot.i = -5
	_shot.start = _shot.best
	_shot.closest = INF
	_stage = Stage.SEARCH


## Một lần căn thử. Lực dò thưa rồi dày dần; hướng sửa theo chỗ rơi vừa thấy.
func _search() -> void:
	var shooter: MachineState = _shot.shooter
	var last: bool = _shot.round >= SEARCH_STEPS.size()
	if last:
		_set_trial(_shot.best.x, _shot.best.y)
	else:
		_set_trial(_shot.start.x + SEARCH_STEPS[_shot.round] * _shot.i, _shot.start.y)
	var end := _landing(shooter)
	var gap := end.distance_to(_shot.at)
	if last:
		if gap > REACH:
			_stage = Stage.SHOT
			return
		_memory[_shot.target] = {"error": _shot.error, "at": _shot.target.xz, "from": shooter.xz, "shooter": shooter}
		_last_target = _shot.target
		# Giờ mới chọn máy, để màn hình không nhảy qua từng máy còn đang cân nhắc.
		_flow.select(shooter)
		_from = Vector3(shooter.aim.power, shooter.aim.elevation, shooter.aim.yaw)
		shooter.aim.pick_shell(_shot.shell)
		_swing = 0.0
		_stage = Stage.SWING
		return
	if gap < _shot.closest:
		_shot.closest = gap
		var drift: float = (end - shooter.xz).angle_to(_shot.at - shooter.xz)
		_shot.best = Vector2(_shot.trial.power, _shot.start.y + rad_to_deg(drift))
	_shot.i += 1
	if _shot.i > (5 if _shot.round == 0 else 2):
		_shot.round += 1
		_shot.i = -2
		_shot.start = _shot.best
		_shot.closest = INF


func _set_trial(power: float, yaw: float) -> void:
	var trial: AimState = _shot.trial
	trial.nudge(snappedf(power, POWER_STEP) - trial.power, _shot.elevation - trial.elevation, snappedf(yaw, YAW_STEP) - trial.yaw)


func _landing(shooter: MachineState) -> Vector2:
	var kept := shooter.aim
	shooter.aim = _shot.trial
	var end := _guide.predict(shooter, _flow.state.wind.current).end_position
	shooter.aim = kept
	return Vector2(end.x, end.z)


## Xoay máy dần vào thông số đã căn rồi bắn.
func _swing_aim(delta: float) -> void:
	_swing += delta
	var part := smoothstep(0.0, SWING_SECONDS, _swing)
	var trial: AimState = _shot.trial
	var wanted := _from.lerp(Vector3(trial.power, trial.elevation, trial.yaw), part) if part < 1.0 \
		else Vector3(trial.power, trial.elevation, trial.yaw)
	var aim: AimState = _shot.shooter.aim
	aim.nudge(wanted.x - aim.power, wanted.y - aim.elevation, wanted.z - aim.yaw)
	if _swing >= SWING_SECONDS + PAUSE_SECONDS:
		_stage = Stage.DONE
		_flow.fire()


# ---- Bị bắn ----

func _on_fired() -> void:
	if _flow.state.side == side:
		return
	_watch_ticks = 0
	_reply = {}
	_flow.director.reaction.pilot = react


func _on_impact(_radius: float) -> void:
	var report := _flow.director.last_report
	var end := _flow.director.last_flight.end_position
	if _flow.state.side == side or report.out_of_map:
		return
	if report.tired != null and report.tired not in _besiegers:
		_besiegers.append(report.tired)
	for machine in _flow.state.machines:
		if machine.side == side and machine.standing and machine.xz.distance_to(Vector2(end.x, end.z)) < SHAKEN \
				and machine not in _shaken:
			_shaken.append(machine)


## Gọi ở mỗi bước 1/120 giây khi đạn đang bay tới.
func react(reaction: Reaction) -> void:
	if _watch_ticks == 0:
		_reply = _plan_reply(reaction)
	_watch_ticks += 1
	if _reply.is_empty() or _watch_ticks * _c.time_step < _reply.delay:
		return
	if reaction.kind == Reaction.Kind.NONE:
		if _reply.machine == null:
			reaction.pick_castle()
		else:
			reaction.pick(_reply.machine)
		if _reply.shield:
			reaction.raise_shield()
	if not _reply.shield:
		reaction.steer(_reply.way)


## Đoán chỗ rơi như người chơi nhìn viên đá, rồi chọn né hướng nào hay dựng khiên. Rỗng là đứng yên.
func _plan_reply(reaction: Reaction) -> Dictionary:
	if not reaction.pending() or _rng.randf() < DOZE[level]:
		return {}
	var flight := _flow.director.last_flight
	var guess := Vector2(flight.end_position.x, flight.end_position.z) \
		+ Vector2.from_angle(_rng.randf_range(-PI, PI)) * _rng.randf_range(0.0, EYE[level])
	var machine: MachineState = null
	for each in reaction.threatened:
		if (reaction.can_dodge(each) or reaction.can_shield(each)) \
				and (machine == null or each.xz.distance_to(guess) < machine.xz.distance_to(guess)):
			machine = each
	if _wants_screen(reaction, guess, machine):
		return {"machine": null, "delay": _rng.randf_range(DELAY[level].x, DELAY[level].y), "shield": true, "way": Vector2.ZERO}
	if machine == null or machine.xz.distance_to(guess) > 10.0:
		return {}
	var delay := _rng.randf_range(DELAY[level].x, DELAY[level].y)
	var reply := {"machine": machine, "delay": delay, "shield": true, "way": Vector2.ZERO}
	var metres := minf((flight.time - delay - _c.dodge_ready) * _c.dodge_speed, _c.dodge_metres)
	var best := 0.3
	if reaction.can_dodge(machine):
		for i in 8:
			var way := Vector2.from_angle(TAU * i / 8.0)
			var end := machine.xz + way * metres
			if metres <= 0.0 or not _flow.rules.can_stand(machine, end) or not _flow.rules.can_stand(machine, machine.xz + way * metres * 0.5):
				continue
			# Khoảng hở giữa hộp máy và chỗ đoán là đạn rơi.
			var off := (guess - end).rotated(-deg_to_rad(machine.facing))
			var clear := maxf(absf(off.x) - 4.0, absf(off.y) - 1.9) + _rng.randf_range(0.0, 0.3)
			if clear > best:
				best = clear
				reply.way = way
	var dodges: bool = reply.way != Vector2.ZERO
	if dodges and not (reaction.can_shield(machine) and _rng.randf() < 0.25):
		reply.shield = false
	elif not reaction.can_shield(machine):
		return {}
	return reply


## Có nên dùng một tấm màn chắn cho phát này không, thay vì lo cho `machine`.
func _wants_screen(reaction: Reaction, guess: Vector2, machine: MachineState) -> bool:
	if not reaction.can_screen():
		return false
	var far := reaction.castle.xz.distance_to(guess)
	if far > CASTLE_NEAR or (machine != null and machine.xz.distance_to(guess) < minf(far, 10.0)):
		return false
	return level == Level.EASY or _castle_damage(_flow.director.last_shell.kind) >= HEAVY_CASTLE_DAMAGE \
		or reaction.castle.part() <= CASTLE_WORRY
