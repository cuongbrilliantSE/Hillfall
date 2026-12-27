class_name VillageView
extends CastleView
## Hai làng, chỉ để trang trí; từng vật theo luật của khối thành, cùng loại vải màu phe.

const FIRE_SHADER := preload("res://shaders/fire.gdshader")
## Tên vật liệu lửa trong mô hình; các tên khác là chất liệu của Surfaces.
const FIRE := "Fire"
## Vật thấp nằm theo dốc của đất. Khi đổ thì trượt theo sườn hố chứ không dựng đứng lên.
const LOW: Array[StringName] = [&"cart", &"field", &"fire", &"woodpile"]
## Vật cọc mảnh thì đổ nằm hẳn như cây. Nhà cửa còn lại có móng sâu: đổ là sụt và ngả thêm chừng này độ so
## với dốc, để móng vẫn nằm trong đất.
const SLENDER: Array[StringName] = [&"fence", &"flag"]
const SLUMP_DEG := 22.0
## Đất tụt ở một góc thì móng trơ ra nhiều nhất chừng này (mét), quá nữa thì cả nhà lún theo.
const BARE := 0.8
## Đáy móng luôn ngập dưới đất ít nhất chừng này, mét.
const BURIED := 0.2
## Màu đỉnh trong mô hình đã chia cho mức này, xem tools/blender/village.py.
const COLOR_LEVEL := 2.5

## Chất liệu của Surfaces, nhân lại COLOR_LEVEL.
static var _surfaces: Dictionary[StringName, StandardMaterial3D] = {}

var _fire := ShaderMaterial.new()
## [loại, phe] → lưới đã mặc vật liệu, để các vật giống nhau vẽ chung.
var _dressed: Dictionary[Array, Mesh] = {}
## Lưới → bốn góc chân móng (x, z) trong hệ của vật.
var _feet: Dictionary[Mesh, PackedVector2Array] = {}


func _init() -> void:
	super()
	_rubble_sink = 0.0
	_fire.shader = FIRE_SHADER


func build(field: TerrainField) -> void:
	setup(field, VillageLayout.build(field))


## Nhà cửa đổ theo đất dưới chân, không theo độ bền của thành.
func _can_fall(_kind: StringName) -> bool:
	return true


func _mesh_of(item: Dictionary) -> Mesh:
	var key := [item.kind, item.side]
	if key not in _dressed:
		var mesh: Mesh = ModelLibrary.mesh(VillageLayout.MODEL, item.kind).duplicate()
		for surface in mesh.get_surface_count():
			var name := mesh.surface_get_material(surface).resource_name
			var cover: Material = cloths[item.side] if name == CLOTH else _fire if name == FIRE else _surface(name)
			mesh.surface_set_material(surface, cover)
		_dressed[key] = mesh
		_feet[mesh] = _foot(mesh)
	return _dressed[key]


static func _surface(name: StringName) -> StandardMaterial3D:
	if name not in _surfaces:
		_surfaces[name] = Surfaces.material(name).duplicate()
		# Godot đổi màu này sang tuyến tính trước khi nhân.
		_surfaces[name].albedo_color = Color(COLOR_LEVEL, COLOR_LEVEL, COLOR_LEVEL).linear_to_srgb()
	return _surfaces[name]


## Khung của các đỉnh thấp nhất, tức chân móng, không kể mái chìa.
static func _foot(mesh: Mesh) -> PackedVector2Array:
	var low := mesh.get_aabb().position.y + 0.05
	var from := Vector2.INF
	var to := -Vector2.INF
	for surface in mesh.get_surface_count():
		for point: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			if point.y < low:
				from = from.min(Vector2(point.x, point.z))
				to = to.max(Vector2(point.x, point.z))
	return PackedVector2Array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)])


func refresh(area: Rect2i) -> void:
	super(area)
	if not area.has_area():
		return
	# Đất ở góc nhà có thể tụt mà đất giữa nhà vẫn nguyên; lớp trên bỏ qua trường hợp đó.
	for prop in _within(Rect2(area).grow(_tallest)):
		if prop.state == State.STANDING and _has_footing(prop):
			_seat(prop, _field.height_at(prop.at.x, prop.at.y))


func _has_footing(prop: Prop) -> bool:
	return prop.kind not in LOW and prop.kind not in SLENDER


func _seat(prop: Prop, ground: float) -> void:
	if prop.kind in SLENDER:
		super(prop, ground)
		return
	var up := Vector3.UP
	if prop.kind in LOW or prop.state == State.FALLEN:
		up = _field.normal_at(prop.at.x, prop.at.y)
	if prop.state == State.FALLEN and _has_footing(prop):
		var over := Vector3(prop.lean.x, 0, prop.lean.y)
		up = up.rotated(Vector3.UP.cross(over).normalized(), deg_to_rad(SLUMP_DEG))
	prop.pose = Transform3D(Basis(Quaternion(Vector3.UP, up)) * prop.upright, Vector3(prop.at.x, ground, prop.at.y))
	if _has_footing(prop):
		prop.pose.origin.y -= _sink(prop)
	_draw_prop(prop)


## Phải lún thêm bao nhiêu để không góc nào trơ móng quá BARE hay hở đáy.
func _sink(prop: Prop) -> float:
	var depth := 0.0
	for corner in _feet[prop.mesh]:
		var top := prop.pose * Vector3(corner.x, 0, corner.y)
		var bottom := prop.pose * Vector3(corner.x, prop.box.position.y, corner.y)
		depth = maxf(depth, top.y - _field.height_at(top.x, top.z) - BARE)
		depth = maxf(depth, bottom.y - _field.height_at(bottom.x, bottom.z) + BURIED)
	return depth
