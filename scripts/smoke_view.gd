class_name SmokeView
extends Node3D
## Các đám khói trên bàn, mỗi đám một nút con. Mọi hạt của một đám vẽ trong một lần.

## Số hạt mỗi đám.
const PUFFS := 40
## Bề ngang một hạt, và độ cao tâm hạt so với đất, mét.
const PUFF_SIZE := 13.0
const LOWEST := 2.5
const HIGHEST := 9.0
## Tầng của các hạt liên tiếp, 0 thấp nhất, 1 cao nhất. Trên cao cần nhiều hạt hơn để che cờ.
const LAYERS: Array[float] = [0.0, 1.0, 0.5, 1.0]
const DENSITY := 0.95
const LIGHT := Color("cbc4b5")
const DARK := Color("a19a8d")
const GROW_TIME := 1.2
const GROW_FROM := 0.2
## Mỗi m/s gió đẩy ngọn khói đi mấy mét.
const LEAN := 0.2
const GOLDEN_ANGLE := 2.39996
const SHADER := preload("res://shaders/smoke.gdshader")

var _field: TerrainField
var _radius: float
var _mesh := QuadMesh.new()
var _material := ShaderMaterial.new()
## Điểm rơi (x, z) → đám khói đang hiện.
var _clouds: Dictionary[Vector2, MultiMeshInstance3D] = {}


func _init() -> void:
	_material.shader = SHADER
	_material.set_shader_parameter("light", LIGHT)
	_material.set_shader_parameter("dark", DARK)
	_material.set_shader_parameter("density", DENSITY)
	_mesh.material = _material


## Bỏ khói cũ và chuẩn bị cho mảnh đất này.
func setup(field: TerrainField, radius: float) -> void:
	show_smokes([])
	_field = field
	_radius = radius


func show_wind(wind: Vector3) -> void:
	_material.set_shader_parameter("lean", Vector3(wind.x, 0, wind.z) * LEAN)


## Đám mới thì phồng lên, đám không còn trong danh sách thì mất, đám đang có giữ nguyên.
func show_smokes(smokes: Array[Dictionary]) -> void:
	var wanted := smokes.map(func(smoke: Dictionary) -> Vector2: return smoke.at)
	for at: Vector2 in _clouds.keys():
		if at not in wanted:
			_clouds[at].free()
			_clouds.erase(at)
	for at: Vector2 in wanted:
		if not _clouds.has(at):
			_clouds[at] = _make_cloud(at)
			add_child(_clouds[at])


## Đặt lại độ cao các đám khói theo đất hiện tại.
func refresh_ground() -> void:
	for at: Vector2 in _clouds:
		_place_puffs(_clouds[at], at)


func _process(delta: float) -> void:
	for cloud: MultiMeshInstance3D in _clouds.values():
		cloud.scale = Vector3.ONE * minf(cloud.scale.x + delta * (1.0 - GROW_FROM) / GROW_TIME, 1.0)


## Hạt thứ `i` so với tâm đám khói: rải đều, hạt ngoài cùng ở sát mép.
static func puff_spot(i: int, radius: float) -> Vector2:
	return Vector2.from_angle(i * GOLDEN_ANGLE) * radius * sqrt((i + 0.5) / PUFFS)


func _make_cloud(at: Vector2) -> MultiMeshInstance3D:
	var puffs := MultiMesh.new()
	puffs.transform_format = MultiMesh.TRANSFORM_3D
	puffs.use_custom_data = true
	puffs.mesh = _mesh
	puffs.instance_count = PUFFS
	var cloud := MultiMeshInstance3D.new()
	cloud.multimesh = puffs
	_place_puffs(cloud, at)
	cloud.scale = Vector3.ONE * GROW_FROM
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Tấm hạt quay theo camera và ngả theo gió nên ra ngoài hộp bao Godot tự tính.
	cloud.extra_cull_margin = PUFF_SIZE
	return cloud


## Các tầng hạt xen nhau, mỗi hạt theo độ cao đất ngay dưới nó.
func _place_puffs(cloud: MultiMeshInstance3D, at: Vector2) -> void:
	var ground := _field.height_at(at.x, at.y)
	cloud.position = Vector3(at.x, ground, at.y)
	var puffs := cloud.multimesh
	for i in PUFFS:
		var spot := puff_spot(i, _radius)
		var layer := LAYERS[i % LAYERS.size()]
		var soil := _field.height_at(at.x + spot.x, at.y + spot.y)
		var y := soil - ground + lerpf(LOWEST, HIGHEST, layer)
		puffs.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * PUFF_SIZE), Vector3(spot.x, y, spot.y)))
		puffs.set_instance_custom_data(i, Color(fmod(i * 0.618, 1.0), layer, soil, 0))
