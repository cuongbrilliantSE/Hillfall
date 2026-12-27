class_name Footsteps
extends RefCounted
## Một đoạn đi trên đất: chỗ đặt từng bước chân đã định sẵn trên đường đi, thân đi theo nhịp bước.
## Chân trụ vì thế không trượt, dù đường cong, đất dốc hay đi nhanh chậm thế nào. Đi hết đoạn thì đứng yên.
## Chân viết theo thứ tự [phải, trái] như PersonView; hướng tính bằng radian, 0 nhìn về +z.

## Chỗ hai bàn chân lúc đứng nghỉ: sang trái và ra trước so với người, và quay sang trái.
const EASY: Array[Vector2] = [Vector2(-0.13, -0.02), Vector2(0.13, 0.05)]
const EASY_TURN: Array[float] = [-0.2, 0.2]
## Hai vết chân cách đường đi chừng này về mỗi bên.
const TRACK := 0.09
## Thân bắt đầu và thôi quay theo đường trong chừng này bước.
const TURN_STEPS := 1.7

## Số nhịp chân đưa; `phase` đi từ 0 tới đây.
var steps := 0
var stride := PersonView.STEP
var run := 0.0

## Kết quả của lần seek() gần nhất: người ở đâu (x, z), quay hướng nào, và từng bàn chân.
var phase := 0.0
var at := Vector2.ZERO
var yaw := 0.0
var feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var turns: Array[float] = [0.0, 0.0]
var pitches: Array[float] = [0.0, 0.0]
## Hướng đường đi ở ngay trước mặt, để đầu quay trước thân.
var ahead := 0.0

var _route := PackedVector2Array()
var _reach := PackedFloat32Array()
var _yaw_from := 0.0
var _yaw_to := 0.0
var _turning := false
var _first := 0
## Chân của mỗi nhịp đặt ở đâu; hai mục đầu là chỗ hai chân lúc xuất phát, [phải, trái].
var _plants: Array[Vector2] = []
var _plant_turns := PackedFloat32Array()
var _soles: Array[Vector3] = []
var _slopes := PackedFloat32Array()
## Gờ đất mà chân đưa phải bước qua để tới từng chỗ đặt, mét.
var _humps := PackedFloat32Array()
## Lúc xuất phát chân đưa đầu tiên còn cách đất bao nhiêu.
var _lifted := 0.0


## Đứng ở `spot`, quay hướng `facing`; `offsets` là chỗ hai chân so với người.
static func standing(field: TerrainField, spot: Vector2, facing: float, offsets := EASY, foot_turns := EASY_TURN) -> Footsteps:
	var result := Footsteps.new()
	result._route = PackedVector2Array([spot])
	result._yaw_from = facing
	result._yaw_to = facing
	result._put_feet(spot, facing, offsets, foot_turns)
	result.reground(field)
	return result


## Từ chỗ đang đứng (hoặc đang đi dở) của `before`, đi theo `route` tới điểm cuối rồi đứng như standing().
## `route` không gồm điểm xuất phát. `turning` là quay người theo đường, không thì vừa lùi vừa quay dần.
static func walk(field: TerrainField, before: Footsteps, route: PackedVector2Array, facing: float, step_length: float,
		turning := true, offsets := EASY, foot_turns := EASY_TURN, running := 0.0) -> Footsteps:
	var result := Footsteps.new()
	result._route = PackedVector2Array([before.at])
	result._route.append_array(route)
	result._yaw_from = before.yaw
	result._yaw_to = facing
	result._turning = turning
	result.run = running
	result._plan(field, before, step_length, offsets, foot_turns)
	return result


func length() -> float:
	return _reach[-1]


func arrived() -> bool:
	return phase >= steps


## Tìm lại độ cao của các chỗ đặt chân; gọi khi đất đổi.
func reground(field: TerrainField) -> void:
	_soles.clear()
	_slopes.clear()
	_humps.clear()
	for i in _plants.size():
		var heel := _plants[i]
		var ball := heel + forward(_plant_turns[i]) * PersonView.BALL
		var high := field.height_at(ball.x, ball.y)
		_soles.append(Vector3(heel.x, high, heel.y))
		_slopes.append(atan2(field.height_at(heel.x, heel.y) - high, PersonView.BALL))
		if i < 2:
			_humps.append(0.0)
			continue
		var from := _soles[_plant_before(i - 2)]
		var middle := (from + _soles[i]) * 0.5
		_humps.append(maxf(field.height_at(middle.x, middle.z) - middle.y, 0.0))
	seek(phase)


## Tính thế đứng ở nhịp `to`.
func seek(to: float) -> void:
	phase = clampf(to, 0.0, steps)
	var step := mini(int(phase), maxi(steps - 1, 0))
	var part := phase - step
	_place_body()
	if steps == 0:
		for i in 2:
			feet[i] = _soles[i]
			turns[i] = _plant_turns[i]
			pitches[i] = _slopes[i]
		return
	var swinging := (_first + step) % 2
	var resting := 1 - swinging
	var to_plant := step + 2
	var from_plant := _plant_before(step)
	var rest_plant := step + 1 if step >= 1 else resting
	var share := PersonView.swing_share(part)
	var size := minf(stride / PersonView.STEP, 1.3)
	var foot := _soles[from_plant].lerp(_soles[to_plant], share)
	foot.y += PersonView.foot_lift(part, run) * maxf(size, 0.4) + _humps[to_plant] * 4.0 * share * (1.0 - share)
	if step == 0:
		foot.y += _lifted * (1.0 - share)
	feet[swinging] = foot
	turns[swinging] = lerp_angle(_plant_turns[from_plant], _plant_turns[to_plant], share)
	pitches[swinging] = lerpf(_slopes[from_plant], _slopes[to_plant], share) \
		+ PersonView.swing_pitch(part) * size * (1.0 if step > 0 or part > 0.55 else part / 0.55)
	feet[resting] = _soles[rest_plant]
	turns[resting] = _plant_turns[rest_plant]
	# Chân này còn bước nữa thì mới nhấc gót.
	pitches[resting] = _slopes[rest_plant] + (PersonView.stand_pitch(part) * size if step < steps - 1 else 0.0)


## Hệ của người: gốc ở mặt đất giữa hai chân, z về phía trước.
func spot() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, (feet[0].y + feet[1].y) * 0.5, at.y))


## Dáng `rest` lúc đứng yên, chuyển dần sang dáng bước khi đang đi.
func stride_pose(rest: Dictionary, carrying: bool) -> Dictionary:
	var pose := rest
	if not arrived():
		var share := minf(minf(phase, steps - phase) * 1.4, 1.0)
		pose = PersonView.mix(pose, PersonView.gait(phase + _first, stride, carrying, run), smoothstep(0.0, 1.0, share))
		# Đầu và vai quay trước, hông quay sau cùng.
		var lead := angle_difference(yaw, ahead)
		pose.look = clampf(lead * 0.9, -0.9, 0.9)
		pose.twist += clampf(lead * 0.4, -0.4, 0.4)
	var lag := angle_difference(yaw, turns[0] - EASY_TURN[0]) + angle_difference(yaw, turns[1] - EASY_TURN[1])
	pose.turn += clampf(lag * 0.25, -0.5, 0.5)
	return pose


## Đặt hai bàn chân của dáng vào đúng vết; `inverse` đổi từ tọa độ bàn sang hệ của người.
func plant(pose: Dictionary, inverse: Transform3D) -> void:
	pose.feet = [inverse * feet[0], inverse * feet[1]]
	pose.heading = [turns[0] - yaw, turns[1] - yaw]
	pose.toes = pitches


static func forward(angle: float) -> Vector2:
	return Vector2(sin(angle), cos(angle))


static func left(angle: float) -> Vector2:
	return Vector2(cos(angle), -sin(angle))


static func heading(way: Vector2) -> float:
	return atan2(way.x, way.y)


## Đường dài `length` mét chia làm mấy sải; số nhịp chân nhiều hơn một.
static func stride_count(length: float, step_length: float) -> int:
	return maxi(1, ceili(length / step_length - 0.15))


## Tới nhịp `when` thì thân đã đi mấy sải, trong đoạn có `count` nhịp. Thân ở giữa hai vết chân, nhanh dần
## ở nhịp đầu, chậm dần ở nhịp cuối.
static func strides_gone(when: float, count: int) -> float:
	if when < 1.0:
		return when * when * 0.5
	if when > count - 1:
		return count - 1 - (count - when) * (count - when) * 0.5
	return when - 0.5


func _plan(field: TerrainField, before: Footsteps, step_length: float, offsets: Array[Vector2], foot_turns: Array[float]) -> void:
	_reach = PackedFloat32Array([0.0])
	for i in range(1, _route.size()):
		_reach.append(_reach[-1] + _route[i].distance_to(_route[i - 1]))
	var strides := stride_count(length(), step_length)
	stride = length() / strides
	steps = strides + 1
	_plants.assign(before.feet.map(func(foot: Vector3) -> Vector2: return Vector2(foot.x, foot.z)))
	_plant_turns.append_array(before.turns)
	# Chân đang nhấc thì đặt xuống trước; không thì chân ở phía sau bước trước.
	var way := _direction(0.1) if length() > 0.01 else forward(yaw)
	_first = 0 if _plants[0].dot(way) < _plants[1].dot(way) else 1
	if not before.arrived():
		_first = (before._first + mini(int(before.phase), before.steps - 1)) % 2
		_lifted = maxf(0.0, before.feet[_first].y - field.height_at(_plants[_first].x, _plants[_first].y))
	for i in steps - 2:
		var foot := (_first + i) % 2
		var spot := _spot(length() * (i + 1.0) / strides)
		var turned := _yaw_at(i + 1.4)
		_plants.append(spot + left(turned) * (-TRACK if foot == 0 else TRACK))
		_plant_turns.append(turned + EASY_TURN[foot] * 0.4)
	var last := _route[-1]
	for i in range(steps - 2, steps):
		var foot := (_first + i) % 2
		_plants.append(last + left(_yaw_to) * offsets[foot].x + forward(_yaw_to) * offsets[foot].y)
		_plant_turns.append(_yaw_to + foot_turns[foot])
	reground(field)


## Mục trong _plants mà chân đưa ở nhịp `step` rời đi: vết trước của nó cách hai nhịp.
func _plant_before(step: int) -> int:
	return step if step >= 2 else (_first + step) % 2


func _put_feet(spot: Vector2, facing: float, offsets: Array[Vector2], foot_turns: Array[float]) -> void:
	for foot in 2:
		_plants.append(spot + left(facing) * offsets[foot].x + forward(facing) * offsets[foot].y)
		_plant_turns.append(facing + foot_turns[foot])


func _place_body() -> void:
	if steps == 0:
		at = _route[0]
		yaw = _yaw_to
		ahead = yaw
		return
	at = _spot(strides_gone(phase, steps) * stride)
	yaw = _yaw_at(phase)
	ahead = _yaw_at(phase + 0.8)


func _yaw_at(when: float) -> float:
	if not _turning:
		return lerp_angle(_yaw_from, _yaw_to, smoothstep(0.0, steps, when))
	var along := heading(_direction(clampf(when - 0.2, 0.0, steps - 1.0) * stride))
	var result := lerp_angle(_yaw_from, along, smoothstep(0.0, TURN_STEPS, when))
	return lerp_angle(result, _yaw_to, smoothstep(steps - TURN_STEPS, steps - 0.1, when))


## Điểm cách đầu đường `gone` mét.
func _spot(gone: float) -> Vector2:
	var i := _segment(gone)
	var span := _reach[i + 1] - _reach[i]
	return _route[i].lerp(_route[i + 1], clampf((gone - _reach[i]) / maxf(span, 0.001), 0.0, 1.0))


func _direction(gone: float) -> Vector2:
	return (_spot(minf(gone + 0.3, length())) - _spot(maxf(minf(gone, length() - 0.3), 0.0))).normalized()


func _segment(gone: float) -> int:
	var i := 0
	while i < _reach.size() - 2 and _reach[i + 1] < gone:
		i += 1
	return i
