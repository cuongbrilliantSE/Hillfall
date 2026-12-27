class_name TerrainView
extends Node3D
## Vẽ đất theo ô 32 × 32 m, độ cao đọc từ ảnh trong shader. Chỉ đọc TerrainField.

const CHUNK := 32
const GRASS := Color("3a4a25")
const DRY_GRASS := Color("5a5a33")
const MOSS := Color("2c3a1c")
const MUD := Color("5a4a33")
const ROCK := Color("5f6056")
## Nền rừng: đất ẩm phủ lá thông rụng.
const FOREST_FLOOR := Color("33291c")
## Đất tơi nâu như bùn, tách khỏi nền rừng và cỏ bằng độ sáng chứ không bằng màu rực, để nhận ra hố từ xa cả
## khi hố nằm trong bóng râm; vẫn sẫm hơn đường mòn.
const DIRT := Color("624f39")
## Mép hố và mép chỗ sụt: đất mới văng ra, hơi khô. Vẫn sẫm hơn đường mòn, kẻo trông như cát.
const RIM := Color("735c44")
## Đất ẩm dưới lòng hố.
const DAMP := Color("3e3225")
const PATH := Color("83715a")
const YARD := Color("5f4e3a")
const GRASS_UNTIL_DEG := 42.0
const ROCK_FROM_DEG := 48.0
## Nhiễu loang rộng, vừa, nhỏ (mỗi loại quanh 0, lệch chừng 0,3) xê dịch độ dốc mấy độ, để đá lộ thành từng vách.
const ROCK_NOISE := Vector3(12, 24, 8)
## Tần số của hai loại nhiễu đầu, như WIDE và MIDDLE trong ground.gdshaderinc.
const NOISE_SCALE := Vector2(0.006, 0.05)
## Bãi quanh máy không có cây cỏ cao, mét.
const MACHINE_YARD := 9.0
## Trong thành cũng không, mét tính từ giữa thành.
const CASTLE_YARD := 13.0
## Khoảng độ cao của hộp bao mỗi ô; shader nâng đỉnh nên Godot không tự biết.
const LOWEST := -30.0
const HIGHEST := 70.0
## Hộp bao của cỏ chừa lên xuống chừng này mét, cộng bề rộng ô vì đất dốc tới 45 độ.
const BOX_ROOM := 12.0
## Đường mòn: cách giữa đường tới mức đầu (mét) thì đậm hẳn, quá mức sau thì hết.
const PATH_CORE := 0.8
const PATH_EDGE := 2.6
## Sân làng nhạt dần ra cỏ trong chừng này mét.
const YARD_FADE := 1.8
## Vệt bánh: cách giữa máy, bề rộng nửa vệt và chỗ hết hẳn, mét.
const TRACK_SIDE := 1.9
const TRACK_CORE := 0.35
const TRACK_EDGE := 1.05
const DETAIL_SIZE := 256
const SHADER := preload("res://shaders/terrain.gdshader")

## Ảnh nhiễu và mặt lồi lõm của nó, tạo một lần rồi dùng chung cho mọi ván.
static var _detail: ImageTexture
static var _bumps: ImageTexture

var _field: TerrainField
var _heights: ImageTexture
## Độ cao lúc đầu trận, để biết chỗ nào đất đã bị xới hay vùi.
var _old_heights: ImageTexture
var _looseness: ImageTexture
var _paths: ImageTexture
## Dữ liệu của `_paths`; vệt bánh xe ghi thêm vào đây.
var _worn := PackedByteArray()
var _forest: ImageTexture


func setup(field: TerrainField) -> void:
	_field = field
	_heights = ImageTexture.create_from_image(height_image(field))
	_old_heights = ImageTexture.create_from_image(height_image(field))
	_looseness = ImageTexture.create_from_image(looseness_image(field))
	var trails := path_image()
	_worn = trails.get_data()
	_paths = ImageTexture.create_from_image(trails)
	_forest = ImageTexture.create_from_image(forest_image([], []))
	var material := ShaderMaterial.new()
	material.shader = SHADER
	share_maps(material)
	material.set_shader_parameter("bumps", _bumps)
	material.set_shader_parameter("turf", Surfaces.texture(&"turf"))
	material.set_shader_parameter("crag", Surfaces.texture(&"crag"))
	material.set_shader_parameter("crag_bumps", Surfaces.texture(&"crag", true))
	material.set_shader_parameter("grass", GRASS)
	material.set_shader_parameter("dry_grass", DRY_GRASS)
	material.set_shader_parameter("moss", MOSS)
	material.set_shader_parameter("forest_floor", FOREST_FLOOR)
	material.set_shader_parameter("litter", Surfaces.texture(&"litter"))
	material.set_shader_parameter("mud", MUD)
	material.set_shader_parameter("rock", ROCK)
	material.set_shader_parameter("dirt", DIRT)
	material.set_shader_parameter("rim", RIM)
	material.set_shader_parameter("damp", DAMP)
	material.set_shader_parameter("path", PATH)
	material.set_shader_parameter("yard", YARD)
	# Mọi ô dùng chung một lưới phẳng, chỉ khác vị trí.
	var mesh := _flat_mesh()
	mesh.surface_set_material(0, material)
	for cz in (TerrainField.SIZE_Z - 1) / CHUNK:
		for cx in (TerrainField.SIZE_X - 1) / CHUNK:
			var instance := MeshInstance3D.new()
			instance.mesh = mesh
			instance.position = Vector3(cx * CHUNK, 0, cz * CHUNK)
			instance.custom_aabb = AABB(Vector3(0, LOWEST, 0), Vector3(CHUNK, HIGHEST - LOWEST, CHUNK))
			add_child(instance)


## Tô nền rừng dưới các cây trong `items` (PropsLayout.build) và bãi quanh các máy.
func plant(items: Array[Dictionary], machines: Array[MachineState]) -> void:
	_forest.update(forest_image(items, machines))


## Vệt hai hàng bánh của máy vừa đi từ `from` tới `to`: cỏ rạp, lộ đất.
func mark_track(from: Vector2, to: Vector2) -> void:
	var aside := (to - from).normalized().orthogonal() * TRACK_SIDE
	for side: float in [-1.0, 1.0]:
		_wear(_worn, 1, from + aside * side, to + aside * side, TRACK_CORE, TRACK_EDGE)
	_paths.update(Image.create_from_data(TerrainField.SIZE_X, TerrainField.SIZE_Z, false, Image.FORMAT_RG8, _worn))


## Đưa dữ liệu mặt đất cho một vật liệu có dùng ground.gdshaderinc; đất đổi thì nó thấy ngay.
func share_maps(material: ShaderMaterial) -> void:
	material.set_shader_parameter("heights", _heights)
	material.set_shader_parameter("old_heights", _old_heights)
	material.set_shader_parameter("looseness", _looseness)
	material.set_shader_parameter("paths", _paths)
	material.set_shader_parameter("forest", _forest)
	material.set_shader_parameter("detail", detail_texture())
	material.set_shader_parameter("grass_until_deg", GRASS_UNTIL_DEG)
	material.set_shader_parameter("rock_from_deg", ROCK_FROM_DEG)
	material.set_shader_parameter("rock_noise", ROCK_NOISE)


## Hộp bao, tính từ góc `corner`, cho cây cỏ mà shader nâng lên mặt đất nên Godot không tự biết. Giữa hộp nằm
## đúng mặt đất, vì Godot đo tầm nhìn tới đó; trên dưới chừa đủ cho dốc và hố.
func box_of(corner: Vector2, wide: int) -> AABB:
	var middle := corner + Vector2.ONE * wide * 0.5
	var room := BOX_ROOM + wide
	return AABB(Vector3(0, _field.height_at(middle.x, middle.y) - room, 0), Vector3(wide, room * 2.0, wide))


## Tải lại độ cao và độ tơi vào hai ảnh đang dùng.
func refresh() -> void:
	_heights.update(height_image(_field))
	_looseness.update(looseness_image(_field))


static func height_image(field: TerrainField) -> Image:
	return _grid_image(field.heights)


static func looseness_image(field: TerrainField) -> Image:
	return _grid_image(field.looseness)


## Một điểm ảnh mỗi điểm lưới, 0 ở ngoài: kênh đỏ là 1 ở giữa đường mòn, kênh xanh lá là 1 ở sân làng.
static func path_image() -> Image:
	var data := PackedByteArray()
	data.resize(TerrainField.SIZE_X * TerrainField.SIZE_Z * 2)
	for path in BattleMap.PATHS:
		for k in path.size() - 1:
			_wear(data, 0, path[k], path[k + 1], PATH_CORE, PATH_EDGE)
	for lane in VillageLayout.bare_ground():
		_wear(data, 1, lane[0], lane[1], lane[2], lane[2] + YARD_FADE)
	return Image.create_from_data(TerrainField.SIZE_X, TerrainField.SIZE_Z, false, Image.FORMAT_RG8, data)


## Một điểm ảnh mỗi PropsLayout.WOODS_STEP mét: kênh đỏ là 1 dưới tán rừng kín, kênh xanh lá là 1 ở bãi quanh máy và trong thành.
static func forest_image(items: Array[Dictionary], machines: Array[MachineState]) -> Image:
	var wide := PropsLayout.WOODS_WIDE
	var high := PropsLayout.WOODS_HIGH
	var cover := PackedFloat32Array()
	cover.resize(wide * high)
	for item in items:
		if item.kind not in PropsLayout.TREE_KINDS:
			continue
		# Mỗi cây chia bóng tán cho bốn điểm quanh nó.
		var limits := PropsLayout.TREE_KINDS[item.kind]
		var shade: float = pow(item.size * limits[4] / 8.0, 2.0) * 0.8
		var at: Vector2 = item.at / PropsLayout.WOODS_STEP
		var cell := Vector2i(at)
		var part := at - Vector2(cell)
		var i := cell.y * wide + cell.x
		cover[i] += shade * (1.0 - part.x) * (1.0 - part.y)
		cover[i + 1] += shade * part.x * (1.0 - part.y)
		cover[i + wide] += shade * (1.0 - part.x) * part.y
		cover[i + wide + 1] += shade * part.x * part.y
	var data := PackedByteArray()
	data.resize(wide * high * 2)
	for i in cover.size():
		data[i * 2] = roundi(255.0 * minf(cover[i], 1.0))
	# Bãi trống, mỗi bãi (x, z, bán kính).
	var yards: Array[Vector3] = []
	for machine in machines:
		yards.append(Vector3(machine.xz.x, machine.xz.y, MACHINE_YARD))
	if not machines.is_empty():
		for castle: Vector2 in [BattleMap.CASTLE, BattleMap.mirror(BattleMap.CASTLE)]:
			yards.append(Vector3(castle.x, castle.y, CASTLE_YARD))
	for yard in yards:
		var middle := Vector2(yard.x, yard.y)
		var node := Vector2i((middle / PropsLayout.WOODS_STEP).round())
		var reach := ceili((yard.z + 2.0) / PropsLayout.WOODS_STEP)
		for z in range(maxi(node.y - reach, 0), mini(node.y + reach + 1, high)):
			for x in range(maxi(node.x - reach, 0), mini(node.x + reach + 1, wide)):
				var away := middle.distance_to(Vector2(x, z) * PropsLayout.WOODS_STEP)
				data[(z * wide + x) * 2 + 1] = roundi(255.0 * (1.0 - smoothstep(yard.z - 2.0, yard.z + 2.0, away)))
	return Image.create_from_data(wide, high, false, Image.FORMAT_RG8, data)


## 1 là đá lộ ra ở `at`: cùng công thức với stoniness() trong ground.gdshaderinc, bỏ nhiễu nhỏ.
static func stoniness(detail: Image, at: Vector2, slope_deg: float) -> float:
	var size := detail.get_size()
	var wide := detail.get_pixelv(Vector2i(at * NOISE_SCALE.x * Vector2(size)) % size).r - 0.5
	var middle := detail.get_pixelv(Vector2i(at * NOISE_SCALE.y * Vector2(size)) % size).r - 0.5
	return smoothstep(GRASS_UNTIL_DEG, ROCK_FROM_DEG, slope_deg + ROCK_NOISE.x * wide + ROCK_NOISE.y * middle)


## Tô một đoạn vào kênh `channel`: đậm hẳn tới `core` mét, hết ở `edge` mét; chỗ đã đậm hơn thì giữ.
static func _wear(data: PackedByteArray, channel: int, from: Vector2, to: Vector2, core: float, edge: float) -> void:
	var box := Rect2(from, Vector2.ZERO).expand(to).grow(edge)
	for z in range(maxi(ceili(box.position.y), 0), mini(floori(box.end.y) + 1, TerrainField.SIZE_Z)):
		for x in range(maxi(ceili(box.position.x), 0), mini(floori(box.end.x) + 1, TerrainField.SIZE_X)):
			var at := Vector2(x, z)
			var away := at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to))
			var i := (z * TerrainField.SIZE_X + x) * 2 + channel
			data[i] = maxi(data[i], roundi(255.0 * (1.0 - smoothstep(core, edge, away))))


## Ảnh nhiễu lặp lại được theo cả hai chiều.
static func detail_texture() -> ImageTexture:
	if _detail == null:
		var noise := FastNoiseLite.new()
		noise.seed = 3
		noise.frequency = 0.03
		var image := noise.get_seamless_image(DETAIL_SIZE, DETAIL_SIZE)
		var bumps := image.duplicate() as Image
		bumps.convert(Image.FORMAT_RGBA8)
		bumps.bump_map_to_normal_map(8.0)
		image.generate_mipmaps()
		bumps.generate_mipmaps()
		_detail = ImageTexture.create_from_image(image)
		_bumps = ImageTexture.create_from_image(bumps)
	return _detail


static func _grid_image(data: PackedFloat32Array) -> Image:
	return Image.create_from_data(TerrainField.SIZE_X, TerrainField.SIZE_Z, false,
		Image.FORMAT_RF, data.to_byte_array())


## Mặt trước theo chiều kim đồng hồ nhìn từ trên xuống.
static func _flat_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var row := CHUNK + 1
	for j in row:
		for i in row:
			vertices.append(Vector3(i, 0, j))
	for j in CHUNK:
		for i in CHUNK:
			var a := j * row + i
			indices.append_array([a, a + 1, a + row, a + 1, a + row + 1, a + row])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
