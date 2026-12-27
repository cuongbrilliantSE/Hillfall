class_name PropsView
extends Node3D
## Cây và đá trên bàn, vẽ gộp theo ô 64 × 64 m. Vật đi theo đất: trong hố thì mất, cây mất đất
## dưới gốc hay đứng trên đất tơi thì đổ, đá chỉ lên xuống theo đất. Tư thế giữ ở đây, MultiMesh chỉ là bản để vẽ.
## CastleView dùng lại lớp này cho các khối của thành.

enum State { STANDING, FALLEN, GONE }

const CELL := 64
## Đất dưới gốc cao hay thấp hơn đầu trận quá mức này (mét) thì cây đổ.
const FALL_CHANGE := 1.0
## Đất dưới gốc tơi quá mức này thì rễ không giữ được, cây cũng đổ.
const LOOSE_FALL := 0.6
## Cây nằm: tán lá kê ngọn lên chừng này lần chiều cao cây.
const TIP_LIFT := 0.15
## Độ cao đổi ít hơn mức này (mét) thì khỏi đặt lại.
const STILL := 0.0005
## Vật có bề này dài hơn bề kia quá mức này là vật dẹt như bức tường, chỉ ngã qua cạnh dài.
const FLAT_RATIO := 1.5
## Vách đá trên tảng đá: ảnh lặp mỗi mấy mét.
const ROCK_WRAP := 3.2
## Từ mức này (mét, tính tới giữa ô) thì cây vẽ bằng bản nhẹ.
const TREE_NEAR := 90.0
## Bóng cây đổ từ một khối kín rất nhẹ; xa hơn mức này (mét) thì thôi, nền rừng đã đủ tối.
const TREE_SHADOW := 250.0
## Xa hơn mức này (mét) thì cây là khối kín, cùng lưới với bản đổ bóng, vì mỗi tấm lá chỉ còn vài điểm ảnh.
const TREE_SOLID := 200.0
## Hộp bao của lô cây chừa thêm chừng này mét xuống dưới, cho cây tụt theo đất.
const SINK_ROOM := 12.0
const FOLIAGE_SHADER := preload("res://shaders/foliage.gdshader")
const SOLID_SHADER := preload("res://shaders/foliage_solid.gdshader")


class Prop:
	var kind: StringName
	var mesh: Mesh
	## Hộp bao của lưới, chưa nhân cỡ.
	var box: AABB
	## Mất đất dưới gốc thì đổ, hay chỉ đi theo đất.
	var falls: bool
	var at: Vector2
	var state := State.STANDING
	var pose := Transform3D.IDENTITY
	## Tư thế lúc đứng, chưa kể vị trí.
	var upright: Basis
	## Chiều cao của vật này, và độ cao đất dưới gốc lúc đầu trận.
	var height: float
	var ground: float
	## Hướng ngã (x, z) và chỗ trong lô vẽ.
	var lean := Vector2.ZERO
	## Mọi lô vẽ vật này; cây có ba: bản nhìn gần, bản nhìn xa và bản đổ bóng.
	var batches: Array[MultiMesh] = []
	var slot: int

	## Gốc lúc đầu trận.
	func seat() -> Vector3:
		return Vector3(at.x, ground, at.y)


## Cùng thứ tự với danh sách đưa vào setup.
var props: Array[Prop] = []

var _field: TerrainField
## Loại → lưới đã lấy.
var _meshes: Dictionary[StringName, Mesh] = {}
## Chất liệu cây theo có cắt mép lá (false) hay không (true).
static var _foliage: Dictionary[bool, ShaderMaterial] = {}
## Ô → các Prop có gốc trong ô.
var _cells: Dictionary[Vector2i, Array] = {}
## Chiều cao của vật cao nhất: ngọn vật đã đổ nằm xa gốc nhất chừng này.
var _tallest := 0.0


## Dựng lại từ đầu; vật của ván trước mất hết.
func setup(field: TerrainField, items: Array[Dictionary]) -> void:
	for child in get_children():
		child.free()
	props.clear()
	_cells.clear()
	_tallest = 0.0
	_field = field
	# [ô, lưới] → các vật vẽ chung một lượt.
	var batches: Dictionary[Array, Array] = {}
	for item in items:
		var prop := Prop.new()
		prop.kind = item.kind
		prop.mesh = _mesh_of(item)
		prop.box = prop.mesh.get_aabb()
		prop.falls = _can_fall(prop.kind)
		prop.at = item.at
		prop.upright = Basis(Vector3.UP, -deg_to_rad(item.yaw)).scaled(Vector3.ONE * item.size)
		prop.height = prop.box.end.y * item.size
		_tallest = maxf(_tallest, prop.height)
		prop.ground = field.height_at(prop.at.x, prop.at.y)
		props.append(prop)
		var cell := Vector2i(prop.at / CELL)
		_cells.get_or_add(cell, []).append(prop)
		batches.get_or_add([cell, prop.mesh], []).append(prop)
	for key in batches:
		_add_batch(key[1], batches[key])


## Đặt lại các vật đứng trên vùng điểm lưới vừa đổi; vật ngoài vùng giữ nguyên.
func refresh(area: Rect2i) -> void:
	if not area.has_area():
		return
	# Độ cao tại một chỗ lấy từ bốn điểm lưới quanh nó, nên phải kể cả vật sát mép.
	var touched := Rect2(area.position - Vector2i.ONE, area.size + Vector2i.ONE)
	for prop in _within(touched.grow(_tallest)):
		# Ngoài vùng đổi chỉ vật đã đổ mới có thể chạm tới, bằng ngọn của nó.
		if prop.state == State.GONE or (prop.state == State.STANDING and not touched.has_point(prop.at)):
			continue
		var ground := _field.height_at(prop.at.x, prop.at.y)
		if prop.state == State.STANDING:
			if prop.falls and (absf(ground - prop.ground) > FALL_CHANGE or _uprooted(prop)):
				_fall(prop)
			elif absf(ground - prop.pose.origin.y) < STILL:
				continue
		_seat(prop, ground)


## Mọi vật có gốc trong hố biến mất.
func clear_crater(at: Vector2, radius: float) -> void:
	for prop in _within(Rect2(at, Vector2.ZERO).grow(radius + 1.0)):
		if prop.state != State.GONE and prop.at.distance_to(at) <= radius:
			prop.state = State.GONE
			prop.pose.basis = Basis.from_scale(Vector3.ZERO)
			_draw_prop(prop)


## Máy đi qua `at` về phía `way`: cây trong `reach` mét đổ ra hai bên, bụi và đá nhỏ bị nghiến mất.
func push_over(at: Vector2, reach: float, way: Vector2) -> void:
	for prop in _within(Rect2(at, Vector2.ZERO).grow(reach)):
		if prop.state != State.STANDING or prop.at.distance_to(at) > reach:
			continue
		if prop.kind not in PropsLayout.TREE_KINDS or prop.kind in [&"bush", &"sapling"]:
			prop.state = State.GONE
			prop.pose.basis = Basis.from_scale(Vector3.ZERO)
			_draw_prop(prop)
			continue
		prop.state = State.FALLEN
		prop.lean = ((prop.at - at).normalized() + way * 0.4).normalized()
		_seat(prop, _field.height_at(prop.at.x, prop.at.y))


## Số cây và đá chưa đổ, chưa mất.
func standing_count() -> int:
	var count := 0
	for prop in props:
		if prop.state == State.STANDING:
			count += 1
	return count


func _uprooted(prop: Prop) -> bool:
	return prop.kind in PropsLayout.TREE_KINDS and _field.looseness_at(prop.at.x, prop.at.y) > LOOSE_FALL


## Lưới để vẽ một vật; các vật cùng lưới trong một ô vẽ chung.
func _mesh_of(item: Dictionary) -> Mesh:
	if item.kind not in _meshes:
		_meshes[item.kind] = ModelLibrary.mesh(item.kind, "Prop")
	return _meshes[item.kind]


## Vật liệu phủ lên cả lưới; null thì giữ vật liệu của lưới.
func _cover(kind: StringName) -> Material:
	if kind in PropsLayout.TREE_KINDS:
		return _paint_of(false)
	return Surfaces.wrapped(&"crag", ROCK_WRAP)


static func _paint_of(solid: bool) -> ShaderMaterial:
	if solid not in _foliage:
		var paint := ShaderMaterial.new()
		paint.shader = SOLID_SHADER if solid else FOLIAGE_SHADER
		paint.set_shader_parameter("sheet", Surfaces.texture(&"foliage"))
		_foliage[solid] = paint
	return _foliage[solid]


func _can_fall(kind: StringName) -> bool:
	return kind in PropsLayout.TREE_KINDS


func _add_batch(mesh: Mesh, members: Array) -> void:
	var kind: StringName = members[0].kind
	var near := _instance(mesh, members.size(), kind)
	var batches: Array[MultiMesh] = [near.multimesh]
	if kind in PropsLayout.TREE_KINDS:
		var far := _instance(_part_of(kind, "Far"), members.size(), kind)
		var shade := _instance(_part_of(kind, "Shade"), members.size(), kind)
		near.visibility_range_end = TREE_NEAR
		near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		far.visibility_range_begin = TREE_NEAR
		far.visibility_range_end = TREE_SOLID
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shade.visibility_range_end = TREE_SHADOW
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		shade.material_override = Shapes.paint(Color.WHITE)
		batches.append_array([far.multimesh, shade.multimesh])
		# Bản xa nhất vẽ cùng lô với bản đổ bóng, chỉ khác chất liệu.
		var solid := MultiMeshInstance3D.new()
		solid.multimesh = shade.multimesh
		solid.material_override = _paint_of(true)
		solid.visibility_range_begin = TREE_SOLID
		solid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(solid)
		var box := _reach_of(members)
		for instance: MultiMeshInstance3D in [near, far, solid, shade]:
			instance.custom_aabb = box
	for i in members.size():
		var prop: Prop = members[i]
		prop.batches = batches
		prop.slot = i
		_seat(prop, prop.ground)


## Hộp chứa mọi cây của một lô, kể cả khi cây đã đổ ra xung quanh hay tụt theo hố.
static func _reach_of(members: Array) -> AABB:
	var box := AABB(members[0].seat(), Vector3.ZERO)
	var tallest := 0.0
	for prop: Prop in members:
		box = box.expand(prop.seat())
		tallest = maxf(tallest, prop.height)
	box = box.grow(tallest + FALL_CHANGE)
	box.position.y -= SINK_ROOM
	box.size.y += SINK_ROOM
	return box


## Phần khác của mô hình cây, giữ lại để ô sau và ván sau dùng chung.
func _part_of(kind: StringName, part: String) -> Mesh:
	var key := StringName(kind + part)
	if key not in _meshes:
		_meshes[key] = ModelLibrary.mesh(kind, part)
	return _meshes[key]


func _instance(mesh: Mesh, count: int, kind: StringName) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = count
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.material_override = _cover(kind)
	add_child(instance)
	return instance


func _within(box: Rect2) -> Array[Prop]:
	var found: Array[Prop] = []
	var from := Vector2i((box.position / CELL).floor())
	var to := Vector2i((box.end / CELL).floor())
	for z in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			for prop: Prop in _cells.get(Vector2i(x, z), []):
				if box.has_point(prop.at):
					found.append(prop)
	return found


## Cây ngã về phía dốc xuống; đất phẳng thì ngã theo hướng riêng của nó. `toward` khác 0 thì ngã về phía đó.
func _fall(prop: Prop, toward := Vector2.ZERO) -> void:
	prop.state = State.FALLEN
	var normal := _field.normal_at(prop.at.x, prop.at.y)
	prop.lean = Vector2(normal.x, normal.z).normalized() if toward.is_zero_approx() else toward.normalized()
	if prop.lean.is_zero_approx():
		prop.lean = Vector2(prop.upright.x.x, prop.upright.x.z).normalized()
	var size := prop.box.size
	if maxf(size.x, size.z) > FLAT_RATIO * minf(size.x, size.z):
		var thin := prop.upright.x if size.x < size.z else prop.upright.z
		var over := Vector2(thin.x, thin.z).normalized()
		prop.lean = over if over.dot(prop.lean) >= 0.0 else -over


## Gốc sát đất. Cây nằm thì ngọn cũng gác trên đất.
func _seat(prop: Prop, ground: float) -> void:
	prop.pose = Transform3D(prop.upright, Vector3(prop.at.x, ground, prop.at.y))
	if prop.state == State.FALLEN:
		var tip := prop.at + prop.lean * prop.height
		var rise := _field.height_at(tip.x, tip.y) - ground + prop.height * TIP_LIFT
		var along := Vector3(prop.lean.x * prop.height, rise, prop.lean.y * prop.height).normalized()
		prop.pose.basis = Basis(along, _roll(prop)) * Basis(Quaternion(Vector3.UP, along)) * prop.upright
	_draw_prop(prop)


## Góc nghiêng quanh trục dọc của vật đã đổ, để hai bên sườn cùng nằm trên đất.
func _roll(prop: Prop) -> float:
	var side := Vector2(-prop.lean.y, prop.lean.x)
	# Chuyển vị của phép quay kèm phóng: về trục riêng của vật, giữ nguyên cỡ.
	var across := prop.upright.transposed() * Vector3(side.x, 0, side.y)
	var reach := (absf(across.x) * prop.box.size.x + absf(across.z) * prop.box.size.z) * 0.5
	var left := prop.at + side * reach
	var right := prop.at - side * reach
	return atan2(_field.height_at(right.x, right.y) - _field.height_at(left.x, left.y), 2.0 * reach)


func _draw_prop(prop: Prop) -> void:
	for batch in prop.batches:
		batch.set_instance_transform(prop.slot, prop.pose)
