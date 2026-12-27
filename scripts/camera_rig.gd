class_name CameraRig
extends Node3D
## Camera xoay quanh một điểm, có thể bám theo đạn rồi trở về chỗ cũ, hoặc chuyển êm sang máy khác.

const PITCH_MIN := 15.0
const PITCH_MAX := 80.0
const DISTANCE_MIN := 30.0
const DISTANCE_MAX := 500.0
const FOLLOW_DISTANCE := 75.0
const CLEARANCE := 3.0
const DEG_PER_PIXEL := 0.25
const SMOOTHING := 6.0
## Thời gian chuyển sang sau lưng một máy khác, giây.
const TURN_TIME := 0.8
## Dò xem đất có che điểm nhìn: bắt đầu từ mét thứ mấy, mỗi lần ngẩng thêm mấy độ.
## Ngó theo đạn thì lệch khỏi máy mình không quá góc này, để máy vẫn trong khung.
const WATCH_MAX := deg_to_rad(15.0)
## Khi ngó đạn thì đứng cách máy mình chừng này, mét.
const WATCH_DISTANCE := 58.0
const SIGHT_START := 3.0
const SIGHT_PITCH_STEP := 2.0

## Hướng nhìn trên mặt đất, cùng quy ước với hướng bắn.
var yaw := 0.0
var pitch := 24.0
var distance := 110.0
var pivot := Vector3.ZERO

var _field: TerrainField
var _camera := Camera3D.new()
var _following := false
var _shown_pivot := Vector3.ZERO
var _shown_distance := 110.0
var _follow_pivot := Vector3.ZERO
var _follow_distance := FOLLOW_DISTANCE
## Lần chuyển máy đang dở: tiến độ 0..1, điểm nhìn lúc đầu, và phần hướng còn thiếu lúc đầu (độ).
var _turn := 1.0
var _turn_from := Vector3.ZERO
var _turn_yaw := 0.0
## Viên đạn đang bay tới mà camera ngó theo, và phần đã ngó sang (0..1).
var _incoming := Vector3.ZERO
var _watching := false
var _watch_share := 0.0
## Phần ngẩng thêm ngoài góc người chơi chọn, để đất không che điểm nhìn.
var _lift := 0.0


func setup(field: TerrainField) -> void:
	_field = field
	_camera.fov = 50.0
	_camera.near = 0.5
	_camera.far = 2000.0
	add_child(_camera)
	# Không dùng make_current(): lúc này rig có thể chưa ở trong cây cảnh.
	_camera.current = true
	_shown_pivot = pivot
	_shown_distance = distance
	_turn = 1.0
	_lift = _needed_lift()
	_place()


## Chuyển êm tới chỗ nhìn quanh `new_pivot` theo hướng `new_yaw`, thôi bám đạn.
func look_from(new_pivot: Vector3, new_yaw: float) -> void:
	stop_follow()
	_turn_yaw = wrapf(shown_yaw() - new_yaw, -180.0, 180.0)
	_turn_from = _shown_pivot
	_turn = 0.0
	pivot = new_pivot
	yaw = new_yaw


## Dời điểm nhìn theo máy đang đi, giữ nguyên hướng.
func shift(new_pivot: Vector3) -> void:
	pivot = new_pivot


## Ở yên sau máy mình mà ngó về phía viên đạn ở `at`, sao cho thấy cả hai.
func watch(at: Vector3) -> void:
	_watching = true
	_incoming = at


func stop_watch() -> void:
	_watching = false


## Hướng đang hiện trên màn hình; khác `yaw` khi đang chuyển máy.
func shown_yaw() -> float:
	return yaw + _turn_yaw * (1.0 - smoothstep(0.0, 1.0, _turn))


func orbit(delta_px: Vector2) -> void:
	yaw = wrapf(yaw + delta_px.x * DEG_PER_PIXEL, -180.0, 180.0)
	var before := pitch
	var shown := before + _lift
	pitch = clampf(pitch + delta_px.y * DEG_PER_PIXEL, PITCH_MIN, PITCH_MAX)
	if pitch > before:
		# Kéo lên khi đang bị đẩy lên: góc đang hiện đứng yên tới khi người chơi vượt qua nó.
		_lift = maxf(0.0, shown - pitch)
	elif pitch < before:
		# Kéo xuống: theo tay, nhưng dừng ở góc đất còn che (đã ở dưới góc đó thì đứng yên).
		var lowest := minf(shown, pitch + _needed_lift())
		_lift = maxf(shown + (pitch - before), lowest) - pitch


func zoom(steps: int) -> void:
	var factor := pow(1.12, steps)
	if _following:
		_follow_distance = clampf(_follow_distance * factor, DISTANCE_MIN, DISTANCE_MAX)
	else:
		distance = clampf(distance * factor, DISTANCE_MIN, DISTANCE_MAX)


func follow(at: Vector3) -> void:
	_following = true
	_follow_pivot = at


func stop_follow() -> void:
	_following = false
	_follow_distance = FOLLOW_DISTANCE


## Góc ngẩng nhỏ nhất từ `pitch` trở lên, tối đa PITCH_MAX, để đất không che điểm nhìn.
func clear_pitch(pivot: Vector3, yaw: float, pitch: float, distance: float) -> float:
	var candidate := pitch
	while candidate < PITCH_MAX and _blocked(pivot, yaw, candidate, distance):
		candidate = minf(candidate + SIGHT_PITCH_STEP, PITCH_MAX)
	return candidate


func _blocked(pivot: Vector3, yaw: float, pitch: float, distance: float) -> bool:
	var back := -Ballistics.direction(-pitch, yaw)
	var d := SIGHT_START
	while d <= distance:
		var p := pivot + back * d
		if p.y < _field.height_at(p.x, p.z):
			return true
		d += 1.0
	return false


func _needed_lift() -> float:
	return clear_pitch(_shown_pivot, shown_yaw(), pitch, _shown_distance) - pitch


func _process(delta: float) -> void:
	var weight := 1.0 - exp(-SMOOTHING * delta)
	var turning := _turn < 1.0
	_turn = minf(_turn + delta / TURN_TIME, 1.0)
	if turning and not _following:
		_shown_pivot = _turn_from.lerp(pivot, smoothstep(0.0, 1.0, _turn))
	else:
		_shown_pivot = _shown_pivot.lerp(_follow_pivot if _following else pivot, weight)
	_shown_distance = lerpf(_shown_distance, _follow_distance if _following else (WATCH_DISTANCE if _watching else distance), weight)
	_lift = lerpf(_lift, _needed_lift(), weight)
	_watch_share = lerpf(_watch_share, 1.0 if _watching else 0.0, weight)
	_place()


func _place() -> void:
	var shown_pitch := minf(pitch + _lift, PITCH_MAX)
	var at := _shown_pivot - Ballistics.direction(-shown_pitch, shown_yaw()) * _shown_distance
	at.y = maxf(at.y, _field.height_at(at.x, at.z) + CLEARANCE)
	# look_at() đòi node phải ở trong cây cảnh, nên tự dựng transform (rig đặt ở gốc).
	var look := (_shown_pivot - at).normalized()
	if _watch_share > 0.01:
		var toward := (_incoming - at).normalized()
		var apart := look.angle_to(toward)
		if apart > 0.01:
			look = look.slerp(toward, minf(0.5, WATCH_MAX / apart) * _watch_share)
	_camera.transform = Transform3D(Basis.looking_at(look), at)
