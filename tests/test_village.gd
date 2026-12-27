extends RefCounted
## Làng của hai phe: đủ nhà cửa, không vướng đường và máy, không che tầm nhìn, vỡ theo hố.

const BLUE := MachineState.Side.BLUE
const RED := MachineState.Side.RED
## Tên kiểu nhà → số nhà mỗi kiểu ít nhất có một.
const HOUSE_STYLES: Array[String] = ["house", "cottage", "hut"]
const SINGLES: Array[StringName] = [&"barn", &"well", &"stall", &"forge", &"woodpile", &"cart", &"fire", &"flag"]

var c := Tuning.new()


## [đất trận đấu, VillageView đã dựng].
func _made() -> Array:
	var field := BattleMap.build(c)
	var view := VillageView.new()
	view.build(field)
	field.take_changed()
	return [field, view]


func _middle(side: MachineState.Side) -> Vector2:
	return BattleMap.VILLAGE if side == BLUE else BattleMap.mirror(BattleMap.VILLAGE)


## Các vật của một phe; Xanh là nửa đầu danh sách.
func _of(view: VillageView, side: MachineState.Side) -> Array[PropsView.Prop]:
	var half := view.props.size() / 2
	return view.props.slice(0, half) if side == BLUE else view.props.slice(half)


## Bốn góc của vật trên mặt đất (x, z), đúng theo hướng của nó.
func _ground_shape(prop: PropsView.Prop) -> PackedVector2Array:
	var shape := PackedVector2Array()
	var from := prop.box.position
	var to := prop.box.end
	for corner: Vector3 in [from, Vector3(to.x, from.y, from.z), Vector3(to.x, from.y, to.z), Vector3(from.x, from.y, to.z)]:
		var at := prop.pose.basis * corner + prop.pose.origin
		shape.append(Vector2(at.x, at.z))
	return shape


func _distance(shape: PackedVector2Array, a: Vector2, b: Vector2) -> float:
	if Geometry2D.is_point_in_polygon(a, shape) or Geometry2D.is_point_in_polygon(b, shape):
		return 0.0
	var closest := INF
	for i in shape.size():
		var pair := Geometry2D.get_closest_points_between_segments(shape[i], shape[(i + 1) % shape.size()], a, b)
		closest = minf(closest, pair[0].distance_to(pair[1]))
	return closest


func _triangles(mesh: Mesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		count += (mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return count


func test_village_parts_and_budget(t: Checks) -> void:
	var made := _made()
	var view: VillageView = made[1]
	for side: MachineState.Side in [BLUE, RED]:
		var kinds: Array[StringName] = []
		var triangles := 0
		for prop in _of(view, side):
			kinds.append(prop.kind)
			triangles += _triangles(prop.mesh)
			var top := (prop.pose * prop.box).end.y - prop.ground
			t.ok(top <= 9.0, "%s cao %.2f m" % [prop.kind, top])
		var houses := kinds.filter(func(kind: StringName) -> bool: return kind in VillageLayout.HOUSES)
		t.ok(houses.size() == 8, "phe %d: %d nhà" % [side, houses.size()])
		for style in HOUSE_STYLES:
			t.ok(houses.any(func(kind: StringName) -> bool: return kind.begins_with(style)), "có kiểu %s" % style)
		for kind in SINGLES:
			t.ok(kinds.count(kind) == 1, "phe %d: %d %s" % [side, kinds.count(kind), kind])
		t.ok(kinds.count(&"field") == 2, "%d luống ruộng" % kinds.count(&"field"))
		t.ok(kinds.count(&"fence") >= 6, "%d đoạn rào" % kinds.count(&"fence"))
		t.ok(triangles > 5000 and triangles <= 15000, "phe %d: %d tam giác" % [side, triangles])
	view.free()


func test_village_is_clear(t: Checks) -> void:
	var made := _made()
	var field: TerrainField = made[0]
	var view: VillageView = made[1]
	var machines := BattleMap.machines(field, c)
	t.ok(BattleMap.VILLAGE == Vector2(80, 190) and BattleMap.VILLAGE_RADIUS == 16.0, "chỗ của làng")
	for side: MachineState.Side in [BLUE, RED]:
		var members := _of(view, side)
		var shapes: Array[PackedVector2Array] = []
		for prop in members:
			var shape := _ground_shape(prop)
			for corner in shape:
				t.ok(corner.distance_to(_middle(side)) <= 16.0, "%s ở %s ra ngoài: %.2f m" % [prop.kind, prop.at, corner.distance_to(_middle(side))])
			for machine in machines:
				t.ok(_distance(shape, machine.xz, machine.xz) >= 18.0, "%s gần %s" % [prop.kind, machine.label()])
			for path in BattleMap.PATHS:
				for i in path.size() - 1:
					var away := _distance(shape, path[i], path[i + 1])
					t.ok(away >= 3.0, "%s ở %s cách đường mòn %.2f m" % [prop.kind, prop.at, away])
			for i in shapes.size():
				t.ok(Geometry2D.intersect_polygons(shape, shapes[i]).is_empty(), "%s chồng lên %s" % [prop.kind, members[i].kind])
			shapes.append(shape)
		_check_doors(t, side, members, shapes)
	view.free()


## Mỗi nhà một cửa, trước cửa trống, cửa nhìn ra đường mòn hoặc đống lửa.
func _check_doors(t: Checks, side: MachineState.Side, members: Array[PropsView.Prop], shapes: Array[PackedVector2Array]) -> void:
	var houses := members.filter(func(prop: PropsView.Prop) -> bool: return prop.kind in VillageLayout.HOUSES)
	var doors := VillageLayout.doors(side)
	t.ok(doors.size() == houses.size(), "phe %d: %d cửa cho %d nhà" % [side, doors.size(), houses.size()])
	var fires := members.filter(func(prop: PropsView.Prop) -> bool: return prop.kind == &"fire")
	for i in mini(doors.size(), houses.size()):
		for shape in shapes:
			t.ok(_distance(shape, doors[i], doors[i]) > 0.3, "cửa %d của phe %d bị chắn" % [i, side])
		var out: Vector2 = doors[i] - houses[i].at
		var goals: Array[Vector2] = []
		for fire in fires:
			goals.append(fire.at)
		for path in BattleMap.PATHS:
			for k in path.size() - 1:
				goals.append(Geometry2D.get_closest_point_to_segment(doors[i], path[k], path[k + 1]))
		t.ok(goals.any(func(goal: Vector2) -> bool:
				return goal.distance_to(_middle(side)) < 16.0 and absf(out.angle_to(goal - houses[i].at)) < deg_to_rad(40.0)),
			"%s ở %s không quay ra đường hay đống lửa" % [houses[i].kind, houses[i].at])


func test_village_is_mirrored(t: Checks) -> void:
	var made := _made()
	var view: VillageView = made[1]
	var blue := _of(view, BLUE)
	var red := _of(view, RED)
	var cloths := 0
	for i in blue.size():
		t.ok(red[i].kind == blue[i].kind and red[i].at.distance_to(BattleMap.mirror(blue[i].at)) < 0.01, "%s: chỗ đối xứng" % blue[i].kind)
		t.ok(red[i].upright.x.distance_to(-blue[i].upright.x) < 0.01, "%s: quay ngược lại" % blue[i].kind)
		for side: MachineState.Side in [BLUE, RED]:
			var mesh := (blue if side == BLUE else red)[i].mesh
			for surface in mesh.get_surface_count():
				var cover := mesh.surface_get_material(surface) as ShaderMaterial
				if cover != null and cover.shader == CastleView.CLOTH_SHADER:
					cloths += 1
					t.ok(cover.get_shader_parameter("tone") == BoardView.PENNANTS[side], "%s: vải đúng màu phe" % blue[i].kind)
	t.ok(cloths >= 8, "%d vật có vải màu phe" % cloths)
	var doors := VillageLayout.doors(RED)
	for i in doors.size():
		t.ok(doors[i].distance_to(BattleMap.mirror(VillageLayout.doors(BLUE)[i])) < 0.01, "cửa %d đối xứng" % i)
	view.free()


## Vật nào chắn đoạn từ camera tới `target`; không có thì rỗng. Hộp bao lớn hơn hình thật.
func _blocker(view: VillageView, eye: Vector3, target: Vector3) -> StringName:
	for prop in view.props:
		var inside := prop.pose.affine_inverse()
		if prop.box.intersects_segment(inside * eye, inside * target):
			return prop.kind
	return &""


func test_village_keeps_the_view(t: Checks) -> void:
	var main := await GameDriver.open()
	var view: VillageView = main._board._villages
	for side: MachineState.Side in [BLUE, RED]:
		if side == RED:
			GameDriver.end_turn(main)
		for number in range(1, 6):
			var shooter := GameDriver.machine(main, side, number)
			main._select(shooter)
			GameDriver.rest_camera(main)
			var eye: Vector3 = main.get_viewport().get_camera_3d().global_position
			for prop in view.props:
				t.ok(not prop.box.grow(0.5).has_point(prop.pose.affine_inverse() * eye), "%s: camera nằm trong %s" % [shooter.label(), prop.kind])
			_check_trail(t, main, view, eye, "%s lúc đầu" % shooter.label())
			for enemy in main.flow.state.machines:
				if enemy.side == side:
					continue
				var foot: Vector3 = main._board.machine_view(enemy).position
				for up: float in [0.5, 3.0, 7.0]:
					var found := _blocker(view, eye, foot + Vector3.UP * up)
					t.ok(found == &"", "%s nhìn %s bị %s che" % [shooter.label(), enemy.label(), found])
				# Phát trúng máy địch để lại vệt phát trước.
				if GameDriver.aim_at(main, enemy):
					_check_trail(t, main, view, eye, "%s bắn %s" % [shooter.label(), enemy.label()])
	main.free()


func _check_trail(t: Checks, main: Node, view: VillageView, eye: Vector3, label: String) -> void:
	var points: PackedVector3Array = main.flow.director.predict(main.flow.state.selected, Vector3.ZERO).points
	for i in range(0, points.size(), 8):
		var found := _blocker(view, eye, points[i])
		if found != &"":
			t.ok(false, "%s: %s che đường bay ở %s" % [label, found, points[i]])
			return
	t.ok(points.size() > 1, "%s: có đường bay" % label)


func _broken(view: VillageView) -> Array[PropsView.Prop]:
	return view.props.filter(func(prop: PropsView.Prop) -> bool: return prop.state != PropsView.State.STANDING)


func test_crater_breaks_only_near_houses(t: Checks) -> void:
	var main := await GameDriver.open()
	var view: VillageView = main._board._villages
	var field: TerrainField = main.flow.field
	var hit: PropsView.Prop = view.props[0]
	# Nhà xa giữa làng nhất.
	for prop in _of(view, BLUE):
		if prop.kind in VillageLayout.HOUSES and prop.at.distance_to(BattleMap.VILLAGE) > hit.at.distance_to(BattleMap.VILLAGE):
			hit = prop
	var at := hit.at
	var before := view.props.map(func(prop: PropsView.Prop) -> Transform3D: return prop.pose)
	main._board.burst(Vector3(at.x, 0, at.y), field.dig_crater(at, 190000.0, c), Vector3.ZERO)
	var settler := SoilSettler.new(field, c)
	settler.begin()
	settler.finish(5000.0)
	main._board.show_ground()
	t.ok(hit.state == PropsView.State.GONE, "nhà giữa hố mất")
	var broken := _broken(view)
	t.ok(broken.size() < 10, "hỏng %d vật" % broken.size())
	for prop in broken:
		t.ok(prop.at.distance_to(at) < 12.0, "%s cách hố %.1f m cũng hỏng" % [prop.kind, prop.at.distance_to(at)])
	GameDriver.press(main, KEY_F5)
	GameDriver.press(main, KEY_F5)
	view = main._board._villages
	t.ok(_broken(view).is_empty(), "chơi lại thì làng nguyên vẹn")
	t.ok(view.props.map(func(prop: PropsView.Prop) -> Transform3D: return prop.pose) == before, "đúng chỗ cũ")
	main.free()


## Hố liền nhau trong làng: vật hạ theo đất, đất đổi quá 1 m thì đổ, nhà còn đứng thì móng chạm đất khắp đáy.
func test_village_follows_the_ground(t: Checks) -> void:
	var made := _made()
	var field: TerrainField = made[0]
	var view: VillageView = made[1]
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	for i in 10:
		var at := BattleMap.VILLAGE + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(4.0, 20.0)
		view.clear_crater(at, field.dig_crater(at, 190000.0, c))
		var settler := SoilSettler.new(field, c)
		settler.begin()
		settler.finish(5000.0)
		view.refresh(field.take_changed())
		for prop in view.props:
			if prop.state != PropsView.State.STANDING or prop.kind in VillageView.LOW:
				continue
			for corner in _ground_shape(prop):
				var gap := prop.pose.origin.y + prop.box.position.y - field.height_at(corner.x, corner.y)
				# Lá cờ thò ra khỏi chân cột, chỉ xét cột.
				t.ok(gap <= 0.0 or prop.kind == &"flag", "hố %d: %s hở %.2f m" % [i + 1, prop.kind, gap])
	var states: Array[PropsView.State] = []
	for prop in view.props:
		if prop.state == PropsView.State.GONE:
			continue
		var ground := field.height_at(prop.at.x, prop.at.y)
		# Nhà có móng có thể lún thêm, xem test_footings_stay_in_the_ground.
		if prop.kind in VillageView.LOW or prop.kind in VillageView.SLENDER:
			t.near(prop.pose.origin.y, ground, 0.01, "%s đi theo đất" % prop.kind)
		else:
			t.ok(prop.pose.origin.y < ground + 0.01 and prop.pose.origin.y > ground - 3.0, "%s đi theo đất: %.2f m" % [prop.kind, prop.pose.origin.y - ground])
		if prop.state == PropsView.State.STANDING:
			t.ok(absf(ground - prop.ground) <= 1.0, "%s: đất đổi %.2f m mà chưa đổ" % [prop.kind, ground - prop.ground])
		elif prop.kind not in VillageView.LOW:
			var lean := rad_to_deg(prop.pose.basis.y.angle_to(Vector3.UP))
			t.ok(lean > 15.0, "%s đổ mà chỉ nghiêng %.0f độ" % [prop.kind, lean])
		states.append(prop.state)
	t.ok(PropsView.State.FALLEN in states and PropsView.State.STANDING in states, "có vật đổ, có vật còn đứng")
	view.free()


## Chân móng thật trong mô hình (x, z): khung của các đỉnh thấp nhất, không kể mái chìa.
func _foot(mesh: Mesh) -> Rect2:
	var low := mesh.get_aabb().position.y + 0.05
	var foot := Rect2(Vector2.INF, Vector2.ZERO)
	for surface in mesh.get_surface_count():
		for point: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			if point.y < low:
				var at := Vector2(point.x, point.z)
				foot = foot.expand(at) if foot.position.is_finite() else Rect2(at, Vector2.ZERO)
	return foot


## Nhiều hố liền nhau: ở cả bốn góc, đáy móng nằm trong đất và móng không trồi lên thành cột đá trơ,
## dù nhà đứng hay đổ.
func test_footings_stay_in_the_ground(t: Checks) -> void:
	var feet: Dictionary[Mesh, Rect2] = {}
	var fallen := 0
	for number in 8:
		var made := _made()
		var field: TerrainField = made[0]
		var view: VillageView = made[1]
		var rng := RandomNumberGenerator.new()
		rng.seed = 100 + number
		for i in 9:
			var at := BattleMap.VILLAGE + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(4.0, 22.0)
			view.clear_crater(at, field.dig_crater(at, 190000.0, c))
			var settler := SoilSettler.new(field, c)
			settler.begin()
			settler.finish(5000.0)
			view.refresh(field.take_changed())
			for prop in view.props:
				if prop.state == PropsView.State.GONE or prop.kind in VillageView.LOW or prop.kind in VillageView.SLENDER:
					continue
				fallen += int(prop.state == PropsView.State.FALLEN)
				if prop.mesh not in feet:
					feet[prop.mesh] = _foot(prop.mesh)
				var foot := feet[prop.mesh]
				var gap := -INF
				var bare := -INF
				for corner: Vector2 in [foot.position, Vector2(foot.end.x, foot.position.y), foot.end, Vector2(foot.position.x, foot.end.y)]:
					var bottom := prop.pose * Vector3(corner.x, prop.box.position.y, corner.y)
					var top := prop.pose * Vector3(corner.x, 0, corner.y)
					gap = maxf(gap, bottom.y - field.height_at(bottom.x, bottom.z))
					bare = maxf(bare, top.y - field.height_at(top.x, top.z))
				var label := "loạt %d hố %d: %s %s" % [number, i + 1, prop.kind, "đổ" if prop.state == PropsView.State.FALLEN else "đứng"]
				t.ok(gap < 0.0, "%s, đáy móng hở %.2f m" % [label, gap])
				t.ok(bare < 0.85, "%s, móng trơ %.2f m" % [label, bare])
		view.free()
	t.ok(fallen > 20, "đã xét %d lần nhà đổ" % fallen)


## Sân và lối đi trơ đất ở kênh xanh lá; đường mòn ở kênh đỏ như cũ.
func test_yard_is_bare(t: Checks) -> void:
	var image := TerrainView.path_image()
	for side: MachineState.Side in [BLUE, RED]:
		var spots := VillageLayout.doors(side)
		spots.append(VillageLayout.fire(side))
		for at in spots:
			t.ok(image.get_pixelv(Vector2i(at.round())).g > 0.9, "đất trơ ở %s" % at)
	for at: Vector2 in [Vector2(100, 160), Vector2(80, 215), Vector2(256, 160)]:
		t.ok(image.get_pixelv(Vector2i(at)).g == 0.0, "ngoài làng không có sân: %s" % at)
	t.ok(image.get_pixelv(Vector2i(78, 184)).r > 0.9, "đường mòn vẫn rõ khi qua làng")
