class_name VillagersView
extends Node3D
## Vẽ dân hai làng theo Villagers: dáng làm việc, dáng chạy, và đồ nghề trên tay.

## Dáng của PersonView theo thứ tự Villagers.Figure: nông dân, thợ, phụ nữ, trẻ con.
const LOOKS: Array[int] = [4, 5, 3, 6]
## Xa hơn NEAR thì mỗi người tạo dáng hai khung một lần; xa hơn FAR thì hiện bản nhẹ và FAR_FRAMES khung một lần.
const NEAR := 40.0
const FAR := 140.0
const FAR_FRAMES := 4
## Người ở ngoài khung hình quá chừng này (mét) thì khỏi tạo dáng.
const MARGIN := 3.0
const BLEND_TIME := 0.3
const SIT_TIME := 0.9

## Nhát rìu, cuốc, búa: cán dài mấy mét, nhịp mấy giây, góc cán so với mặt đất lúc chạm và lúc giơ (radian),
## chỗ cầm lúc giơ (trước mặt, cao), và hai tay cầm cách đuôi cán bao nhiêu.
const AXE := {"length": 0.72, "beat": 2.1, "low": -0.12, "high": 2.35, "raised": Vector3(0, 1.50, 0.16), "hands": [0.40, 0.05]}
const HOE := {"length": 1.27, "beat": 2.0, "low": -0.80, "high": 0.62, "raised": Vector3(0, 0.98, 0.16), "hands": [0.52, 0.08]}
const HAMMER := {"length": 0.34, "beat": 0.95, "low": -0.10, "high": 1.75, "raised": Vector3(-0.24, 1.22, 0.22), "hands": [0.03]}
## Chỗ cán chạm vào, theo hệ của vật: thớt, mặt đe; và chỗ tay với tới ở giếng.
const BLOCK := Vector3(0.42, 0.44, 0.55)
const ANVIL := Vector3(0.35, 0.79, -0.72)
const WELL_ROPE := Vector3(0.2, 1.3, 0.0)

const SHOULDERED := {"hands": [Vector3(-0.17, 1.16, 0.24), Vector3(0.27, 0.80, 0.07)]}
const YOKED := {"hands": [Vector3(-0.44, 1.43, 0.06), Vector3(0.44, 1.43, 0.06)], "nod": 0.1}


## Phần vẽ của một người.
class Figure:
	var view := PersonView.new()
	## Tên món → hình; chỉ tạo khi cần.
	var things: Dictionary[StringName, MeshInstance3D] = {}
	var pose := {}
	## Dáng cũ tan dần: còn lại mấy phần, và tan trong bao lâu.
	var old_pose := {}
	var old_share := 0.0
	var fade := BLEND_TIME
	var act := &""
	## Giây chưa tính từ lần tạo dáng trước.
	var owed := 0.0
	var far := false


var villagers := Villagers.new()

var _figures: Array[Figure] = []
var _views: Array[PersonView] = []
var _pieces: Array[PropsView.Prop] = []
## Rìu cắm trên thớt và búa để trên đe khi không ai dùng: [vật của làng, món đồ, tên việc, phe].
var _resting: Array[Array] = []
var _meshes: Dictionary[StringName, Mesh] = {}
var _frame := 0


## Dựng dân cho một ván; người của ván trước mất hết. `pieces` là VillageView.props, `obstacles` là các vật
## khác trên bàn phải tránh, xem Villagers.setup().
func setup(field: TerrainField, pieces: Array[PropsView.Prop], obstacles: Array[Dictionary] = []) -> void:
	for child in get_children():
		child.free()
	_figures.clear()
	_views.clear()
	_resting.clear()
	_pieces = pieces
	villagers.setup(field, VillageLayout.build(field) + obstacles, pieces)
	for person in villagers.everyone:
		var figure := Figure.new()
		add_child(figure.view)
		figure.view.setup(LOOKS[person.figure], person.side)
		_figures.append(figure)
		_views.append(figure.view)
	for i in pieces.size():
		var side: MachineState.Side = i * 2 / pieces.size()
		if pieces[i].kind == &"woodpile":
			_resting.append([pieces[i], _thing(self, &"axe"), &"chop", side])
		elif pieces[i].kind == &"forge":
			_resting.append([pieces[i], _thing(self, &"hammer"), &"hammer", side])
	_rest_tools()
	show_people()


## Cùng thứ tự với Villagers.people().
func people() -> Array[PersonView]:
	return _views


func alarm(at: Vector2, crater: float) -> void:
	villagers.alarm(at, crater)


func ground_changed(area: Rect2i) -> void:
	if not area.has_area():
		return
	villagers.ground_changed(area)
	_rest_tools()


func _process(delta: float) -> void:
	step(delta)


## Tính `delta` giây rồi vẽ những người đang trong tầm nhìn.
func step(delta: float) -> void:
	villagers.step(delta)
	_frame += 1
	_show_tools()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	for i in _figures.size():
		var figure := _figures[i]
		figure.owed += delta
		if camera != null and not villagers.everyone[i].hidden:
			var at := villagers.everyone[i].steps.at
			var spot := Vector3(at.x, figure.view.position.y, at.y)
			var away := camera.global_position.distance_to(spot)
			var far := away > FAR
			if far != figure.far:
				figure.far = far
				figure.view.set_far(far)
			var turns := FAR_FRAMES if far else 2 if away > NEAR else 1
			if figure.view.visible and ((_frame + i) % turns != 0 or not _in_sight(camera, spot)):
				continue
		_show(i)


func _in_sight(camera: Camera3D, at: Vector3) -> bool:
	var from := camera.global_transform.affine_inverse() * (at + Vector3.UP)
	var high := tan(deg_to_rad(camera.fov) * 0.5) * -from.z
	var size := camera.get_viewport().get_visible_rect().size
	return from.z < MARGIN and absf(from.y) < high + MARGIN and absf(from.x) < high * size.x / size.y + MARGIN


## Vẽ mọi người theo đúng lúc này, dù ở xa hay ngoài khung hình.
func show_people() -> void:
	_show_tools()
	for i in _figures.size():
		_show(i)


## Rìu và búa nằm ở chỗ làm khi không ai cầm, và mất theo chỗ làm.
func _show_tools() -> void:
	for rest in _resting:
		rest[1].visible = rest[0].state == PropsView.State.STANDING and not villagers.anyone(rest[3], rest[2])


func _show(i: int) -> void:
	var person := villagers.everyone[i]
	var figure := _figures[i]
	var view := figure.view
	var delta := figure.owed
	figure.owed = 0.0
	view.visible = not person.hidden
	if person.hidden:
		figure.act = &""
		return
	if figure.act != person.pose:
		# Vừa từ trong nhà ra thì không có dáng cũ.
		figure.old_pose = figure.pose
		figure.old_share = 0.0 if figure.act == &"" else 1.0
		figure.fade = SIT_TIME if &"sit" in [figure.act, person.pose] and person.pose != &"run" else BLEND_TIME
		figure.act = person.pose
	view.transform = person.steps.spot().scaled_local(Vector3.ONE * person.size())
	var inverse := view.transform.affine_inverse()
	var held: Dictionary[StringName, Transform3D] = {}
	var pose := _pose_of(person, inverse, held)
	if figure.old_share > 0.0:
		figure.old_share = maxf(0.0, figure.old_share - delta / figure.fade)
		pose = PersonView.mix(pose, figure.old_pose, smoothstep(0.0, 1.0, figure.old_share))
	person.steps.plant(pose, inverse)
	figure.pose = pose
	view.show_pose(pose)
	for name in held:
		if name not in figure.things:
			figure.things[name] = _thing(view, name.trim_suffix("2"))
		figure.things[name].transform = held[name]
	for name in figure.things:
		figure.things[name].visible = name in held


# Dáng


## Dáng lúc này; những món đang cầm ghi vào `held`, theo hệ của người.
func _pose_of(person: Villagers.Person, inverse: Transform3D, held: Dictionary[StringName, Transform3D]) -> Dictionary:
	var pose := _idle(person)
	if not person.steps.arrived():
		var arms := person.load in [&"logs", &"basket"]
		pose = person.steps.stride_pose(pose, arms)
		match person.load:
			&"logs":
				held[&"logs"] = Transform3D(Basis.IDENTITY, Vector3(0, pose.hands[0].y + 0.10, 0.36))
			&"basket":
				held[&"basket"] = Transform3D(Basis.IDENTITY, Vector3(0, pose.hands[0].y - 0.06, 0.38))
			&"hoe", &"harvest":
				_shoulder_hoe(pose, held)
				if person.load == &"harvest":
					held[&"basket"] = Transform3D(Basis(Vector3.UP, PI * 0.5), pose.hands[1] + Vector3(0.03, -0.40, 0.0))
			&"yoke":
				pose.merge(YOKED, true)
				var neck: Vector3 = pose.neck
				var bar := neck + Vector3(0, -0.01, -0.09)
				held[&"yoke"] = Transform3D(Basis.IDENTITY, bar)
				held[&"bucket"] = Transform3D(Basis.IDENTITY, bar + Vector3(-0.6, -0.95, 0))
				held[&"bucket2"] = Transform3D(Basis.IDENTITY, bar + Vector3(0.6, -0.95, 0))
				pose.hands = [bar + Vector3(-0.42, 0.0, 0.03), bar + Vector3(0.42, 0.0, 0.03)]
		return pose
	pose = person.steps.stride_pose(pose, false)
	match person.pose:
		&"chop":
			_swing(pose, held, &"axe", AXE, _target(person, BLOCK, inverse), person.since)
			if fmod(person.since, AXE.beat) < AXE.beat * 0.80:
				# Khúc củi dựng trên thớt tới lúc bị chẻ.
				held[&"billet"] = inverse * _pieces_pose(person) * Transform3D(Basis.IDENTITY, BLOCK)
		&"hoe":
			# Cuốc dần sang ngang rồi quay lại.
			var along := sin(floorf(person.since / HOE.beat) * 1.3) * 0.22
			_swing(pose, held, &"hoe", HOE, Vector3(along, 0.10, 0.88), person.since)
		&"hammer":
			_forge(person, pose, held, inverse)
		&"haul":
			_haul(person, pose, held, inverse)
		&"sell":
			_sell(person, pose)
		&"buy":
			_buy(person, pose)
		&"sit":
			_sit(person, pose)
		&"cower":
			pose.merge(CrewView.CROUCH, true)
			pose.neck += Vector3(0, 0.006 * sin(person.since * 23.0), 0)
			pose.look = 0.5 * sin(person.since * 1.1 + person.rhythm)
	return pose


## Đứng yên: thở, dồn trọng lượng từ chân này sang chân kia, nhìn quanh.
func _idle(person: Villagers.Person) -> Dictionary:
	var t := person.since + person.rhythm * 3.1
	var weight := sin(t * 0.6)
	return {"hip": Vector3(weight * 0.035, 0.905, -0.005), "neck": Vector3(weight * 0.01, 1.447 + sin(t * 1.6) * 0.004, 0.012),
		"nod": 0.06, "look": 0.7 * sin(t * 0.31 + person.rhythm) * smoothstep(0.1, 0.6, sin(t * 0.43)), "twist": 0.0, "turn": weight * 0.06,
		"knees": 0.12, "hands": [Vector3(-0.26, 0.80, 0.06), Vector3(0.26, 0.80, 0.06)]}


## Thế của vật ở chỗ làm.
func _pieces_pose(person: Villagers.Person) -> Transform3D:
	var half := _pieces.size() / 2
	return _pieces[person.place.piece + half * person.side].pose


## Điểm `at` trên vật ở chỗ làm, theo hệ của người.
func _target(person: Villagers.Person, at: Vector3, inverse: Transform3D) -> Vector3:
	return inverse * (_pieces_pose(person) * at)


## Một nhát: giơ lên từ từ, bổ xuống nhanh, nghỉ một chút. `target` là chỗ lưỡi chạm.
func _swing(pose: Dictionary, held: Dictionary[StringName, Transform3D], tool: StringName, way: Dictionary, target: Vector3, time: float) -> void:
	var beat := fmod(time, way.beat) / (way.beat as float)
	var up := smoothstep(0.12, 0.60, beat) * (1.0 - pow(clampf((beat - 0.66) / 0.14, 0.0, 1.0), 2.0))
	var angle := lerpf(way.low, way.high, up)
	var along := Vector3(0, sin(angle), cos(angle))
	var low := target - Vector3(0, sin(way.low), cos(way.low)) * (way.length as float)
	var butt := low.lerp(way.raised, up)
	var hands: Array = pose.hands.duplicate()
	for k in (way.hands as Array).size():
		hands[k] = butt + along * (way.hands[k] as float) + Vector3(-0.02 if k == 0 else 0.02, 0, 0)
	pose.hands = hands
	# Lưng cúi theo nhát bổ, hông lùi lại để giữ thăng bằng.
	var stoop := (1.0 - up) * clampf((1.15 - low.y) / 0.5, 0.25, 1.0)
	pose.hip = Vector3(0, 0.90 - 0.07 * stoop, -0.02 - 0.13 * stoop)
	pose.neck = Vector3(0, 1.45 - 0.17 * stoop, 0.02 + 0.24 * stoop - 0.05 * up)
	pose.nod = 0.12 + 0.12 * stoop
	pose.look = 0.0
	pose.knees = 0.12 + 0.12 * stoop
	held[tool] = Transform3D(Basis(Vector3.RIGHT, along, Vector3.RIGHT.cross(along)), butt)


func _forge(person: Villagers.Person, pose: Dictionary, held: Dictionary[StringName, Transform3D], inverse: Transform3D) -> void:
	var anvil := _target(person, ANVIL, inverse)
	_swing(pose, held, &"hammer", HAMMER, anvil + Vector3(-0.03, 0.05, 0.0), person.since)
	# Tay trái giữ thanh sắt nung nằm ngang trên đe.
	var grip := anvil + Vector3(0.34, 0.07, -0.26)
	var way := (anvil + Vector3(-0.02, 0.03, 0.08) - grip).normalized()
	pose.hands[1] = grip
	pose.twist = -0.12
	held[&"iron"] = Transform3D(Basis(Quaternion(Vector3.UP, way)), grip)


## Hai tay thay nhau kéo dây gầu; đòn gánh và hai xô để dưới đất bên cạnh.
func _haul(person: Villagers.Person, pose: Dictionary, held: Dictionary[StringName, Transform3D], inverse: Transform3D) -> void:
	var rope := _target(person, WELL_ROPE, inverse)
	rope = Vector3(clampf(rope.x, -0.1, 0.1), 0.0, clampf(rope.z, 0.40, 0.56))
	var t := person.since / 1.1
	var hands: Array = []
	for k in 2:
		var part := fposmod(t + 0.5 * k, 1.0)
		# Nửa nhịp kéo xuống, nửa nhịp buông ra với lên.
		var pull := smoothstep(0.0, 0.55, part) * (1.0 - smoothstep(0.55, 1.0, part))
		hands.append(Vector3(rope.x + (-0.04 if k == 0 else 0.04), 1.50 - 0.50 * pull, rope.z - 0.10 * sin(PI * clampf((part - 0.55) / 0.45, 0.0, 1.0)) - 0.12 * pull))
	var sway := sin(TAU * t) * 0.02
	pose.hip = Vector3(sway, 0.88, -0.07)
	pose.neck = Vector3(-sway, 1.40, 0.12)
	pose.hands = hands
	pose.twist = sway * 5.0
	pose.nod = 0.22
	pose.look = 0.0
	held[&"pole"] = Transform3D(Basis(Vector3.UP, 1.3), Vector3(-0.62, 0.05, -0.15))
	held[&"bucket"] = Transform3D(Basis.IDENTITY, Vector3(0.52, 0.0, 0.05))
	held[&"bucket2"] = Transform3D(Basis.IDENTITY, Vector3(0.50, 0.0, -0.34))


## Chống tay lên bàn hàng, thỉnh thoảng giơ tay mời chào.
func _sell(person: Villagers.Person, pose: Dictionary) -> void:
	var t := person.since + person.rhythm
	var call := smoothstep(0.2, 0.7, sin(t * 0.8))
	var wave := Vector3(-0.34 + 0.06 * sin(t * 5.0), 1.28 + 0.05 * sin(t * 5.0), 0.34)
	pose.hip = Vector3(0, 0.90, -0.05)
	pose.neck = Vector3(0, 1.43, 0.08)
	pose.hands = [Vector3(-0.22, 0.90, 0.40).lerp(wave, call), Vector3(0.22, 0.90, 0.40)]
	pose.nod = 0.1 - 0.12 * call


## Xem hàng, với tay chọn, rồi nhận giỏ.
func _buy(person: Villagers.Person, pose: Dictionary) -> void:
	var reach := smoothstep(-0.2, 0.6, sin(person.since * 1.7))
	pose.hands = [Vector3(-0.2, 0.86, 0.12).lerp(Vector3(-0.08, 1.12, 0.52), reach), Vector3(0.2, 0.92, 0.22)]
	pose.neck += Vector3(0, -0.02, 0.06) * reach
	pose.nod = 0.1
	pose.look = 0.2 * sin(person.since * 0.9)


## Ngồi bệt bên lửa, lúc hơ tay, lúc ôm gối.
func _sit(person: Villagers.Person, pose: Dictionary) -> void:
	var t := person.since + person.rhythm * 2.0
	var warm := smoothstep(-0.3, 0.5, sin(t * 0.5))
	var look: float = pose.look
	pose.merge(CrewView.SIT, true)
	var rub := 0.02 * sin(t * 6.0) * warm
	pose.hands = [(CrewView.SIT.hands[0] as Vector3).lerp(Vector3(-0.11, 0.60 + rub, 0.42), warm), (CrewView.SIT.hands[1] as Vector3).lerp(Vector3(0.11, 0.60 - rub, 0.42), warm)]
	pose.nod = lerpf(0.05, 0.22, warm)
	pose.look = look


## Cuốc vác vai phải: tay giữ cán ở trước ngực, lưỡi ở sau lưng.
func _shoulder_hoe(pose: Dictionary, held: Dictionary[StringName, Transform3D]) -> void:
	var hands: Array = pose.hands.duplicate()
	hands[0] = SHOULDERED.hands[0]
	pose.hands = hands
	var over := Vector3(-0.17, 1.47, -0.03) + Vector3(pose.neck.x, 0, 0)
	var along := (over - (hands[0] as Vector3)).normalized()
	var side := along.cross(Vector3.BACK).normalized()
	held[&"hoe"] = Transform3D(Basis(side, along, side.cross(along)), (hands[0] as Vector3) - along * 0.22)


# Đồ nghề


func _thing(parent: Node3D, name: String) -> MeshInstance3D:
	if name not in _meshes:
		_meshes[name] = ModelLibrary.mesh("tools", name)
	var thing := MeshInstance3D.new()
	thing.mesh = _meshes[name]
	thing.material_override = Surfaces.material(&"cloth")
	parent.add_child(thing)
	return thing


## Đặt rìu và búa vào chỗ của nó.
func _rest_tools() -> void:
	for rest in _resting:
		var piece: PropsView.Prop = rest[0]
		if rest[2] == &"chop":
			# Lưỡi cắm vào thớt, cán chếch lên về phía người chẻ.
			var along := Vector3(-0.62, -0.78, 0.0).normalized()
			rest[1].transform = piece.pose * Transform3D(Basis(Vector3.BACK, along, Vector3.BACK.cross(along)), BLOCK - along * 0.74)
		else:
			rest[1].transform = piece.pose * Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.UP.cross(Vector3.RIGHT)), ANVIL + Vector3(-0.2, 0.045, 0.12))
