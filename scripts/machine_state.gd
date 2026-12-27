class_name MachineState
extends RefCounted
## Một máy bắn: phe, loại, độ bền, thông số ngắm và thế đứng trên đất biến dạng
## (lún, nghiêng, kê lại, đổ). Không vẽ gì.

enum Kind { TREBUCHET, BALLISTA }
enum Side { BLUE, RED }

## Bốn chân cách tâm máy, mét: dọc theo hướng bắn và ngang.
const FOOT_ALONG := 3.0
const FOOT_ACROSS := 1.9
## Nghiêng ít hơn mức này coi như thăng bằng.
const BALANCED_DEG := 0.05
## Bốn chân: x theo hướng đặt máy, y sang bên phải. Chân không xoay theo hướng ngắm.
const FEET: Array[Vector2] = [
	Vector2(FOOT_ALONG, -FOOT_ACROSS), Vector2(FOOT_ALONG, FOOT_ACROSS),
	Vector2(-FOOT_ALONG, -FOOT_ACROSS), Vector2(-FOOT_ALONG, FOOT_ACROSS)]

var xz: Vector2
var kind: Kind
# Ghi đủ tên lớp: Godot có sẵn một enum Side khác.
var side: MachineState.Side
## Số thứ tự trong phe, từ 1.
var number: int
## Hướng đặt máy, độ; 0 là +x, số dương về +z.
var facing: float
## Hướng đang quay: hướng đặt máy cộng góc ngắm.
var yaw: float:
	get: return facing + aim.yaw
	set(_value): push_error("MachineState.yaw chỉ đọc; hãy gán facing hoặc aim.yaw")
var aim: AimState
var health: float
## Số phát đã giật.
var shots := 0
var standing := true
## Kíp còn mệt vì vừa né tới hết vòng này.
var tired_until := 0
## Tấm khiên gỗ, mỗi trận một tấm.
var shield_left := true
## Phần chêm: độ dốc (dh/dx, dh/dz) theo trục thế giới, nên xoay máy vẫn đúng.
var shim := Vector2.ZERO

var _field: TerrainField
var _c: Tuning


func _init(at: Vector2, facing_deg: float, field: TerrainField, c: Tuning,
		machine_kind := Kind.TREBUCHET, machine_side := MachineState.Side.BLUE, machine_number := 1) -> void:
	xz = at
	facing = facing_deg
	kind = machine_kind
	side = machine_side
	number = machine_number
	health = c.health_max
	aim = AimState.new(c, kind)
	_field = field
	_c = c
	level()


## Tên hiện ra, ví dụ "Đỏ 4".
func label() -> String:
	return "%s %d" % ["Xanh" if side == MachineState.Side.BLUE else "Đỏ", number]


## Tốc độ đạn rời máy theo thanh lực đang ngắm. Mũi tên không phụ thuộc khối lượng.
func launch_speed(shell: Shell) -> float:
	if kind == Kind.BALLISTA:
		return lerpf(_c.ballista_speed_min, _c.ballista_speed_max, aim.power)
	return Ballistics.launch_speed(aim.counterweight(), shell.mass, _c)


## Độ cao điểm thả đạn so với đất dưới máy.
func release_height() -> float:
	return _c.ballista_release_height if kind == Kind.BALLISTA else _c.release_height


## Các loại đạn máy này bắn được.
func shells() -> Array[Shell.Kind]:
	if kind == Kind.BALLISTA:
		return [Shell.Kind.BOLT]
	return [Shell.Kind.STONE_100, Shell.Kind.STONE_40, Shell.Kind.LIGHT, Shell.Kind.STONE_200]


## Trừ độ bền; hết thì máy bị phá. Máy đã đổ thì thôi.
func take_damage(amount: float) -> void:
	if not standing:
		return
	health = clampf(health - amount, 0.0, health)
	if health == 0.0:
		standing = false


## Đặt máy sang chỗ khác. Phần chêm để lại chỗ cũ, nên máy nghiêng theo đất chỗ mới.
func move_to(at: Vector2) -> void:
	xz = at
	shim = Vector2.ZERO


## Máy hỏng nặng thì gãy bánh: đi chậm và không né được.
func is_hurt() -> bool:
	return health < _c.hurt_health


## Độ dốc (dh/dx, dh/dz) của mặt phẳng khớp qua bốn chân. Xoay hướng ngắm không làm nó đổi.
func ground_gradient() -> Vector2:
	return gradient_at(xz)


## Độ dốc dưới bốn chân nếu máy đứng ở `at`.
func gradient_at(at: Vector2) -> Vector2:
	var along := 0.0
	var across := 0.0
	for foot in FEET:
		var spot := at + foot.rotated(deg_to_rad(facing))
		var height := _field.height_at(spot.x, spot.y)
		along += height * foot.x
		across += height * foot.y
	var slope := Vector2(along / (4.0 * FOOT_ALONG * FOOT_ALONG), across / (4.0 * FOOT_ACROSS * FOOT_ACROSS))
	return slope.rotated(deg_to_rad(facing))


## Độ cao trung bình của đất dưới bốn chân, là chỗ đặt máy khi vẽ.
func ground_height() -> float:
	var total := 0.0
	for foot in FEET:
		total += _foot_height(foot)
	return total / 4.0


## Hộp va đạn: nghiêng và quay theo máy, đáy ở chân máy.
func hit_box() -> HitBox:
	var size := _c.ballista_box if kind == Kind.BALLISTA else _c.trebuchet_box
	var pose := Transform3D(basis(), Vector3(xz.x, ground_height(), xz.y))
	return HitBox.new(pose, AABB(Vector3(-size.x / 2.0, 0.0, -size.z / 2.0), size))


## Độ nghiêng còn lại của máy: độ dốc đất trừ phần chêm.
func tilt() -> Vector2:
	return ground_gradient() - shim


## Hướng của máy để vẽ: +x là phía trước, +y vuông góc sàn máy, +z là bên phải.
func basis() -> Basis:
	return _lean() * Basis(Vector3.UP, -deg_to_rad(yaw))


func fire_direction(elevation_deg: float) -> Vector3:
	return _lean() * Ballistics.direction(elevation_deg, yaw)


## Dương là ngửa ra sau.
func tilt_forward_deg() -> float:
	return rad_to_deg(atan(tilt().dot(_forward())))


## Dương là nghiêng sang phải người bắn.
func tilt_side_deg() -> float:
	return rad_to_deg(atan(-tilt().dot(_right())))


func is_balanced() -> bool:
	return absf(tilt_forward_deg()) < BALANCED_DEG and absf(tilt_side_deg()) < BALANCED_DEG


## Chêm cho máy thăng bằng. Đất dốc quá hoặc máy đã đổ thì không kê được.
func level() -> bool:
	var gradient := ground_gradient()
	if not standing or _slope_deg(gradient) > _c.level_max_deg:
		return false
	shim = gradient
	return true


## Một phát bắn: máy giật làm lún đất rồi rung cho tơi. `power` từ 0 đến 1.
## Ballista giật bằng một phần trebuchet ở lực tối đa; thanh lực chỉ đổi độ rung.
func recoil(power: float) -> void:
	var counterweight := lerpf(_c.counterweight_min, _c.counterweight_max, power)
	var strength := 1.0
	if kind == Kind.BALLISTA:
		counterweight = _c.counterweight_max
		strength = _c.ballista_recoil
	var pressure := strength * (_c.machine_mass + 2.0 * counterweight) * _c.gravity / _c.footprint_area
	var sink := pressure / _stiffness()
	if shots > 0:
		sink *= _c.repeat_sink
	_field.press(xz, yaw, sink)
	_field.shake(xz, strength * _c.shake_amount * power, _c.shake_radius)
	shots += 1


## Đất dưới chân dốc quá thì đổ, chêm không cứu được. Trả true nếu máy đã đổ.
func check_topple() -> bool:
	if _slope_deg(ground_gradient()) > _c.topple_deg:
		standing = false
	return not standing


## Phía trước theo hướng đang ngắm.
func _forward() -> Vector2:
	return Vector2.from_angle(deg_to_rad(yaw))


## Bên phải người bắn (yaw 0 thì là +z).
func _right() -> Vector2:
	return Vector2.from_angle(deg_to_rad(yaw + 90.0))


## Vị trí (x, z) của một chân trên bản đồ.
func _foot_xz(foot: Vector2) -> Vector2:
	return xz + foot.rotated(deg_to_rad(facing))


func _foot_height(foot: Vector2) -> float:
	var at := _foot_xz(foot)
	return _field.height_at(at.x, at.y)


## Phép quay từ trục đứng tới pháp tuyến sàn máy.
func _lean() -> Basis:
	var lean := tilt()
	return Basis(Quaternion(Vector3.UP, Vector3(-lean.x, 1.0, -lean.y).normalized()))


## Nền đá cứng hẳn; đất thì mềm dần theo độ tơi trung bình bốn chân.
func _stiffness() -> float:
	if _field.soil_depth_at(xz.x, xz.y) == 0.0:
		return _c.stiffness_rock
	var loose := 0.0
	for foot in FEET:
		var at := _foot_xz(foot)
		loose += _field.looseness_at(at.x, at.y)
	return lerpf(_c.stiffness_grass, _c.stiffness_loose, loose / 4.0)


func _slope_deg(gradient: Vector2) -> float:
	return rad_to_deg(atan(gradient.length()))
