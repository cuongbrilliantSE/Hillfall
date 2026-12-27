class_name CrewView
extends Node3D
## Kíp ba người của một trebuchet: hai người kéo tời và một người nạp đá.
## Mọi việc lúc lên đạn đi theo Machine.reload_progress(), nên bị giục thì người cũng nhanh theo.
## Chỉ để xem: không chắn đạn, không ai chết, không ghi vào dữ liệu trận.

enum Mode { WAIT, STEP_BACK, READY, RELOAD, HAUL, FLEE }

## Ai làm gì, theo thứ tự trong people(): kéo tời trái, kéo tời phải (như Machine.wheels()), nạp đá.
const LOADER := 2
## Vòng quanh máy mà máy quay kiểu gì cũng không quệt tới, và đống đá nằm hẳn bên ngoài.
const RING := 5.95
const RING_BACK := 6.6
## Chỗ chờ: góc quanh máy tính từ đuôi máy, độ, dương là bên phải máy. Người nạp ở giữa đống đá và
## người kéo tời bên trái, ngoài đường quét của dây văng.
const HOMES: Array[float] = [-38.0, 38.0, -22.0]
## Chỗ đứng kéo tời và chỗ đứng đặt đá, theo máy (ra trước, sang phải).
const WINCH := Vector2(-4.85, 2.56)
const LOADING := Vector2(-5.3, 0.0)
## Đứng nhặt cách viên đá chừng này về phía máy.
const PICK_GAP := 0.52
const PILE_CLEAR := 1.9
## Máy quay làm chỗ chờ lệch quá mức này thì đi tới chỗ mới.
const DRIFT := 1.1

const WALK_SPEED := 1.35
const HASTE_SPEED := 1.9
const RUN_SPEED := 4.6
const RUN_STEP := 1.2
const CARRY_STEP := 0.5
## Sau khi thả đá, nhìn theo bao lâu rồi mới về chỗ.
const WATCH_TIME := 2.6
const BLEND_TIME := 0.3
## Phần của một vòng lên đạn ứng với BLEND_TIME, để bị giục thì vẫn kịp.
const BLEND_SHARE := 0.05

## Các mốc của reload_progress(). Kéo tời, kéo túi, đặt đá, đẩy đá theo TrebuchetShape.
const AT_WINCH := 0.10
const LEAVE_WINCH := 0.63
## Người nạp tới đống đá.
const AT_PILE := 0.12
const PICK := 0.17
const LIFTED := 0.27
const AT_TROUGH := 0.50
const LEAVE_TROUGH := 0.82

## Bàn tay bám nan ở bán kính này, từ góc GRIP_FROM kéo xuống GRIP_SPAN rồi với lên nan kế; độ.
const GRIP_RADIUS := 0.9
const GRIP_FROM := 151.0
const GRIP_SPAN := 58.0
const SPOKE_SHIFT := 0.12
## Trên đất dốc, trục tời và đuôi máng cao hay thấp hơn chỗ đứng so với đất phẳng; người với cao
## hoặc cúi thấp theo, và đứng sát vào hơn.
const HUB_HIGH := 1.35
const TAIL := Vector3(-4.6, 0.86, 0)
const LOADER_IN := 0.05

## Kéo máy: người 0 và 1 đẩy phía sau, người 2 kéo dây phía trước. Cách mép máy chừng này, và lệch nhau sang
## hai bên chừng này; dây dài chừng này, mét.
const PUSH_GAP := 0.45
const PUSH_SIDE := 0.8
const ROPE_LENGTH := 3.4
## Nửa thân máy theo chiều dọc và chiều ngang.
const HALF := Vector2(4.1, 2.5)
## Tính lại đường đi mỗi chừng này giây; ngừng kéo chừng này giây thì về chỗ.
const HAUL_PLAN := 0.45
const HAUL_REST := 0.3
const DUCK_REACH := 25.0
const DUCK_TIME := 1.7
const FLEE_REACH := 25.5
const FLEE_SPREAD := 13.0
const SIT_TIME := 1.1
const EDGE := 3.0
## Xa hơn mức này thì hiện bản nhẹ và chỉ tạo dáng mỗi FAR_FRAMES khung một lần.
const FAR := 140.0
const FAR_FRAMES := 4

const HUB_FEET: Array[Vector2] = [Vector2(-0.16, 0.16), Vector2(0.16, -0.26)]
const PICK_FEET: Array[Vector2] = [Vector2(-0.19, -0.10), Vector2(0.19, 0.06)]
const LOAD_FEET: Array[Vector2] = [Vector2(-0.14, 0.14), Vector2(0.15, -0.20)]
const WIDE_TURN: Array[float] = [-0.4, 0.4]

const SQUAT := {"hip": Vector3(0, 0.50, -0.26), "neck": Vector3(0, 0.86, 0.12), "nod": 0.05, "knees": 0.45}
const HUG := {"hip": Vector3(0, 0.90, -0.03), "neck": Vector3(0, 1.435, -0.05), "nod": 0.12}
const LEAN_IN := {"hip": Vector3(0, 0.85, -0.14), "neck": Vector3(0, 1.24, 0.24), "nod": 0.1, "knees": 0.2}
const SHOVE := {"hip": Vector3(0, 0.84, 0.0), "neck": Vector3(0, 1.21, 0.42), "nod": -0.25, "knees": 0.2}
const SIT := {"hip": Vector3(0, 0.17, -0.2), "neck": Vector3(0, 0.66, 0.0), "nod": 0.42, "knees": 0.3,
	"hands": [Vector3(-0.13, 0.47, 0.24), Vector3(0.13, 0.47, 0.24)]}
const SIT_FEET: Array[Vector2] = [Vector2(-0.13, 0.30), Vector2(0.13, 0.25)]
const CROUCH := {"hip": Vector3(0, 0.58, -0.16), "neck": Vector3(0, 0.98, 0.16), "nod": 0.55, "knees": 0.35,
	"hands": [Vector3(-0.10, 1.22, 0.20), Vector3(0.10, 1.22, 0.20)]}


class Member:
	var view := PersonView.new()
	var steps: Footsteps
	## Nhịp chân mỗi giây của đoạn đang đi, và còn đợi bao lâu mới đi.
	var pace := 1.0
	var wait := 0.0
	## Các đoạn đi trong một vòng lên đạn: [Footsteps, từ mốc, tới mốc].
	var legs: Array[Array] = []
	var pose := {}
	## Dáng lúc chuyển việc, tan dần; và còn lại mấy phần.
	var old_pose := {}
	var old_share := 0.0
	## Lệch nhịp với người khác.
	var rhythm := 0.0
	var sat := 0.0


var _machine: Machine
var _field: TerrainField
var _members: Array[Member] = []
var _views: Array[PersonView] = []
var _mode := Mode.WAIT
var _clock := 0.0
## Giây kể từ lúc đá rời máy.
var _since := 0.0
var _progress := 1.0
var _duck := 0.0
var _smokes: Array[Dictionary] = []
var _smoke_radius := 0.0
var _far := false
## Khung hình và số giây chưa tính khi ở xa.
var _skipped := 0
var _owed := 0.0
## Hướng máy đang ngắm trên mặt bàn, và phép đổi từ tọa độ bàn sang hệ của người đang tạo dáng.
var _ahead := Vector2.RIGHT
## Máy đang được kéo đi với vận tốc này, m/s; và còn bao lâu thì coi là đã dừng, tính lại đường.
var _hauling := Vector2.ZERO
var _haul_left := 0.0
var _plan_left := 0.0
var _rope := RopeView.new()
## Đang giữ tấm khiên ở chỗ này thay vì kéo máy; INF là không.
var _brace_at := Vector2.INF
var _inverse := Transform3D.IDENTITY


## Đưa ba người ra chỗ chờ. `machine` phải đã đặt trên `field`.
func setup(machine: Machine, field: TerrainField) -> void:
	_machine = machine
	_field = field
	_look_at_machine()
	add_child(_rope)
	# Lệch nhịp giữa các máy, để sáu kíp không cử động giống hệt nhau.
	var odd := fposmod(machine.position.x * 0.37 + machine.position.z * 0.73, 10.0)
	for i in 3:
		var member := Member.new()
		member.rhythm = odd + i * 2.7
		member.steps = Footsteps.standing(field, _home(i), _facing())
		add_child(member.view)
		member.view.setup(i, machine.side)
		_members.append(member)
		_views.append(member.view)
	step(0.0)


func people() -> Array[PersonView]:
	return _views


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var far := camera != null and camera.global_position.distance_to(_machine.position) > FAR
	if far != _far:
		_far = far
		for person in _views:
			person.set_far(far)
	_owed += delta
	_skipped += 1
	if _far and _skipped < FAR_FRAMES:
		return
	step(_owed)
	_owed = 0.0
	_skipped = 0


## Tính `delta` giây và tạo dáng cho cả ba người.
func step(delta: float) -> void:
	_clock += delta
	_duck = maxf(_duck - delta, 0.0)
	_look_at_machine()
	if _mode != Mode.FLEE:
		_follow_machine(delta)
	for i in 3:
		var member := _members[i]
		_move(member, delta)
		var steps := member.steps
		var spot := steps.spot()
		member.view.transform = spot
		_inverse = spot.affine_inverse()
		var pose := _pose_of(i, member)
		if member.old_share > 0.0:
			member.old_share = maxf(0.0, member.old_share - delta / BLEND_TIME)
			pose = PersonView.mix(pose, member.old_pose, smoothstep(0.0, 1.0, member.old_share))
		if _duck > 0.0:
			pose = _ducked(pose)
		member.pose = pose
		steps.plant(pose, _inverse)
		member.view.visible = not _hidden(steps.at)
		if member.view.visible:
			member.view.show_pose(pose)
		if i == LOADER and _mode == Mode.RELOAD:
			_hold_stone(member)
	if _mode == Mode.HAUL and _brace_at == Vector2.INF:
		_draw_rope()


## Máy đang được kéo với vận tốc `speed` (x, z), gọi mỗi khung hình còn kéo.
func haul(speed: Vector2) -> void:
	if _mode == Mode.FLEE or speed.is_zero_approx():
		return
	if _mode != Mode.HAUL or speed.angle_to(_hauling) > 0.3 or speed.angle_to(_hauling) < -0.3:
		_plan_left = 0.0
	_mode = Mode.HAUL
	_hauling = speed
	_haul_left = HAUL_REST


## Hai người chạy ra giữ tấm khiên ở `at`, mặt quay về `way`; gọi mỗi khung hình còn giữ.
func brace(at: Vector2, way: Vector2) -> void:
	if _mode == Mode.FLEE:
		return
	if _mode != Mode.HAUL:
		_plan_left = 0.0
	_mode = Mode.HAUL
	_brace_at = at
	_hauling = way * 0.01
	_haul_left = HAUL_REST


## Máy đã đổ: cả ba chạy về phía thành nhà rồi ngồi xuống. Gọi lại thì không đổi gì.
func flee() -> void:
	if _mode == Mode.FLEE:
		return
	_mode = Mode.FLEE
	_rope.visible = false
	_duck = 0.0
	var home := BattleMap.CASTLE if _machine.side == MachineState.Side.BLUE else BattleMap.mirror(BattleMap.CASTLE)
	var center := _center()
	var way := (home - center).normalized()
	# Ai đang ở bên nào thì chạy lệch bên đó, để không cắt mặt nhau.
	var order := [0, 1, 2]
	order.sort_custom(func(a: int, b: int) -> bool:
		return way.angle_to(_members[a].steps.at - center) < way.angle_to(_members[b].steps.at - center))
	var inside := _field.bounds().grow(-EDGE)
	for place in 3:
		var member := _members[order[place]]
		var out := way.rotated(deg_to_rad(FLEE_SPREAD * (place - 1)))
		var goal := (center + out * (FLEE_REACH + place * 0.7)).clamp(inside.position, inside.end)
		var route := _around(member.steps.at, center + out * (RING + 1.0), RING)
		route.append(goal)
		_send(member, route, Footsteps.heading(goal - center), RUN_SPEED, RUN_STEP, true, SIT_FEET, 1.0)
		member.wait = 0.12 * place
		member.sat = 0.0


## Đá vừa rơi ở `at`; gần quá thì cúi xuống.
func duck(at: Vector2) -> void:
	if at.distance_to(_center()) <= DUCK_REACH:
		_duck = DUCK_TIME


## Các đám khói như MatchState.smokes.
func show_smokes(smokes: Array[Dictionary], radius: float) -> void:
	_smokes = smokes
	_smoke_radius = radius


## Đất vừa đổi: chân đặt lại theo đất mới.
func ground_changed() -> void:
	for member in _members:
		member.steps.reground(_field)
		for leg in member.legs:
			if leg[0] != member.steps:
				leg[0].reground(_field)


# Đi đâu


## Chuyển việc theo máy.
func _follow_machine(delta: float) -> void:
	if _mode == Mode.HAUL:
		_haul_along(delta)
		return
	var stage := _machine.stage()
	var progress := _machine.reload_progress()
	if stage == MachineShape.Stage.RELOADING:
		if _mode != Mode.RELOAD:
			_plan_reload()
		for member in _members:
			member.old_share = maxf(0.0, member.old_share - (progress - _progress) / BLEND_SHARE)
		_progress = progress
		return
	if _mode == Mode.RELOAD:
		# Xong việc: đoạn cuối dừng đúng chỗ chờ.
		for member in _members:
			member.steps.seek(member.steps.steps)
			member.legs.clear()
		_mode = Mode.WAIT
	match stage:
		MachineShape.Stage.SWINGING:
			_since = 0.0
			if _mode != Mode.STEP_BACK:
				_mode = Mode.STEP_BACK
				for i in 3:
					_step_back(i)
		MachineShape.Stage.SHOT:
			_since += delta
			if _mode == Mode.WAIT or (_mode == Mode.STEP_BACK and _since > WATCH_TIME):
				_mode = Mode.READY
				_go(_members[0], _home(0), _facing(), HASTE_SPEED)
				_go(_members[1], _home(1), _facing(), HASTE_SPEED)
				_send(_members[LOADER], _around(_members[LOADER].steps.at, _pick_spot()), _pick_facing(), HASTE_SPEED,
					PersonView.STEP, true, PICK_FEET)
		MachineShape.Stage.LOADED:
			if _mode != Mode.WAIT:
				_mode = Mode.WAIT
				for i in 3:
					_go(_members[i], _home(i), _facing(), HASTE_SPEED)
			for i in 3:
				var member := _members[i]
				if member.steps.arrived() and member.steps.at.distance_to(_home(i)) > DRIFT:
					_go(member, _home(i), _facing(), WALK_SPEED)


## Đi cùng máy đang được kéo; máy dừng thì về chỗ chờ.
func _haul_along(delta: float) -> void:
	_haul_left -= delta
	_plan_left -= delta
	if _haul_left <= 0.0:
		_rope.visible = false
		_brace_at = Vector2.INF
		_mode = Mode.WAIT
		for i in 3:
			_go(_members[i], _home(i), _facing(), HASTE_SPEED)
		return
	if _plan_left > 0.0:
		return
	_plan_left = HAUL_PLAN
	var way := _hauling.normalized()
	for i in 3:
		var goal := _haul_spot(i) + _hauling * HAUL_PLAN
		var far := _members[i].steps.at.distance_to(goal)
		# Còn ở phía bên kia máy thì vòng qua, không đi xuyên khung.
		var route := _around(_members[i].steps.at, goal, RING - 0.6) if far > RING else PackedVector2Array([goal])
		_send(_members[i], route, Footsteps.heading(way), clampf(far / HAUL_PLAN, 0.8, RUN_SPEED), PersonView.STEP)


## Chỗ của từng người khi máy đi về phía `_hauling`.
func _haul_spot(i: int) -> Vector2:
	var way := _hauling.normalized()
	var half := absf(way.dot(_ahead)) * HALF.x + absf(way.dot(_ahead.orthogonal())) * HALF.y
	if _brace_at != Vector2.INF:
		return _center() - way * (half + 1.0) if i == LOADER \
			else _brace_at - way * 0.75 + way.orthogonal() * PUSH_SIDE * (-1.6 if i == 0 else 1.6)
	if i == LOADER:
		return _center() + way * (half + ROPE_LENGTH)
	return _center() - way * (half + PUSH_GAP) + way.orthogonal() * PUSH_SIDE * (-1.0 if i == 0 else 1.0)


## Hai người sau chúi vào đẩy, người trước quàng dây qua vai mà kéo.
func _hauling_pose(i: int, pose: Dictionary) -> Dictionary:
	pose = _bent(pose, SHOVE, 0.25, 0.9 if i != LOADER else 0.6)
	if i == LOADER:
		pose.hands = [Vector3(-0.06, 1.2, 0.36), Vector3(0.1, 1.08, 0.3)]
	else:
		pose.hands = [Vector3(-0.22, 1.08, 0.72), Vector3(0.22, 1.08, 0.72)]
	return pose


## Sợi dây từ vai người kéo tới hai góc trước của máy.
func _draw_rope() -> void:
	var puller := _members[LOADER].view
	var way := _hauling.normalized()
	var half := absf(way.dot(_ahead)) * HALF.x + absf(way.dot(_ahead.orthogonal())) * HALF.y
	var hands := puller.transform * Vector3(0.02, 1.15, 0.3)
	var strands: Array[PackedVector3Array] = []
	for side: float in [-1.0, 1.0]:
		var tie := _center() + way * half * 0.92 + way.orthogonal() * side * 1.2
		var hook := Vector3(tie.x, _machine.position.y + 0.8, tie.y)
		var sag := (hands + hook) * 0.5 + Vector3.DOWN * 0.12
		strands.append(PackedVector3Array([hook, sag, hands]))
	_rope.show_ropes(strands, 0.03)
	_rope.visible = puller.visible


## Các đoạn đi của cả vòng lên đạn, tính từ chỗ đang đứng.
func _plan_reload() -> void:
	_mode = Mode.RELOAD
	_progress = 0.0
	var facing := _facing()
	for i in 2:
		var member := _members[i]
		var side := -1.0 if i == 0 else 1.0
		_keep_pose(member)
		var hub := _machine.transform * _machine.wheels()[i].position
		var place := WINCH * Vector2(1, side)
		var level := _field.height_at(_from_machine(place).x, _from_machine(place).y)
		place.x += GRIP_RADIUS * (1.0 - cos(_grip_tilt(hub.y - level)))
		var come := _walk(member.steps, _around(member.steps.at, _from_machine(place)), facing, PersonView.STEP, HUB_FEET)
		var leave := _walk(come, PackedVector2Array([_home(i)]), facing, PersonView.STEP, Footsteps.EASY, Footsteps.EASY_TURN, false)
		member.legs = [[come, 0.0, AT_WINCH], [leave, LEAVE_WINCH, 0.92]]
	var loader := _members[LOADER]
	_keep_pose(loader)
	var fetch := _walk(loader.steps, _around(loader.steps.at, _pick_spot()), _pick_facing(), PersonView.STEP, PICK_FEET, WIDE_TURN)
	var loading := LOADING
	var under := _field.height_at(_from_machine(loading).x, _from_machine(loading).y)
	loading.x += LOADER_IN * clampf((_machine.transform * TAIL).y - under - TAIL.y, 0.0, 1.0)
	var bring := _walk(fetch, _around(_pick_spot(), _from_machine(loading)), facing, CARRY_STEP, LOAD_FEET)
	var back := _walk(bring, PackedVector2Array([_home(LOADER)]), facing, PersonView.STEP, Footsteps.EASY, Footsteps.EASY_TURN, false)
	loader.legs = [[fetch, 0.0, AT_PILE], [bring, LIFTED - 0.02, AT_TROUGH], [back, LEAVE_TROUGH, 0.99]]


func _walk(from: Footsteps, route: PackedVector2Array, facing: float, stride: float, offsets: Array[Vector2],
		foot_turns := Footsteps.EASY_TURN, turning := true) -> Footsteps:
	# Đoạn sau bắt đầu ở cuối đoạn trước; tính xong thì trả đoạn trước về nhịp cũ.
	var phase := from.phase
	if from != _members[0].steps and from != _members[1].steps and from != _members[LOADER].steps:
		from.seek(from.steps)
	var result := Footsteps.walk(_field, from, route, facing, stride, turning, offsets, foot_turns)
	from.seek(phase)
	return result


## Đi tới `spot` với tốc độ `speed` m/s.
func _go(member: Member, spot: Vector2, facing: float, speed: float) -> void:
	_send(member, _around(member.steps.at, spot), facing, speed, PersonView.STEP, member.steps.at.distance_to(spot) > 1.2)


func _send(member: Member, route: PackedVector2Array, facing: float, speed: float, stride: float, turning := true,
		offsets := Footsteps.EASY, running := 0.0) -> void:
	_keep_pose(member)
	member.legs.clear()
	member.steps = Footsteps.walk(_field, member.steps, route, facing, stride, turning, offsets, Footsteps.EASY_TURN, running)
	member.pace = speed / maxf(member.steps.stride, 0.3)
	member.wait = 0.0


## Lùi khỏi máy đang vung, mặt vẫn hướng về máy.
func _step_back(i: int) -> void:
	var spot := _around_machine(HOMES[i], RING_BACK)
	var pile := _machine.stone_pile()
	if spot.distance_to(Vector2(pile.x, pile.z)) < PILE_CLEAR:
		spot = _home(i)
	_send(_members[i], PackedVector2Array([spot]), _facing(), WALK_SPEED, PersonView.STEP * 0.7, false)
	_members[i].wait = 0.08 * i


func _move(member: Member, delta: float) -> void:
	if not member.legs.is_empty():
		var now: Array = member.legs[0]
		for leg in member.legs:
			if _progress >= leg[1]:
				now = leg
		member.steps = now[0]
		member.steps.seek(member.steps.steps * clampf((_progress - now[1]) / (now[2] - now[1]), 0.0, 1.0))
		return
	if member.wait > 0.0:
		member.wait -= delta
	elif not member.steps.arrived():
		member.steps.seek(member.steps.phase + delta * member.pace)
	elif _mode == Mode.FLEE:
		member.sat = minf(member.sat + delta / SIT_TIME, 1.0)


func _center() -> Vector2:
	return Vector2(_machine.position.x, _machine.position.z)


func _look_at_machine() -> void:
	if _mode != Mode.FLEE:
		var front := _machine.transform.basis.x
		_ahead = Vector2(front.x, front.z).normalized()


## Hướng của người đứng nhìn về phía trước máy.
func _facing() -> float:
	return Footsteps.heading(_ahead)


## Điểm theo máy (ra trước, sang phải) trên mặt bàn.
func _from_machine(at: Vector2) -> Vector2:
	return _center() + _ahead * at.x + _ahead.orthogonal() * -at.y


func _around_machine(deg: float, reach: float) -> Vector2:
	return _center() - _ahead.rotated(-deg_to_rad(deg)) * reach


func _home(i: int) -> Vector2:
	return _around_machine(HOMES[i], RING)


func _pick_spot() -> Vector2:
	var stone := _machine.spare_stone()
	var at := Vector2(stone.x, stone.z)
	return at + (_center() - at).normalized() * PICK_GAP


func _pick_facing() -> float:
	var stone := _machine.spare_stone()
	return Footsteps.heading(Vector2(stone.x, stone.z) - _center())


## Đường từ `from` tới `to` không cắt qua máy: đi thẳng, hoặc vòng theo vòng tròn bán kính `ring`.
func _around(from: Vector2, to: Vector2, ring := RING) -> PackedVector2Array:
	var center := _center()
	var a := from - center
	var b := to - center
	var nearest := Geometry2D.get_closest_point_to_segment(center, from, to).distance_to(center)
	if nearest > minf(minf(a.length(), b.length()), ring) - 0.2:
		return PackedVector2Array([to])
	var turn := a.angle_to(b)
	var pieces := maxi(2, ceili(absf(turn) / deg_to_rad(15.0)))
	var route := PackedVector2Array()
	for i in range(0, pieces + 1):
		var point := center + a.normalized().rotated(turn * i / pieces) * ring
		if i > 0 or a.length() < ring - 0.3:
			route.append(point)
	if absf(b.length() - ring) > 0.05:
		route.append(to)
	else:
		route[-1] = to
	return route


## Trong khói thì không thấy; máy ở trong khói thì không thấy cả kíp. Máy ngã vẫn tính theo chỗ của nó trong trận.
func _hidden(at: Vector2) -> bool:
	for smoke in _smokes:
		if at.distance_to(smoke.at) <= _smoke_radius or _machine.place.distance_to(smoke.at) <= _smoke_radius:
			return true
	return false


# Dáng


func _pose_of(i: int, member: Member) -> Dictionary:
	var steps := member.steps
	var carrying := i == LOADER and _mode == Mode.RELOAD and _progress > LIFTED - 0.02 and _progress < AT_TROUGH
	var pose := steps.stride_pose(_idle(i, member), carrying)
	match _mode:
		Mode.STEP_BACK:
			# Đá rời máy lúc cuối cú vung; mắt đi theo nó lên rồi xuống dần.
			pose.nod = lerpf(pose.nod, -0.42 + 0.3 * smoothstep(1.2, WATCH_TIME, _since), smoothstep(0.0, 0.3, _since + 0.12))
		Mode.RELOAD:
			return _loading_pose(member, pose) if i == LOADER else _winding_pose(i, member, pose)
		Mode.HAUL:
			return _hauling_pose(i, pose)
		Mode.FLEE:
			if member.sat > 0.0:
				var low := pose.duplicate()
				low.merge(SIT, true)
				return PersonView.mix(pose, low, smoothstep(0.0, 1.0, member.sat))
	return pose


## Đứng chờ: thở, dồn trọng lượng từ chân này sang chân kia, thỉnh thoảng nhìn quanh.
func _idle(i: int, member: Member) -> Dictionary:
	var t := _clock + member.rhythm * 3.1
	var weight := clampf(sin(t * 0.55) * 2.2, -1.0, 1.0)
	weight *= 1.5 - 0.5 * weight * weight
	var breath := sin(t * 1.6) * 0.004
	var glance := smoothstep(0.25, 0.7, sin(t * 0.37 + member.rhythm)) * sin(t * 0.21 + member.rhythm * 2.0)
	var hip := Vector3(weight * 0.05, 0.905 - absf(weight) * 0.012, -0.005)
	var pose := {"hip": hip, "neck": Vector3(weight * 0.012, 1.445 + breath, 0.012), "nod": 0.06 + 0.05 * sin(t * 0.29),
		"look": glance * 0.85, "twist": glance * 0.12, "turn": weight * 0.07, "knees": 0.12}
	match i:
		0:
			pose.hands = [Vector3(-0.255, 0.80, 0.05), Vector3(0.255, 0.80, 0.05 + 0.03 * weight)]
		1:
			# Chống nạnh một tay.
			pose.hands = [hip + Vector3(-0.185, 0.12, 0.06), Vector3(0.26, 0.80, 0.04)]
		_:
			# Hai tay nắm trước bụng.
			pose.hands = [hip + Vector3(-0.045, 0.04, 0.215), hip + Vector3(0.045, 0.055, 0.205)]
	return pose


## Hai tay thay nhau bắt nan: tay phải nan chẵn, tay trái nan lẻ, lệch nhau nửa nhịp.
func _winding_pose(i: int, member: Member, pose: Dictionary) -> Dictionary:
	var held := smoothstep(AT_WINCH - 0.025, TrebuchetShape.WIND_FROM + 0.01, _progress) \
		* (1.0 - smoothstep(TrebuchetShape.WIND_TO, LEAVE_WINCH, _progress))
	if held <= 0.0:
		return pose
	var wheel := _machine.wheels()[i]
	var turned := rad_to_deg(wheel.rotation.z)
	var hub := _machine.transform * wheel.position
	var from := GRIP_FROM + rad_to_deg(_grip_tilt(hub.y - member.view.position.y))
	var right := _grip(hub, turned, from, SPOKE_SHIFT)
	var left := _grip(hub, turned + 45.0, from, -SPOKE_SHIFT)
	var middle := (right.y + left.y) * 0.5
	var apart := right.y - left.y
	var low := clampf((1.65 - middle) / 0.7, 0.0, 1.0)
	var deep := clampf((1.05 - middle) / 0.5, 0.0, 1.0)
	var work := {"hip": Vector3(apart * 0.05, 0.875 - 0.05 * low - 0.14 * deep, -0.03 - 0.05 * low - 0.1 * deep), "neck": Vector3(-apart * 0.05, 1.41 - 0.06 * low - 0.32 * deep, 0.15 + 0.05 * low + 0.08 * deep),
		"hands": [right, left], "twist": clampf(apart * 0.45, -0.4, 0.4), "turn": clampf(apart * 0.15, -0.15, 0.15),
		"nod": 0.05, "look": 0.0, "knees": 0.15}
	return PersonView.mix(pose, work, held)


## Trục tời cao `high` mét so với chỗ đứng thì bắt nan thấp xuống phía dưới trục (dương) hay phía trên (âm)
## chừng này radian, để tay vẫn làm việc ở ngang ngực.
func _grip_tilt(high: float) -> float:
	var off := (high - HUB_HIGH) / GRIP_RADIUS
	return asin(clampf(off * (0.85 if off > 0.0 else 0.45), -0.5, 0.88))


## Bàn tay bám nan ở góc `turned` của bánh, bắt từ góc `from`, độ; kết quả trong hệ của người.
func _grip(hub: Vector3, turned: float, from: float, shift: float) -> Vector3:
	var part := fposmod(turned - from, 90.0)
	var angle := part
	var radius := GRIP_RADIUS
	if part > GRIP_SPAN:
		# Buông ra, vòng ra ngoài đầu nan rồi với lên nan kế đang tới.
		var back := (part - GRIP_SPAN) / (90.0 - GRIP_SPAN)
		angle = lerpf(GRIP_SPAN, 0.0, smoothstep(0.0, 1.0, back))
		radius += 0.13 * sin(PI * back)
	var at := deg_to_rad(from + angle)
	return _inverse * (hub + _machine.transform.basis * Vector3(cos(at) * radius, sin(at) * radius, shift))


## Người nạp: ngồi xuống ôm đá, bê tới máng, đặt vào túi, móc hai dây lại, đẩy đá đi rồi về chỗ.
func _loading_pose(member: Member, pose: Dictionary) -> Dictionary:
	var p := _progress
	# Lưng cúi trước, gối gập sau; lúc đứng lên thì chân đẩy trước, lưng thẳng sau.
	if p < LIFTED + 0.04:
		var knees := smoothstep(0.08, PICK, p) * (1.0 - smoothstep(PICK + 0.01, LIFTED - 0.01, p))
		var back := smoothstep(0.06, PICK - 0.01, p) * (1.0 - smoothstep(PICK + 0.03, LIFTED + 0.03, p))
		pose = _bent(pose, SQUAT, knees, back)
	elif p > AT_TROUGH and p < LEAVE_TROUGH + 0.04:
		# Máng cao hơn thì đứng thẳng lên và ngả ít đi.
		var high := clampf((_inverse * (_machine.transform * TAIL)).y - TAIL.y, -0.9, 0.9)
		var lean := smoothstep(AT_TROUGH, TrebuchetShape.STONE_AT - 0.01, p)
		pose = _bent(pose, HUG, 1.0 - lean, 1.0 - lean)
		pose = _bent(pose, _raised(LEAN_IN, high), lean, lean)
		var push := smoothstep(TrebuchetShape.SLIDE_FROM - 0.01, 0.765, p)
		pose = _bent(pose, _raised(SHOVE, high), push * 0.8, push)
		var rise := smoothstep(0.775, LEAVE_TROUGH + 0.03, p)
		pose = PersonView.mix(pose, _idle(LOADER, member), rise)
	var hands: Array = pose.hands
	# Tay theo viên đá từ lúc với xuống tới lúc đẩy nó đi; giữa chừng thả ra để kéo hai dây khép lại.
	var on_stone := smoothstep(0.09, PICK, p) * (1.0 - smoothstep(0.755, 0.775, p))
	if on_stone > 0.0:
		var stone := _inverse * _stone_at(member)
		var reach := _machine.stone_radius() * 0.9
		var behind := smoothstep(0.69, TrebuchetShape.SLIDE_FROM, p)
		var grips := [stone + Vector3(-reach * (1.0 - 0.45 * behind), -0.05 + 0.07 * behind, -0.03 - reach * 0.8 * behind),
			stone + Vector3(reach * (1.0 - 0.45 * behind), -0.05 + 0.07 * behind, -0.03 - reach * 0.8 * behind)]
		var hook := smoothstep(TrebuchetShape.STONE_AT, 0.65, p) * (1.0 - smoothstep(0.675, 0.70, p))
		var strands := [stone + Vector3(-0.2, 0.3, 0.06), stone + Vector3(0.2, 0.3, 0.06)]
		for k in 2:
			hands[k] = (hands[k] as Vector3).lerp((grips[k] as Vector3).lerp(strands[k], hook), on_stone)
	return pose


## Dáng cúi ở máng khi máng cao hơn thường `high` mét.
func _raised(goal: Dictionary, high: float) -> Dictionary:
	var up := maxf(high, 0.0)
	var down := minf(high, 0.0)
	return goal.merged({"hip": goal.hip + Vector3(0, 0.06 * up + 0.35 * down, 0.1 * up + 0.1 * down),
		"neck": goal.neck + Vector3(0, 0.22 * up + 0.6 * down, -0.25 * up)}, true)


## Đưa `pose` về phía `goal`: hông và gối theo `knees`, lưng và đầu theo `back`.
func _bent(pose: Dictionary, goal: Dictionary, knees: float, back: float) -> Dictionary:
	pose.hip = (pose.hip as Vector3).lerp(goal.hip, knees)
	pose.knees = lerpf(pose.knees, goal.get("knees", pose.knees), knees)
	pose.neck = (pose.neck as Vector3).lerp(goal.neck, lerpf(knees, back, 0.5))
	pose.nod = lerpf(pose.nod, goal.nod, back)
	pose.look = lerpf(pose.look, 0.0, back)
	return pose


## Viên đá sắp nạp ở đâu, tọa độ bàn: trên đống, trong tay, rồi trong túi.
func _stone_at(member: Member) -> Vector3:
	var p := _progress
	if p >= TrebuchetShape.STONE_AT:
		return _machine.pouch()
	var hugged := member.view.transform * Vector3(0, 1.01 + 0.012 * cos(TAU * member.steps.phase), 0.35)
	if p < LIFTED + 0.03:
		var up := smoothstep(PICK, LIFTED + 0.03, p)
		var from := _machine.spare_stone()
		# Nhấc lên trước, rồi mới kéo vào người.
		return from.lerp(hugged, up * up) + Vector3.UP * (hugged.y - from.y) * (up - up * up) * 0.8
	return hugged.lerp(_machine.pouch(), smoothstep(AT_TROUGH + 0.01, TrebuchetShape.STONE_AT, p))


func _hold_stone(member: Member) -> void:
	if _progress < TrebuchetShape.STONE_AT:
		_machine.carry_stone(_stone_at(member), _progress >= PICK and member.view.visible)


## Cúi người khi đá rơi gần. Đang làm việc, đang chạy hay đã ngồi thì chỉ rụt đầu.
func _ducked(pose: Dictionary) -> Dictionary:
	var share := smoothstep(0.0, 0.6, _duck) * smoothstep(0.0, 0.25, DUCK_TIME - _duck)
	if _mode == Mode.RELOAD or _mode == Mode.FLEE:
		pose.nod += 0.35 * share
		pose.neck -= Vector3(0, 0.07 * share, 0)
		return pose
	var low := pose.duplicate()
	low.merge(CROUCH, true)
	return PersonView.mix(pose, low, share)


## Giữ dáng đang có để chuyển êm sang việc mới.
func _keep_pose(member: Member) -> void:
	member.old_pose = member.pose.duplicate()
	member.old_share = 0.0 if member.pose.is_empty() else 1.0
