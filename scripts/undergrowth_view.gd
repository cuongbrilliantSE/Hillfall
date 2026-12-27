class_name UndergrowthView
extends Node3D
## Tầng cây thấp: cụm cỏ khắp nơi, dương xỉ và bụi rậm ở mép rừng, cỏ cao và hoa ở bãi trống, gỗ mục trong rừng.
## Chỉ để nhìn. Như GrassView, độ cao và chỗ nào mất do shader đọc từ các ảnh của TerrainView.

const SEED := 33
const MODEL := "undergrowth"
const SHADER := preload("res://shaders/undergrowth.gdshader")
## Cụm cỏ: vài mẫu rải dùng chung cho mọi ô, nên dựng ván mới không tốn gì.
const CLUMP_CELL := 32
const CLUMPS := 420
const CLUMP_PATTERNS := 4
const CLUMP_REACH := 190.0
const CLUMP_SIZE := Vector2(0.4, 1.25)
## Các loại còn lại rải theo ô lớn hơn.
const CELL := 64
const REACH := 170.0
## Số chỗ thử trong mỗi ô lớn.
const TRIES := 620
## Mỗi tảng đá có chừng này cây mọc quanh chân, cách tâm đá mấy mét so với cỡ đá.
const BY_ROCK := 4
## Đỉnh đồi tính tới chừng này phần bán kính đồi.
const HILLTOP := 0.5
const ROCK_RING := Vector2(1.3, 2.4)
const SIZES: Dictionary[StringName, Vector2] = {
	&"tall": Vector2(0.7, 1.3), &"fern": Vector2(0.7, 1.5), &"umbels": Vector2(0.7, 1.1), &"thistles": Vector2(0.7, 1.1),
	&"shrub": Vector2(0.8, 1.9), &"log": Vector2(0.7, 1.4), &"stump": Vector2(0.7, 1.3)}

var _clump_paint := _paint(CLUMP_REACH, 0.35)
var _paint_rest := _paint(REACH, 1.0)
var _meshes: Dictionary[StringName, Mesh] = {}
## Các vật lúc dựng; ván sau vẫn vậy thì khỏi rải lại.
var _items: Array[Dictionary] = []
var _terrain: TerrainView
var _spots: Dictionary[StringName, PackedVector2Array] = {}


## `items` là PropsLayout.build(), `terrain` đã được tô nền rừng theo nó.
func setup(terrain: TerrainView, items: Array[Dictionary], machines: Array[MachineState]) -> void:
	_terrain = terrain
	terrain.share_maps(_clump_paint)
	terrain.share_maps(_paint_rest)
	if not items.is_empty() and items == _items:
		return
	_items = items
	_spots.clear()
	for child in get_children():
		child.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_lay_clumps(rng)
	_lay_rest(rng, TerrainView.forest_image(items, machines).get_data())


## Gốc (x, z) của mọi cây thuộc một loại, trừ cụm cỏ; kể cả cây mà shader làm mất.
func spots(kind: StringName) -> PackedVector2Array:
	return _spots.get(kind, PackedVector2Array())


static func _paint(reach: float, in_shade: float) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = SHADER
	paint.set_shader_parameter("sheet", Surfaces.texture(&"foliage"))
	paint.set_shader_parameter("reach", reach)
	paint.set_shader_parameter("in_shade", in_shade)
	return paint


func _lay_clumps(rng: RandomNumberGenerator) -> void:
	var patterns: Array[MultiMesh] = []
	for k in CLUMP_PATTERNS:
		var data := PackedFloat32Array()
		for i in CLUMPS:
			_push(data, Vector2(rng.randf(), rng.randf()) * CLUMP_CELL, rng.randf() * TAU,
				lerpf(CLUMP_SIZE.x, CLUMP_SIZE.y, pow(rng.randf(), 2.0)))
		patterns.append(_batch(&"clump", data))
	for z in (TerrainField.SIZE_Z - 1) / CLUMP_CELL:
		for x in (TerrainField.SIZE_X - 1) / CLUMP_CELL:
			_show(patterns[rng.randi() % CLUMP_PATTERNS], Vector2(x, z) * CLUMP_CELL, CLUMP_CELL, _clump_paint, CLUMP_REACH)


## `woods` là dữ liệu của TerrainView.forest_image.
func _lay_rest(rng: RandomNumberGenerator, woods: PackedByteArray) -> void:
	var meadow := FastNoiseLite.new()
	meadow.seed = SEED
	meadow.frequency = 0.035
	# [loại, ô] → dữ liệu của lô.
	var lots: Dictionary[Array, PackedFloat32Array] = {}
	var wide := (TerrainField.SIZE_X - 1) / CELL
	var high := (TerrainField.SIZE_Z - 1) / CELL
	for i in TRIES * wide * high:
		var at := Vector2(rng.randf() * wide, rng.randf() * high) * CELL
		var chance := rng.randf()
		var node := Vector2i((at / PropsLayout.WOODS_STEP).round())
		var shade := woods[(node.y * PropsLayout.WOODS_WIDE + node.x) * 2] / 255.0
		var kind := _suited(shade, chance, meadow.get_noise_2dv(at))
		if shade < 0.5 and _on_hilltop(at):
			# Đỉnh đồi trống vì cây cao sẽ che máy: phủ bụi thấp cho khỏi trọc.
			kind = &"shrub" if chance < 0.42 else &"tall" if chance < 0.7 else &"fern" if chance < 0.85 else &""
		if kind != &"":
			_grow(lots, kind, at, rng)
	for item in _items:
		if item.kind in PropsLayout.ROCK_KINDS:
			for k in BY_ROCK:
				var out: Vector2 = Vector2.from_angle(rng.randf() * TAU) * item.size * rng.randf_range(ROCK_RING.x, ROCK_RING.y)
				_grow(lots, [&"fern", &"tall", &"shrub"][rng.randi() % 3], item.at + out, rng)
	for key in lots:
		_show(_batch(key[0], lots[key]), Vector2(key[1]) * CELL, CELL, _paint_rest, REACH)


static func _on_hilltop(at: Vector2) -> bool:
	for hill: Array in BattleMap.HILLS:
		var top := Vector2(hill[0], hill[1])
		if minf(at.distance_to(top), BattleMap.mirror(at).distance_to(top)) < hill[3] * HILLTOP:
			return true
	return false


## Loại cây hợp với chỗ có độ che `shade`; rỗng là để trống. `patch` là nhiễu chia đồng cỏ thành từng đám.
static func _suited(shade: float, chance: float, patch: float) -> StringName:
	if shade > 0.7:
		# Trong rừng kín: dương xỉ từng đám, gỗ mục, gốc cây.
		if chance < 0.05:
			return &"log" if chance < 0.028 else &"stump"
		return &"fern" if chance < 0.4 + patch else &"shrub" if chance > 0.93 else &""
	if shade > 0.06:
		if chance < 0.34:
			return &"fern"
		return &"shrub" if chance < 0.62 else &"tall" if chance < 0.88 else &""
	if patch > 0.16:
		return &"tall" if chance < 0.5 else &"umbels" if chance < 0.62 else &""
	if patch < -0.22:
		return &"thistles" if chance < 0.22 else &"tall" if chance < 0.3 else &"umbels" if chance < 0.36 else &""
	return &"shrub" if chance < 0.018 else &"tall" if chance < 0.09 else &""


func _grow(lots: Dictionary[Array, PackedFloat32Array], kind: StringName, at: Vector2, rng: RandomNumberGenerator) -> void:
	var turn := rng.randf() * TAU
	var size := rng.randf_range(SIZES[kind].x, SIZES[kind].y)
	if at.distance_to(BattleMap.CASTLE) < TerrainView.CASTLE_YARD or BattleMap.mirror(at).distance_to(BattleMap.CASTLE) < TerrainView.CASTLE_YARD:
		return
	if at.x < 1.0 or at.y < 1.0 or at.x > TerrainField.SIZE_X - 2 or at.y > TerrainField.SIZE_Z - 2:
		return
	var cell := Vector2i(at / CELL)
	var key := [kind, cell]
	if key not in lots:
		lots[key] = PackedFloat32Array()
	_push(lots[key], at - Vector2(cell) * CELL, turn, size)
	if kind not in _spots:
		_spots[kind] = PackedVector2Array()
	_spots[kind].append(at)


## Thêm ba hàng của Transform3D, theo thứ tự MultiMesh.buffer cần.
static func _push(data: PackedFloat32Array, at: Vector2, turn: float, size: float) -> void:
	var c := cos(turn) * size
	var s := sin(turn) * size
	data.append_array([c, 0.0, s, at.x, 0.0, size, 0.0, 0.0, -s, 0.0, c, at.y])


func _batch(kind: StringName, data: PackedFloat32Array) -> MultiMesh:
	if kind not in _meshes:
		_meshes[kind] = ModelLibrary.mesh(MODEL, kind)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _meshes[kind]
	batch.instance_count = data.size() / 12
	batch.buffer = data
	return batch


func _show(batch: MultiMesh, corner: Vector2, wide: int, paint: Material, reach: float) -> void:
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.material_override = paint
	instance.position = Vector3(corner.x, 0, corner.y)
	instance.custom_aabb = _terrain.box_of(corner, wide)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_end = reach + wide * 0.5
	add_child(instance)
