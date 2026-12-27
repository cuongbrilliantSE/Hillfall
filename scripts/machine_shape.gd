class_name MachineShape
extends Node3D
## Phần hình khối của một loại máy, các số đo để ngã, và nhịp vung rồi lên đạn.
## Mặc định quay về +x, gốc ở giữa chân máy.

enum Stage { LOADED, SWINGING, SHOT, RELOADING }

const STONE := Color("b9b4a8")
## Xa hơn mức này thì hiện bản nhẹ; quãng đệm để không đổi qua đổi lại.
const FAR := 140.0
const FAR_MARGIN := 3.0
## Tự lên đạn mất chừng này giây; bị giục thì phần còn lại không quá HURRY_TIME.
const RELOAD_TIME := 6.0
const HURRY_TIME := 0.36

## Mép đế cách tâm: dọc theo hướng bắn và ngang.
var base_along: float
var base_across: float
var mass_center: Vector3
## Đỉnh cột cờ.
var pole_top: Vector3
## Đống đá chờ, nằm trên đất chứ không theo máy; ballista không có.
var pile: Node3D
## Hai bánh nan của tời, trái trước; ballista không có.
var wheels: Array[Node3D] = []
## Bốn bánh gỗ để kéo máy đi, và bán kính của chúng.
var road_wheels: Array[Node3D] = []
var road_radius := 0.7
## Phần đủ → bản nhẹ thay nó khi nhìn xa.
var light_of: Dictionary[MeshInstance3D, MeshInstance3D] = {}

var _stage := Stage.LOADED
var _swung := 0.0
## Phần cú vung đã trôi qua trong lúc còn chờ lên đạn nốt.
var _waited := 0.0
var _reload := 1.0
var _reload_speed := 1.0 / RELOAD_TIME


## Đặt mô hình `model` vào máy. Các phần lấy bằng đường dẫn "Model/Tên phần".
## `twins`: phần đủ → bản nhẹ thay nó khi nhìn xa.
func _add_model(model: String, twins: Dictionary[NodePath, NodePath]) -> void:
	var root := ModelLibrary.instance(model)
	root.name = "Model"
	add_child(root)
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for surface in node.mesh.get_surface_count():
			var surface_name := node.mesh.surface_get_material(surface).resource_name
			node.set_surface_override_material(surface, Surfaces.material(StringName(surface_name)))
	for near in twins:
		var full: MeshInstance3D = root.get_node(near)
		var light: MeshInstance3D = root.get_node(twins[near])
		light.visibility_range_begin = FAR
		light.visibility_range_begin_margin = FAR_MARGIN
		# Bản đủ ẩn đúng lúc bản nhẹ hiện, không hở và không chồng. Đặt thẳng ở RenderingServer vì
		# thuộc tính visibility_parent của nút lan xuống nút con, mà bản nhẹ là con của bản đủ.
		RenderingServer.instance_set_visibility_parent(full.get_instance(), light.get_instance())
		light_of[full] = light


## Bốn bánh gỗ ở `alongs` (dọc) và hai bên `across`.
func _add_road_wheels(alongs: Array[float], across: float, radius: float) -> void:
	road_radius = radius
	for along in alongs:
		for side: float in [-1.0, 1.0]:
			var wheel := Node3D.new()
			wheel.position = Vector3(along, radius, side * across)
			add_child(wheel)
			_add_drum(wheel, radius, 0.26, &"wood_pale")
			_add_drum(wheel, radius * 1.02, 0.1, &"iron")
			_add_drum(wheel, radius * 0.26, 0.44, &"wood")
			road_wheels.append(wheel)


static func _add_drum(wheel: Node3D, radius: float, wide: float, surface: StringName) -> void:
	var drum := CylinderMesh.new()
	drum.top_radius = radius
	drum.bottom_radius = radius
	drum.height = wide
	drum.radial_segments = 18
	drum.rings = 1
	drum.material = Surfaces.material(surface)
	var instance := MeshInstance3D.new()
	instance.mesh = drum
	instance.rotation.x = PI * 0.5
	instance.visibility_range_end = FAR * 1.6
	wheel.add_child(instance)


## Các điểm quanh vành bánh, mép ngoài.
func wheel_rims() -> PackedVector3Array:
	var points := PackedVector3Array()
	for wheel in road_wheels:
		for k in 8:
			points.append(wheel.position + Vector3(road_radius, 0, 0).rotated(Vector3.BACK, TAU * k / 8.0)
				+ Vector3(0, 0, 0.22 * signf(wheel.position.z)))
	return points


## Bánh lăn `metres` mét về phía trước; cọc đã nhổ thì không cắm lại.
func roll(metres: float) -> void:
	(get_node(^"Model/Stakes") as Node3D).visible = false
	for wheel in road_wheels:
		wheel.rotation.z -= metres / road_radius


## 0 là đã lên đạn, 1 là lúc thả đạn. Máy đang lên đạn thì làm nốt cho nhanh rồi mới vung,
## cú vung dồn vào phần thời gian còn lại.
func set_swing(progress: float) -> void:
	if progress <= 0.0:
		load_now()
		return
	if _stage == Stage.SHOT:
		if progress >= 1.0:
			return
		load_now()
	elif _stage == Stage.RELOADING:
		if progress < 1.0:
			finish_reload()
			_waited = progress
			return
		load_now()
	var wanted := maxf(0.0, (progress - _waited) / (1.0 - _waited))
	if wanted < _swung:
		load_now()
	_stage = Stage.SWINGING
	_swing(_swung, wanted, (wanted - _swung) * swing_time())
	_swung = wanted
	if _swung >= 1.0:
		_stage = Stage.SHOT
		_reload = 0.0
		_let_go()


## Về ngay thế đã lên đạn.
func load_now() -> void:
	_stage = Stage.LOADED
	_swung = 0.0
	_waited = 0.0
	_reload = 1.0
	_show_loaded()


## Bắt đầu tự lên đạn; máy chưa bắn thì không có gì để làm.
func start_reload() -> void:
	if _stage == Stage.SHOT:
		_stage = Stage.RELOADING
		_waited = 0.0
		_reload_speed = 1.0 / RELOAD_TIME
		_start_winding()


## Giục máy đang lên đạn.
func finish_reload() -> void:
	if _stage == Stage.RELOADING:
		_reload_speed = maxf(_reload_speed, (1.0 - _reload) / HURRY_TIME)


## 0 là vừa bắn, 1 là đã lên đạn.
func reload_progress() -> float:
	return _reload


func stage() -> Stage:
	return _stage


## Cú vung kéo dài mấy giây, tính cả phần bị dồn.
func swing_time() -> float:
	return ShotDirector.RELEASE_TIME * (1.0 - _waited)


## Còn phần nào tự chuyển động không; không thì khỏi gọi step().
func moving() -> bool:
	return _stage == Stage.RELOADING


## Cho các phần tự chuyển động chạy thêm `delta` giây.
func step(delta: float) -> void:
	if _stage != Stage.RELOADING:
		return
	_reload = minf(_reload + delta * _reload_speed, 1.0)
	if _reload < 1.0:
		_wind(_reload, delta)
		return
	_stage = Stage.LOADED
	_swung = 0.0
	_show_loaded()


## Chỗ của viên đạn trên máy, tọa độ của máy.
func pouch() -> Vector3:
	return Vector3.ZERO


## Viên đá sắp nạp đang ở trong tay người, chỗ `at` theo tọa độ của máy; `shown` là có vẽ nó không.
func carry_stone(_at: Vector3, _shown: bool) -> void:
	pass


## Bán kính viên đạn đang vẽ trên máy, mét.
func stone_radius() -> float:
	return 0.0


## Tốc độ của viên đạn trên máy, m/s.
func pouch_velocity() -> Vector3:
	return Vector3.ZERO


func set_elevation(_deg: float) -> void:
	pass


## Viên đạn đặt sẵn trên máy trông theo loại đang chọn.
func set_shell(_kind: Shell.Kind) -> void:
	pass


## Máy bắt đầu đổ: cọc dưới chân không được chĩa ra ngoài, dây và đá rơi mất.
func collapse() -> void:
	(get_node(^"Model/Stakes") as Node3D).visible = false


## Các điểm có thể chạm đất khi ngã.
func contact_points() -> PackedVector3Array:
	return PackedVector3Array()


func _show_loaded() -> void:
	pass


## Vung từ mốc `from` tới `to` trong `seconds` giây.
func _swing(_from: float, _to: float, _seconds: float) -> void:
	pass


## Đạn vừa rời máy.
func _let_go() -> void:
	pass


func _start_winding() -> void:
	pass


## Lên đạn tới mốc `progress`, sau khung trước `delta` giây.
func _wind(_progress: float, _delta: float) -> void:
	pass
