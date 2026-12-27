class_name ShotDirector
extends RefCounted
## Các pha của một phát bắn. Đường bay được tính trọn khi bắn, sau đó chỉ chiếu lại.
## Đất và thế đứng của các máy đổi theo từng pha: chạm thì trừ độ bền, đất yên thì xét đổ.

signal fired
## Đạn chạm đất hoặc chạm máy, hố vừa đào xong; đạn không đào hố thì bán kính là 0.
## Đạn bay ra ngoài bản đồ thì không phát.
signal impact(radius: float)
## Phát bắn đã xong: đất yên và đã biết máy nào đổ.
signal landed
signal ready_again

enum Phase { AIMING, RELEASING, FLYING, SETTLING, LANDED }

const RELEASE_TIME := 1.2
const SETTLE_TIME := 6.0
const LANDED_TIME := 2.0
## Phần thời gian mỗi khung hình dành cho đất trượt.
const SETTLE_BUDGET_MS := 4.0
## Nhịp đất trượt theo giờ trong game, để người chơi kịp thấy.
const SETTLE_SWEEPS_PER_SECOND := 90.0
## Trần thời gian khi phải cho đất yên ngay.
const FINISH_MS := 2000.0
const PREVIEW_PART := 0.15

var phase := Phase.AIMING
var last_flight: FlightResult
var last_report: ShotReport
## Loại đạn của phát gần nhất; đổi đạn lúc đang bay không ảnh hưởng.
var last_shell: Shell

## Luật di chuyển, để bên bị bắn né được; null thì không ai né.
var rules: DriveRules
## Thành của hai phe; trống thì đạn không gặp thành nào.
var castles: Array[CastleState] = []
## Vòng đang đánh, để biết kíp nào còn mệt và đã tới quyết chiến chưa.
var round_number := 1
## Phản ứng của bên bị bắn trong phát này; null nếu chưa bắn phát nào.
var reaction: Reaction

var _field: TerrainField
var _c: Tuning
var _machines: Array[MachineState]
var _settler: SoilSettler
## Máy mà phát này trúng trực tiếp, null nếu không có.
var _struck: MachineState
var _struck_castle: CastleState
var _elapsed := 0.0
## Các máy chắn được đạn của phát này, và máy sẽ trúng nếu không ai phản ứng.
var _in_way: Array[MachineState] = []
var _doomed: MachineState
## Số bước bay đã xét. Có máy né thì đường bay tính lại không kể máy đó, và mỗi bước xét riêng nó.
var _tick := 0
var _launch: Callable
var _shooter: MachineState
var _watched: MachineState
## Phần vòng trượt còn lẻ, để dành cho khung hình sau.
var _sweeps_due := 0.0


func _init(field: TerrainField, c: Tuning, machines: Array[MachineState]) -> void:
	_field = field
	_c = c
	_machines = machines
	_settler = SoilSettler.new(field, c)


## Chỉ đúng trong các pha còn cho đất trượt.
func ground_moving() -> bool:
	return phase in [Phase.RELEASING, Phase.FLYING, Phase.SETTLING] and not _settler.settled


## Bắn bằng thông số ngắm và loại đạn của chính máy đó.
func fire(shooter: MachineState, wind: Vector3) -> bool:
	if phase != Phase.AIMING or not shooter.standing:
		return false
	last_shell = Shell.make(shooter.aim.shell, _c)
	_shooter = shooter
	_in_way = _targets(shooter)
	_launch = _launcher(shooter, last_shell, wind)
	last_flight = _launch.call(_boxes(_in_way))
	last_report = ShotReport.make(shooter, _machines, last_flight, castles)
	_read_hit(_in_way)
	_doomed = _struck
	_tick = 0
	_watched = null
	reaction = Reaction.new(rules, _in_danger(shooter), round_number, _c, _castle_in_danger(shooter))
	shooter.aim.remember()
	# Máy giật sau khi đã tính đường bay; đất dưới máy sụt trong lúc đá còn bay.
	shooter.recoil(shooter.aim.power)
	_settler.begin()
	_enter(Phase.RELEASING)
	fired.emit()
	return true


## Đường bay nếu bắn lúc này, có xét va vào máy. Không đổi đất, máy hay pha.
func predict(shooter: MachineState, wind: Vector3) -> FlightResult:
	return _fly(shooter, Shell.make(shooter.aim.shell, _c), wind, _boxes(_targets(shooter)))


## Phần đầu của đường bay dự kiến, chưa tính gió và không xét va vào máy.
func preview(shooter: MachineState) -> PackedVector3Array:
	var points := _fly(shooter, Shell.make(shooter.aim.shell, _c), Vector3.ZERO, []).points
	return points.slice(0, maxi(2, int(points.size() * PREVIEW_PART)))


func advance(delta: float) -> void:
	if phase == Phase.AIMING:
		return
	_elapsed += delta
	match phase:
		Phase.RELEASING:
			_settle(delta)
		Phase.FLYING:
			_settle(delta)
			_play_flight()
		Phase.SETTLING:
			if _elapsed >= SETTLE_TIME:
				_finish_settling()
				_land()
			elif _settle(delta):
				_land()
			return
	if _elapsed >= _phase_time():
		_next_phase()


## Đang vung hoặc đang bay thì nhảy tới lúc chạm đất; đang trượt thì cho yên; đã xong thì ngắm lại.
func skip() -> void:
	match phase:
		Phase.RELEASING, Phase.FLYING:
			phase = Phase.FLYING
			_elapsed = INF
			_play_flight()
			_hit()
		Phase.SETTLING:
			_finish_settling()
			_land()
		Phase.LANDED:
			_next_phase()


func phase_progress() -> float:
	if phase == Phase.AIMING:
		return 0.0
	return clampf(_elapsed / maxf(_phase_time(), 0.0001), 0.0, 1.0)


## Chỗ của viên đạn trong một phát bắn; đang ngắm thì chưa có đạn.
func stone_position() -> Vector3:
	match phase:
		Phase.RELEASING:
			# Máy đã lún vì giật, đá vẫn ở đúng đầu đường bay.
			return last_flight.points[0]
		Phase.FLYING:
			var points := last_flight.points
			var at := _elapsed / _c.time_step
			var i := int(at)
			if i >= points.size() - 1:
				return last_flight.end_position
			return points[i].lerp(points[i + 1], at - i)
		Phase.SETTLING, Phase.LANDED:
			var end := last_flight.end_position
			# Đạn không đào hố thì dừng ở chỗ chạm máy.
			if last_report.out_of_map or _struck_castle != null or (_struck != null and not last_shell.digs):
				return end
			# Đá nằm trên đất hiện tại, không treo trên miệng hố.
			return Vector3(end.x, _field.height_at(end.x, end.z), end.z)
	return Vector3.ZERO


## Hướng bay của viên đạn lúc này; đã rơi thì là hướng lúc chạm.
func stone_direction() -> Vector3:
	var points := last_flight.points
	var i := int(_elapsed / _c.time_step)
	if phase == Phase.FLYING and i < points.size() - 1:
		return points[i].direction_to(points[i + 1])
	return last_flight.end_velocity.normalized()


## Các máy chắn được đạn của `shooter`: mọi máy còn đứng trừ chính nó.
func _targets(shooter: MachineState) -> Array[MachineState]:
	return _machines.filter(func(machine: MachineState) -> bool: return machine != shooter and machine.standing)


func _boxes(machines: Array[MachineState]) -> Array[HitBox]:
	var boxes: Array[HitBox] = []
	for machine in machines:
		boxes.append(machine.hit_box())
	for castle in castles:
		boxes.append_array(castle.hit_boxes())
	return boxes


func _fly(shooter: MachineState, shell: Shell, wind: Vector3, boxes: Array[HitBox]) -> FlightResult:
	return _launcher(shooter, shell, wind).call(boxes)


## Hàm bay lại đúng phát này với các hộp khác, kể cả khi máy bắn đã giật và đất dưới nó đã lún.
func _launcher(shooter: MachineState, shell: Shell, wind: Vector3) -> Callable:
	var xz := shooter.xz
	var origin := Vector3(xz.x, _field.height_at(xz.x, xz.y) + shooter.release_height(), xz.y)
	var velocity := shooter.fire_direction(shooter.aim.elevation) * shooter.launch_speed(shell)
	return func(boxes: Array[HitBox]) -> FlightResult:
		return Ballistics.fly(origin, velocity, wind, shell.drag_k, _field.height_at, _field.bounds(), _c, boxes)


## Các máy địch ở gần chỗ đạn sẽ rơi, gần nhất đứng trước.
func _in_danger(shooter: MachineState) -> Array[MachineState]:
	var found: Array[MachineState] = []
	if rules == null or last_report.out_of_map:
		return found
	var end := Vector2(last_flight.end_position.x, last_flight.end_position.z)
	for machine in _in_way:
		if machine.side != shooter.side and machine.xz.distance_to(end) <= _c.alarm_radius:
			found.append(machine)
	found.sort_custom(func(a: MachineState, b: MachineState) -> bool: return a.xz.distance_to(end) < b.xz.distance_to(end))
	return found


## Thành địch ở gần chỗ đạn sẽ rơi; đạn không hại được thành thì khỏi báo.
func _castle_in_danger(shooter: MachineState) -> CastleState:
	if rules == null or last_report.out_of_map or last_shell.castle_damage <= 0.0:
		return null
	var end := Vector2(last_flight.end_position.x, last_flight.end_position.z)
	for castle in castles:
		if castle.side != shooter.side and castle.xz.distance_to(end) <= _c.castle_alarm_radius:
			return castle
	return null


## Cho bên bị bắn phản ứng tới đúng chỗ đạn đang bay, mỗi lần một bước 1/120 giây.
func _play_flight() -> void:
	if not reaction.any_threat():
		return
	while _tick * _c.time_step < last_flight.time and (_tick + 1) * _c.time_step <= _elapsed + 1e-6 \
			or (_elapsed >= last_flight.time and _tick * _c.time_step < last_flight.time):
		reaction.tick(_c.time_step)
		if reaction.kind == Reaction.Kind.DODGE:
			if _watched == null:
				_watch(reaction.machine)
			var struck := Ballistics.strike(last_flight, _tick, _watched.hit_box(), _in_way.find(_watched), _c)
			if struck != null:
				last_flight = struck
				_struck = _watched
				_struck_castle = null
				return
		_tick += 1


## Từ đây `machine` có thể rời chỗ: bỏ nó khỏi đường bay đã tính, rồi xét riêng theo từng bước.
func _watch(machine: MachineState) -> void:
	_watched = machine
	var others := _in_way.filter(func(other: MachineState) -> bool: return other != machine)
	last_flight = _launch.call(_boxes(others))
	_read_hit(others)
	if _struck != null:
		last_flight.hit_index = _in_way.find(_struck)


## Thành mà `flight` đâm vào, null nếu không; `flight` lấy từ predict() của máy đang bắn.
func castle_hit_by(flight: FlightResult) -> CastleState:
	return _castle_at(flight.hit_index, _machines.filter(func(machine: MachineState) -> bool: return machine.standing).size() - 1)


## Các hộp xếp máy trước, rồi mỗi thành hai hộp.
func _castle_at(index: int, machine_count: int) -> CastleState:
	return castles[(index - machine_count) / 2] if index >= machine_count else null


func _read_hit(targets: Array[MachineState]) -> void:
	var index := last_flight.hit_index
	_struck = targets[index] if index >= 0 and index < targets.size() else null
	_struck_castle = _castle_at(index, targets.size())


## Đất dưới máy bắn phải yên hẳn trước khi đào hố, để xem hay bỏ qua đều ra một kết quả.
func _hit() -> void:
	_finish_settling()
	if _watched != null:
		last_report = ShotReport.make(_shooter, _machines, last_flight, castles)
		if _doomed == _watched and _struck != _doomed:
			last_report.dodged = _doomed
	if last_report.out_of_map:
		_land()
		return
	var end := last_flight.end_position
	var at := Vector2(end.x, end.z)
	var radius := 0.0
	if _struck_castle != null:
		_damage_castle()
	elif last_shell.digs:
		var energy := 0.5 * last_shell.mass * last_flight.end_velocity.length_squared()
		radius = _field.dig_crater(at, energy, _c)
		_settler.begin()
	_damage_machines(at, radius)
	_enter(Phase.SETTLING)
	impact.emit(radius)


## Đá vỡ trên tường thành, không đào hố.
func _damage_castle() -> void:
	last_report.castle = _struck_castle
	last_report.castle_damage = last_shell.castle_damage * (_c.showdown_castle if round_number >= _c.showdown_round else 1.0)
	if last_report.castle_damage <= 0.0:
		return
	if reaction.screens(_struck_castle):
		last_report.castle_damage *= _c.castle_screen_share
		last_report.screened = true
		_struck_castle.screens_left -= 1
	_struck_castle.take_damage(last_report.castle_damage)
	if _struck_castle.side != _shooter.side:
		_tire_siege_crew()


## Kíp vừa phá thành thì mệt, không né được phát đáp trả kế tiếp. Đỏ đi sau nên phát đó thuộc vòng sau.
func _tire_siege_crew() -> void:
	var reply_round := round_number + (1 if _shooter.side == MachineState.Side.RED else 0)
	_shooter.tired_until = maxi(_shooter.tired_until, reply_round)
	last_report.tired = _shooter


## Máy trúng trực tiếp trước, rồi các máy bị đất đá văng quanh hố.
func _damage_machines(at: Vector2, crater_radius: float) -> void:
	if _struck != null:
		var shielded := reaction.shields(_struck)
		_damage(_struck, last_shell.direct_damage * (_c.shield_share if shielded else 1.0), ShotReport.Cause.DIRECT, shielded)
		if shielded:
			_struck.shield_left = false
	for machine in _machines:
		if machine != _struck:
			_damage(machine, DamageRules.splash(machine.xz.distance_to(at), crater_radius, _c),
				ShotReport.Cause.SPLASH)


func _damage(machine: MachineState, amount: float, cause: ShotReport.Cause, shielded := false) -> void:
	if amount <= 0.0 or not machine.standing:
		return
	var before := machine.health
	machine.take_damage(amount)
	last_report.add_hit(machine, before - machine.health, cause, shielded)


## Cho đất trượt thêm đúng phần của `delta` giây. Trả true khi đã yên.
func _settle(delta: float) -> bool:
	_sweeps_due += delta * SETTLE_SWEEPS_PER_SECOND
	var whole := int(_sweeps_due)
	_sweeps_due -= whole
	# Hết ngân sách thì bỏ phần dư, không dồn nợ sang khung hình sau.
	return _settler.step(SETTLE_BUDGET_MS, whole) if whole > 0 else _settler.settled


func _finish_settling() -> void:
	if not _settler.finish(FINISH_MS):
		push_warning("Đất chưa yên sau %d ms" % int(FINISH_MS))


## Đất đã yên: giờ mới xét máy nào đổ.
func _land() -> void:
	for machine in _machines:
		# Máy đã bị phá lúc chạm thì đổ vì đạn, không phải vì đất.
		if machine.standing and machine.check_topple():
			last_report.add_slide(machine)
	_enter(Phase.LANDED)
	landed.emit()


func _phase_time() -> float:
	match phase:
		Phase.RELEASING:
			return RELEASE_TIME
		Phase.FLYING:
			return last_flight.time
		Phase.SETTLING:
			return SETTLE_TIME
		Phase.LANDED:
			return LANDED_TIME
	return 0.0


## Chuyển pha khi hết giờ; pha SETTLING tự chuyển trong advance và skip.
func _next_phase() -> void:
	match phase:
		Phase.RELEASING:
			_enter(Phase.FLYING)
		Phase.FLYING:
			_hit()
		Phase.LANDED:
			_enter(Phase.AIMING)
			ready_again.emit()


func _enter(next: Phase) -> void:
	phase = next
	_elapsed = 0.0
