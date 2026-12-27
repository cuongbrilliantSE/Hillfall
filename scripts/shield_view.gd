class_name ShieldView
extends Node3D
## Tấm khiên gỗ dựng trước máy, hoặc màn chắn lớn hơn che thành: các ván đứng và hai thanh giằng. Dựng dần lên, vỡ thì ván văng ra.

const PLANK := Vector3(0.16, 4.2, 0.62)
## Lúc dựng xong còn ngả về phía máy chừng này độ.
const LEAN_DEG := 12.0
const FLY_TIME := 1.6

var _planks: int
var _parts: Array[MeshInstance3D] = []
var _homes: Array[Transform3D] = []
var _speeds := PackedVector3Array()
var _spins := PackedVector3Array()
## Số giây còn bay của các mảnh; 0 là khiên còn nguyên.
var _flying := 0.0


func _init(planks := 9, plank := PLANK) -> void:
	visible = false
	_planks = planks
	for i in planks:
		var tall := 1.0 - 0.06 * absf(sin(i * 2.3))
		_add(Vector3(plank.x, plank.y * tall, plank.z * 0.94), Vector3(0, plank.y * tall * 0.5, (i - (planks - 1) * 0.5) * plank.z), &"planks")
	for part: float in [0.21, 0.71]:
		_add(Vector3(plank.x * 1.25, plank.y * 0.062, planks * plank.z), Vector3(-plank.x * 1.12, plank.y * part, 0), &"wood")


func _add(size: Vector3, at: Vector3, surface: StringName) -> void:
	var box := BoxMesh.new()
	box.size = size
	box.material = Surfaces.material(surface)
	var part := MeshInstance3D.new()
	part.mesh = box
	part.position = at
	add_child(part)
	_parts.append(part)
	_homes.append(part.transform)


## Khiên đứng ở `at`, mặt quay về `way`; `part` là đã dựng tới đâu, 0 còn nằm trên đất.
func raise(at: Vector2, way: Vector2, part: float, field: TerrainField) -> void:
	_flying = 0.0
	for i in _parts.size():
		_parts[i].transform = _homes[i]
	visible = true
	var lean := lerpf(88.0, LEAN_DEG, smoothstep(0.0, 1.0, part))
	transform = Transform3D(Basis(Vector3.UP, -way.angle()) * Basis(Vector3.BACK, deg_to_rad(lean)),
		Vector3(at.x, field.height_at(at.x, at.y) - 0.1, at.y))


func put_away() -> void:
	visible = false
	_flying = 0.0


## Ván văng về phía máy và ra hai bên. Chỉ là hình, nên hướng văng lấy theo thứ tự ván.
func shatter() -> void:
	if not visible:
		return
	_flying = FLY_TIME
	_speeds.clear()
	_spins.clear()
	for i in _parts.size():
		var side := (i - (_planks - 1) * 0.5) * 1.3
		_speeds.append(Vector3(-4.0 - 3.0 * absf(sin(i * 1.7)), 4.0 + 3.0 * absf(cos(i * 2.1)), side))
		_spins.append(Vector3(sin(i * 3.1), cos(i * 1.3), sin(i * 0.7 + 1.0)) * 7.0)


func _process(delta: float) -> void:
	if _flying <= 0.0:
		return
	_flying -= delta
	if _flying <= 0.0:
		put_away()
		return
	for i in _parts.size():
		_speeds[i].y -= 9.81 * delta
		_parts[i].position += _speeds[i] * delta
		if _parts[i].position.y < 0.1:
			_parts[i].position.y = 0.1
			_speeds[i] *= 0.6
			continue
		_parts[i].basis = _parts[i].basis * Basis.from_euler(_spins[i] * delta)
