class_name GrassView
extends Node3D
## Cỏ ngắn trên bàn, vẽ gộp theo ô 32 × 32 m: gần thì nhiều lá mảnh, xa thì ít lá. Sát camera có thêm thảm cỏ
## rất thấp và dày phủ kín mặt đất. Chỗ mọc cố định theo số gốc riêng; độ cao, và chỗ nào mất cỏ, do shader đọc từ các ảnh của TerrainView.

const CELL := 32
const PER_CELL := 640
const SEED := 9
## Không bụi nào gần tâm máy hơn mức này, mét.
const MACHINE_CLEAR := 7.0
## Tầm nhìn của bụi nhiều lá và bụi ít lá, mét, tính tới giữa ô.
const NEAR_REACH := 36.0
const FAR_REACH := 100.0
## Mỗi mức: số lá và nửa bề ngang một lá, mét.
const NEAR_BLADES := 22
const NEAR_WIDTH := 0.014
const FAR_BLADES := 9
const FAR_WIDTH := 0.035
## Cỡ bụi: đa số nhỏ, một phần là bụi lớn.
const SMALL := Vector2(0.5, 1.1)
const LARGE := Vector2(1.2, 1.6)
const LARGE_SHARE := 0.12
## Thảm cỏ: vài mẫu rải dùng chung cho mọi ô, mỗi mảng rộng chừng CARPET_WIDE mét có nhiều lá thấp rải đều.
const CARPET_CELL := 8
const CARPET_MATS := 250
const CARPET_PATTERNS := 4
const CARPET_REACH := 22.0
const CARPET_WIDE := 1.1
const CARPET_BLADES := 72
const CARPET_HEIGHT := Vector2(0.12, 0.3)
const LOW := Color("2c3719")
const HIGH := Color("56642f")
const DRY := Color("766d42")
const SHADER := preload("res://shaders/tuft.gdshader")

var _material := ShaderMaterial.new()
var _carpet_material := ShaderMaterial.new()
var _near: ArrayMesh
var _far: ArrayMesh
var _spots := PackedVector2Array()
var _terrain: TerrainView
## Chỗ các máy lúc dựng; ván sau máy vẫn ở đó thì khỏi rải lại.
var _machines := PackedVector2Array()


func _init() -> void:
	for material: ShaderMaterial in [_material, _carpet_material]:
		material.shader = SHADER
		material.set_shader_parameter("low", LOW)
		material.set_shader_parameter("high", HIGH)
		material.set_shader_parameter("dry", DRY)
	_material.set_shader_parameter("reach", FAR_REACH)
	_carpet_material.set_shader_parameter("reach", CARPET_REACH)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_near = _tuft(NEAR_BLADES, NEAR_WIDTH, rng, _material)
	_far = _tuft(FAR_BLADES, FAR_WIDTH, rng, _material)


func setup(terrain: TerrainView, machines: Array[MachineState]) -> void:
	_terrain = terrain
	terrain.share_maps(_material)
	terrain.share_maps(_carpet_material)
	var places := PackedVector2Array()
	for machine in machines:
		places.append(machine.xz)
	if not _spots.is_empty() and places == _machines:
		return
	_machines = places
	_spots.clear()
	for child in get_children():
		child.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for cz in (TerrainField.SIZE_Z - 1) / CELL:
		for cx in (TerrainField.SIZE_X - 1) / CELL:
			_add_cell(Vector2(cx, cz) * CELL, rng)
	_lay_carpet(rng)


func set_high(high: bool) -> void:
	visible = high


## Gốc (x, z) của mọi bụi, kể cả bụi mà shader làm rạp mất.
func spots() -> PackedVector2Array:
	return _spots


func _add_cell(corner: Vector2, rng: RandomNumberGenerator) -> void:
	var near_by: Array[Vector2] = []
	var cell := Rect2(corner, Vector2.ONE * CELL)
	for machine in _machines:
		if cell.grow(MACHINE_CLEAR).has_point(machine):
			near_by.append(machine)
	var data := PackedFloat32Array()
	for i in PER_CELL:
		# Lấy đủ số ngẫu nhiên trước khi loại, để máy ở đâu thì các bụi khác vẫn đứng yên.
		var at := Vector2(rng.randf(), rng.randf()) * CELL
		var turn := rng.randf() * TAU
		var span := LARGE if rng.randf() < LARGE_SHARE else SMALL
		var size := rng.randf_range(span.x, span.y)
		if near_by.any(func(machine: Vector2) -> bool: return machine.distance_to(corner + at) < MACHINE_CLEAR):
			continue
		var c := cos(turn) * size
		var s := sin(turn) * size
		# Ba hàng của Transform3D, theo thứ tự MultiMesh.buffer cần.
		data.append_array([c, 0.0, s, at.x, 0.0, size, 0.0, 0.0, -s, 0.0, c, at.y])
		_spots.append(corner + at)
	_show(_batch(_near, data), corner, CELL, 0.0, NEAR_REACH)
	_show(_batch(_far, data), corner, CELL, NEAR_REACH, FAR_REACH)


## Thảm cỏ quanh máy cũng có, chỉ rạp dần theo bãi trống mà TerrainView đã đánh dấu.
func _lay_carpet(rng: RandomNumberGenerator) -> void:
	var mat := _mat(rng)
	var patterns: Array[MultiMesh] = []
	for k in CARPET_PATTERNS:
		var data := PackedFloat32Array()
		for i in CARPET_MATS:
			var at := Vector2(rng.randf(), rng.randf()) * CARPET_CELL
			var side := Vector2.from_angle(rng.randf() * TAU)
			data.append_array([side.x, 0.0, side.y, at.x, 0.0, rng.randf_range(0.7, 1.3), 0.0, 0.0, -side.y, 0.0, side.x, at.y])
		patterns.append(_batch(mat, data))
	for z in (TerrainField.SIZE_Z - 1) / CARPET_CELL:
		for x in (TerrainField.SIZE_X - 1) / CARPET_CELL:
			_show(patterns[rng.randi() % CARPET_PATTERNS], Vector2(x, z) * CARPET_CELL, CARPET_CELL, 0.0, CARPET_REACH)


static func _batch(mesh: Mesh, data: PackedFloat32Array) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = data.size() / 12
	batch.buffer = data
	return batch


func _show(batch: MultiMesh, corner: Vector2, wide: int, from: float, until: float) -> void:
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.position = Vector3(corner.x, 0, corner.y)
	instance.custom_aabb = _terrain.box_of(corner, wide)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_begin = from
	instance.visibility_range_end = until
	add_child(instance)


## Bụi cỏ cao 0,28 tới 0,72 m trước khi nhân cỡ; mỗi lá thắt dần và cong ra ngoài.
func _tuft(blades: int, width: float, rng: RandomNumberGenerator, material: Material) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in blades:
		var angle := TAU * i / blades + rng.randf() * 0.6
		var out := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3(-out.z, 0, out.x) * width
		var root := out * rng.randf_range(0.0, 0.16)
		var height := rng.randf_range(0.28, 0.72)
		var lean := rng.randf_range(0.06, 0.34)
		var middle := root + out * lean * 0.35 + Vector3.UP * height * 0.6
		var k := vertices.size()
		vertices.append_array([root - side, root + side, middle - side * 0.8, middle + side * 0.8,
			root + out * lean + Vector3.UP * height])
		indices.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2, k + 2, k + 3, k + 4])
	return _mesh(vertices, indices, material)


## Một mảng của thảm: mỗi lá là một tam giác, rải đều trong hình tròn.
func _mat(rng: RandomNumberGenerator) -> ArrayMesh:
	var vertices := PackedVector3Array()
	for i in CARPET_BLADES:
		var out := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * CARPET_WIDE * 0.5
		var root := Vector3(out.x, 0, out.y)
		var turn := Vector2.from_angle(rng.randf() * TAU)
		var side := Vector3(turn.x, 0, turn.y) * rng.randf_range(0.009, 0.016)
		var height := rng.randf_range(CARPET_HEIGHT.x, CARPET_HEIGHT.y)
		var lean := Vector3(-turn.y, 0, turn.x) * height * rng.randf_range(-0.5, 0.5)
		vertices.append_array([root - side, root + side, root + lean + Vector3.UP * height])
	return _mesh(vertices, PackedInt32Array(range(vertices.size())), _carpet_material)


static func _mesh(vertices: PackedVector3Array, indices: PackedInt32Array, material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh
