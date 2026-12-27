class_name CastleView
extends PropsView
## Thành của hai phe. Mỗi khối là một vật riêng, lên xuống theo đất và sụp dần theo độ bền của thành.

const CLOTH_SHADER := preload("res://shaders/cloth.gdshader")
## Tên vật liệu vải cờ trong mô hình.
const CLOTH := "Cloth"
## Vân đá trên tường lặp mỗi mấy mét.
const STONE_WRAP := 1.3
## Các khối đổ lần lượt khi độ bền còn dưới phần này; khối không có ở đây chỉ đổ khi thành mất.
const CRUMBLE: Dictionary[StringName, float] = {
	&"Tower3": 0.9, &"Wall1": 0.72, &"Tower1": 0.55, &"Wall3": 0.4, &"Tower4": 0.24, &"Wall2": 0.1}
const FALL_TIME := 1.5
## Độ bền dưới phần này thì thành bốc khói.
const SMOKING := 1.0 / 3.0

## Một khối vừa bắt đầu đổ, ở giữa khối.
signal crumbled(at: Vector3, size: float)

## Vải cờ của từng phe, bay theo gió của trận.
var cloths: Dictionary[MachineState.Side, ShaderMaterial] = {}

## Các khối đang đổ: {"prop", "from": tư thế lúc đứng, "time"}.
var _falling: Array[Dictionary] = []
## Khối đổ lún xuống chừng này mét, như đống đổ nát.
var _rubble_sink := 1.6
var _smokes: Array[CPUParticles3D] = []


func _init() -> void:
	for side in BoardView.PENNANTS:
		cloths[side] = ShaderMaterial.new()
		cloths[side].shader = CLOTH_SHADER
		cloths[side].set_shader_parameter("tone", BoardView.PENNANTS[side])
	show_wind(Vector3.ZERO)


func build(field: TerrainField) -> void:
	_falling.clear()
	_smokes.clear()
	setup(field, PropsLayout.castles())
	for side: MachineState.Side in [MachineState.Side.BLUE, MachineState.Side.RED]:
		var centre := _centre(side)
		var smoke := _column()
		smoke.position = Vector3(centre.x, field.height_at(centre.x, centre.y) + 9.0, centre.y)
		add_child(smoke)
		_smokes.append(smoke)


## Thành của `side` còn `part` (0..1) độ bền: khối nào tới lúc thì đổ, 0 là đổ hết.
func show_health(side: MachineState.Side, part: float) -> void:
	var smoking := part < SMOKING
	if _smokes[side].emitting != smoking and is_inside_tree():
		_smokes[side].emitting = smoking
	for prop in props:
		if prop.state != State.STANDING or _side_of(prop) != side or (part > 0.0 and part > CRUMBLE.get(prop.kind, 0.0)):
			continue
		var from := prop.pose
		var out := prop.at - _centre(side)
		# Tháp chính đổ về phía địch, các khối khác đổ ra ngoài.
		if prop.kind == &"Keep" or out.length() < 1.0:
			out = Vector2(1.0 if side == MachineState.Side.BLUE else -1.0, 0.3)
		_fall(prop, _way_down(prop, out.normalized()))
		_seat(prop, _field.height_at(prop.at.x, prop.at.y))
		_falling.append({"prop": prop, "from": from, "time": 0.0})
		_draw_part(_falling[-1])
		crumbled.emit(from * prop.box.get_center(), prop.box.size.x + prop.box.size.z)


## Trong các hướng quanh `out`, hướng mà ngọn khối nằm thấp nhất, để khối không gác lên sườn đồi.
func _way_down(prop: Prop, out: Vector2) -> Vector2:
	var best := out
	var lowest := INF
	for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4]:
		var way := out.rotated(turn)
		var tip := prop.at + way * prop.height
		var height := _field.height_at(tip.x, tip.y) + absf(turn)
		if height < lowest:
			lowest = height
			best = way
	return best


## Nhãn đặt trên đỉnh thành.
func top_of(side: MachineState.Side) -> Vector3:
	var centre := _centre(side)
	return Vector3(centre.x, _field.height_at(centre.x, centre.y) + 31.0, centre.y)


func _process(delta: float) -> void:
	for item in _falling:
		item.time += delta
		_draw_part(item)
	_falling = _falling.filter(func(item: Dictionary) -> bool: return item.time < FALL_TIME)


## Khối đang đổ vẽ ở giữa thế đứng và thế nằm, nhanh dần.
func _draw_part(item: Dictionary) -> void:
	var prop: Prop = item.prop
	var part := pow(clampf(item.time / FALL_TIME, 0.0, 1.0), 2.0)
	var pose: Transform3D = (item.from as Transform3D).interpolate_with(prop.pose, part)
	for batch in prop.batches:
		batch.set_instance_transform(prop.slot, pose)


func _seat(prop: Prop, ground: float) -> void:
	super(prop, ground - (_rubble_sink if prop.state == State.FALLEN else 0.0))


static func _centre(side: MachineState.Side) -> Vector2:
	return BattleMap.CASTLE if side == MachineState.Side.BLUE else BattleMap.mirror(BattleMap.CASTLE)


static func _side_of(prop: Prop) -> MachineState.Side:
	return MachineState.Side.BLUE if prop.at.x < TerrainField.SIZE_X * 0.5 else MachineState.Side.RED


## Cột khói của thành sắp mất, trôi theo gió.
static func _column() -> CPUParticles3D:
	var smoke := CPUParticles3D.new()
	smoke.mesh = DustView.puff_mesh()
	smoke.amount = 40
	smoke.lifetime = 5.0
	smoke.emitting = false
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 3.5
	smoke.direction = Vector3.UP
	smoke.spread = 12.0
	smoke.initial_velocity_min = 3.0
	smoke.initial_velocity_max = 5.0
	smoke.scale_amount_min = 4.0
	smoke.scale_amount_max = 8.0
	var fade := Gradient.new()
	fade.set_color(0, Color(0.08, 0.075, 0.07, 0.85))
	fade.set_color(1, Color(0.3, 0.28, 0.26, 0.0))
	smoke.color_ramp = fade
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return smoke


func show_wind(wind: Vector3) -> void:
	for cloth: ShaderMaterial in cloths.values():
		cloth.set_shader_parameter("wind", wind)
	for smoke in _smokes:
		smoke.gravity = wind * 0.25


func _mesh_of(item: Dictionary) -> Mesh:
	# Hai phe chung mô hình, chỉ khác vải.
	var mesh: Mesh = ModelLibrary.mesh(PropsLayout.CASTLE_MODEL, item.kind).duplicate()
	for surface in mesh.get_surface_count():
		var is_cloth := mesh.surface_get_material(surface).resource_name == CLOTH
		mesh.surface_set_material(surface, cloths[item.side] if is_cloth else Surfaces.wrapped(&"limestone", STONE_WRAP))
	return mesh


## Vải và đá đã nằm sẵn trong lưới.
func _cover(_kind: StringName) -> Material:
	return null


## Đất đổi thì khối chỉ lên xuống theo; đổ hay không là do độ bền.
func _can_fall(_kind: StringName) -> bool:
	return false
