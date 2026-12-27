class_name Machine
extends Node3D
## Một máy trên bàn: hình theo loại, tư thế đứng, ngã và ống gió. Gốc tọa độ ở giữa chân máy.

const FALL_TIME := 0.8
## Dò góc nằm có trọng tâm thấp nhất tới góc này, mỗi lần thêm mấy độ.
const LIE_TO_DEG := 130.0
const LIE_STEP_DEG := 2.0
## Đất dưới máy đang nằm lệch quá mức này (mét) mới tìm lại thế nằm.
const REST_TOLERANCE := 0.01
## Viên đá rời túi nhập vào đường bay trong chừng này giây.
const JOIN_TIME := 0.3
## Đống đá chờ ở sau máy và quay theo hướng ngắm như máy: dọc và sang phải, mét.
const PILE_AT := Vector2(-7.6, -0.9)
## Lấy độ dốc dưới đống đá trong tầm này, mét.
const PILE_REACH := 0.8
## Độ bền dưới mức này thì gỗ sạm khói và cờ rách.
const WORN_HEALTH := 60.0
const SOOT := Color(0.05, 0.04, 0.03, 0.55)
## Viên đá ngoài cùng của đống, phía gần máy; theo tọa độ của đống.
const SPARE_STONE := Vector3(0.83, 0.27, -0.55)

var kind: MachineState.Kind
var side := MachineState.Side.BLUE
## Chỗ của máy trong trận, trên mặt bàn; máy ngã rồi thì gốc của hình đã dời khỏi đây.
var place := Vector2.ZERO
## Ống gió màu cờ mỗi bên, tự quay theo gió khi máy còn đứng.
var flag := Node3D.new()

var _shape: MachineShape
var _field: TerrainField
## Tư thế đứng theo MachineState, là gốc để ngã.
var _upright := Transform3D.IDENTITY
var _fallen := false
var _worn := false
var _sock: MeshInstance3D
static var _soot: StandardMaterial3D
## Còn mấy khung hình thử lớp sạm trên một mảnh của máy, để chất liệu được biên dịch lúc mở trận chứ
## không phải lúc đá chạm.
var _warming := 3
var _warm_part: MeshInstance3D
var _fall_time := 0.0
## Cạnh đế làm bản lề và trục quay khi ngã, theo tọa độ của máy.
var _hinge := Vector3.ZERO
var _fall_axis := Vector3.ZERO
var _lie_angle := 0.0
## Các điểm chạm đất, chốt lúc bắt đầu ngã.
var _contacts := PackedVector3Array()
var _wind_angle := 0.0
## Thế nằm của đống đá trên bàn.
var _pile := Transform3D.IDENTITY
## Túi ở đâu và nhanh thế nào lúc thả đá, tọa độ bàn.
var _thrown_from := Vector3.ZERO
var _thrown_speed := Vector3.ZERO


func _init(machine_kind: MachineState.Kind, pennant: Color) -> void:
	kind = machine_kind
	_shape = BallistaShape.new() if kind == MachineState.Kind.BALLISTA else TrebuchetShape.new()
	add_child(_shape)
	_warm_part = _shape.find_children("*", "MeshInstance3D", true, false)[0]
	_warm_part.material_overlay = _soot_material()
	flag.position = _shape.pole_top + Vector3.DOWN * 1.3
	add_child(flag)
	# Ống gió hình nón cụt: nhìn từ phía nào cũng thấy, đầu nhỏ chỉ hướng gió thổi tới.
	var sock := CylinderMesh.new()
	sock.bottom_radius = 1.2
	sock.top_radius = 0.4
	sock.height = 4.4
	_sock = Shapes.add(flag, sock, pennant, Vector3(2.3, 0, 0))
	_sock.rotation.z = -PI * 0.5


func _process(delta: float) -> void:
	if _warming > 0:
		_warming -= 1
		if _warming == 0:
			_warm_part.material_overlay = null
	if not _fallen and _shape.moving():
		_shape.step(delta)
	if _fallen and _fall_time < FALL_TIME:
		_fall_time = minf(_fall_time + delta, FALL_TIME)
		_pose()


## Đặt máy theo thế đứng và mặt đất hiện tại. Máy đã đổ thì vẫn nằm, chỉ hạ theo đất.
func apply(state: MachineState, field: TerrainField) -> void:
	_field = field
	show_damage(state.health)
	side = state.side
	place = state.xz
	var upright := Transform3D(state.basis(),
		Vector3(state.xz.x, state.ground_height(), state.xz.y))
	_pile = _pile_pose(state.xz, deg_to_rad(state.yaw))
	if _fallen:
		# Đất chỗ này không đổi thì khỏi dò lại: mỗi lần dò tốn hàng trăm lần đọc độ cao.
		if _fall_time >= FALL_TIME and upright.is_equal_approx(_upright) and absf(_gap(transform)) < REST_TOLERANCE:
			_place_pile()
			return
		_upright = upright
		_lie_angle = _find_lie_angle()
	else:
		_upright = upright
		_shape.set_elevation(state.aim.elevation)
		_shape.set_shell(state.aim.shell)
	_pose()


func worn() -> bool:
	return _worn


static func _soot_material() -> StandardMaterial3D:
	if _soot == null:
		_soot = StandardMaterial3D.new()
		_soot.albedo_color = SOOT
		_soot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_soot.roughness = 1.0
		_soot.metallic_specular = 0.0
	return _soot


## Máy bị thương nặng thì trông cũng tả tơi.
func show_damage(health: float) -> void:
	if _worn or health >= WORN_HEALTH:
		return
	_worn = true
	_warming = 0
	for mesh: MeshInstance3D in _shape.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = _soot_material()
	# Ống gió cụt đi nửa, còn vài dải vải tua ra.
	var sock: CylinderMesh = _sock.mesh
	sock.height = 2.0
	sock.top_radius = 0.85
	_sock.position.x = 1.1
	var color: Color = (sock.material as StandardMaterial3D).albedo_color
	for i in 5:
		var length := 0.7 + 0.5 * (i * 2 % 5) / 2.0
		var turn := TAU * i / 5.0
		Shapes.box(flag, Vector3(length, 0.05, 0.34), color,
			Vector3(2.1 + length * 0.5, sin(turn) * 0.75, cos(turn) * 0.75)).rotation.x = -turn


## Máy đang được kéo: đặt lại chỗ, bánh lăn. Đống đá nằm trên xe tới khi dừng.
func haul(state: MachineState, field: TerrainField, step: Vector2) -> void:
	finish_reload()
	_shape.roll(step.dot(Vector2.from_angle(deg_to_rad(state.yaw))))
	if _shape.pile != null:
		_shape.pile.visible = false
	apply(state, field)


## Máy đã dừng: dỡ đống đá xuống.
func rest() -> void:
	if _shape.pile != null:
		_shape.pile.visible = true


## Ngã về phía `direction` (x, z), qua cạnh đế gần hướng đó nhất; không có hướng thì ngã về
## phía trước máy. Chỉ ngã một lần.
func fall(direction: Vector2) -> void:
	if _fallen:
		return
	_fallen = true
	_fall_time = 0.0
	_shape.collapse()
	_contacts = _shape.contact_points()
	var local := _upright.basis.inverse() * Vector3(direction.x, 0, direction.y)
	if direction.is_zero_approx():
		local = Vector3.RIGHT
	if absf(local.x) > absf(local.z):
		_hinge = Vector3(signf(local.x) * _shape.base_along, 0, 0)
	else:
		_hinge = Vector3(0, 0, signf(local.z) * _shape.base_across)
	_fall_axis = Vector3.UP.cross(_hinge.normalized())
	_lie_angle = _find_lie_angle()


## Điểm ngay trên cột cờ, để đặt nhãn và dấu.
func top() -> Vector3:
	return position + Vector3.UP * _shape.pole_top.y


## Cờ bay về phía gió thổi tới.
func show_wind(wind: Vector3) -> void:
	_wind_angle = -Vector2(wind.x, wind.z).angle()
	_pose()


## Máy trong khói thì giấu cờ và bóng, kẻo lộ ra ngoài đám khói.
func set_in_smoke(inside: bool) -> void:
	if flag.visible != inside:
		return
	flag.visible = not inside
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if inside \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## 0 là đã lên đạn, 1 là lúc thả đạn. Máy đã đổ thì giữ nguyên.
func set_swing(progress: float) -> void:
	if _fallen:
		return
	var loaded := _shape.reload_progress() > 0.0
	_shape.set_swing(progress)
	if loaded and _shape.reload_progress() == 0.0:
		_thrown_from = pouch()
		_thrown_speed = transform.basis * _shape.pouch_velocity()


## Máy vừa bắn tự kéo tời và nạp đá, song song với mọi việc khác.
func start_reload() -> void:
	if not _fallen:
		_shape.start_reload()


## Máy đang lên đạn thì làm nốt trong tối đa 0,4 giây.
func finish_reload() -> void:
	_shape.finish_reload()


## 0 là vừa bắn, 1 là đã lên đạn.
func reload_progress() -> float:
	return _shape.reload_progress()


func stage() -> MachineShape.Stage:
	return _shape.stage()


## Viên đá sắp nạp đang trong tay người ở `at` (tọa độ bàn); `shown` là có vẽ nó không.
func carry_stone(at: Vector3, shown: bool) -> void:
	_shape.carry_stone(transform.affine_inverse() * at, shown)


func stone_radius() -> float:
	return _shape.stone_radius()


## Chỗ của viên đá sẽ được nhặt, tọa độ bàn.
func spare_stone() -> Vector3:
	return _pile * SPARE_STONE


## Giữa túi đá, tọa độ bàn.
func pouch() -> Vector3:
	return transform * _shape.pouch()


## Hai bánh nan của tời, trái trước; góc quay là rotation.z. Ballista không có.
func wheels() -> Array[Node3D]:
	return _shape.wheels


## Giữa đống đá chờ, ở mặt đất, tọa độ bàn.
func stone_pile() -> Vector3:
	return _pile.origin


## Viên đá vẽ lệch khỏi đường bay bao nhiêu, `since` giây sau khi thả. Đường bay bắt đầu ở `start`
## với tốc độ `velocity`; đá đi từ túi, đúng tốc độ của túi, rồi nhập hẳn vào đó.
func throw_offset(start: Vector3, velocity: Vector3, since: float) -> Vector3:
	if kind == MachineState.Kind.BALLISTA or since >= JOIN_TIME:
		return Vector3.ZERO
	var part := since / JOIN_TIME
	var away := _thrown_from - start
	var drift := (_thrown_speed - velocity) * JOIN_TIME
	return away * (1.0 + 2.0 * part) * (1.0 - part) * (1.0 - part) + drift * part * (1.0 - part) * (1.0 - part)


func _pose() -> void:
	var flying := (_upright.basis.inverse() * Basis(Vector3.UP, _wind_angle)).orthonormalized()
	if not _fallen:
		transform = _upright
		flag.basis = flying
		_place_pile()
		return
	# Ngã nhanh dần như vật thật.
	var progress := _fall_time / FALL_TIME
	transform = _tipped(_lie_angle * progress * progress)
	# Lúc đứng giữa máy có thể chìm trong gờ đất; trồi lên dần, không nảy.
	transform.origin.y += _gap(_upright) * (1.0 - progress)
	# Ống gió xoay dần rồi xẹp bẹt theo mặt đất, không cắm xuống.
	var up := Vector3.UP.rotated(_fall_axis, -_lie_angle)
	flag.basis = flying.slerp(Basis(_fall_axis, up.cross(_fall_axis), up), progress) \
		* Basis.from_scale(Vector3(1, 1, lerpf(1.0, 0.15, progress)))
	_place_pile()


## Đống đá là con của máy nhưng nằm theo mặt đất, không nghiêng, không ngã theo máy.
func _place_pile() -> void:
	if _shape.pile != null:
		_shape.pile.transform = transform.affine_inverse() * _pile


func _pile_pose(xz: Vector2, yaw: float) -> Transform3D:
	var at := xz + PILE_AT.rotated(yaw)
	var slope := Vector2(
		_field.height_at(at.x + PILE_REACH, at.y) - _field.height_at(at.x - PILE_REACH, at.y),
		_field.height_at(at.x, at.y + PILE_REACH) - _field.height_at(at.x, at.y - PILE_REACH)) / (2.0 * PILE_REACH)
	var lean := Quaternion(Vector3.UP, Vector3(-slope.x, 1, -slope.y).normalized())
	return Transform3D(Basis(lean) * Basis(Vector3.UP, -yaw), Vector3(at.x, _field.height_at(at.x, at.y), at.y))


## Tư thế khi đã quay `angle` quanh cạnh đế, rồi nâng hạ cho vừa chạm đất.
func _tipped(angle: float) -> Transform3D:
	var turned := _upright.basis * Basis(_fall_axis, angle)
	var pose := Transform3D(turned, _upright * _hinge - turned * _hinge)
	pose.origin.y -= _gap(pose)
	return pose


## Khoảng hở nhỏ nhất giữa máy ở tư thế `pose` và mặt đất; âm là chìm.
func _gap(pose: Transform3D) -> float:
	var gap := INF
	for point in _contacts:
		var p := pose * point
		gap = minf(gap, p.y - _field.height_at(p.x, p.z))
	return gap


## Máy nằm yên ở góc có trọng tâm thấp nhất, kể từ lúc trọng tâm đã vượt qua cạnh đế.
func _find_lie_angle() -> float:
	var lowest := INF
	# Ngã ngược dốc thì trọng tâm còn phải leo qua đỉnh; trước đó chưa phải chỗ nằm.
	var climbing := true
	var before := INF
	var deg := rad_to_deg(atan2(_hinge.length(), _shape.mass_center.y))
	var best := deg_to_rad(deg)
	while deg <= LIE_TO_DEG:
		var height := (_tipped(deg_to_rad(deg)) * _shape.mass_center).y
		climbing = climbing and (is_inf(before) or height >= before)
		before = height
		if climbing or height < lowest:
			lowest = height
			best = deg_to_rad(deg)
		deg += LIE_STEP_DEG
	return best
